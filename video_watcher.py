"""Watch a folder for .mp4/.webm videos and convert each to MP3 with convertmp4to3.py.

The folder is read from watch_folder.txt next to this script (default: ~/Videos/Captures).
Managed by manage.ps1 (Windows scheduled task) or manage.sh (Linux systemd user service).
"""
import contextlib
import json
import logging
import os
import queue
import socket
import subprocess
import sys
import threading
import time
from datetime import datetime

from watchdog.events import FileSystemEventHandler
from watchdog.observers import Observer

HERE = os.path.dirname(os.path.abspath(__file__))
CONFIG_FILE = os.path.join(HERE, "watch_folder.txt")


def read_watch_dir():
    """First path in watch_folder.txt that exists on this computer (so one file can list a Windows
    and a Linux folder); else its first path, so the error names it; else ~/Videos/Captures."""
    paths = []
    try:
        with open(CONFIG_FILE, encoding="utf-8-sig") as f:  # -sig: Notepad/PowerShell may add a BOM
            for line in f:
                line = line.strip().strip("\"'")
                if line and not line.startswith("#"):
                    paths.append(os.path.abspath(os.path.expanduser(line)))
    except FileNotFoundError:
        pass
    return next((p for p in paths if os.path.isdir(p)), paths[0] if paths else
                os.path.abspath(os.path.join(os.path.expanduser("~"), "Videos", "Captures")))


WATCH_DIR = read_watch_dir()
CONVERTER = os.path.join(HERE, "convertmp4to3.py")
VIDEO_EXTS = (".mp4", ".webm")   # .webm: Ubuntu/GNOME's built-in screen recorder
STATE_FILE = os.path.join(HERE, "processed_videos.json")
LOG_FILE = os.path.join(HERE, "video_watcher.log")
LOCK_PORT = 47653          # single-instance guard: only one process can bind it
STABLE_SECONDS = 15        # size must stay unchanged this long before converting
CONVERT_TIMEOUT = 3 * 3600

logging.basicConfig(
    filename=LOG_FILE, level=logging.INFO, encoding="utf-8",
    format="%(asctime)s %(levelname)s %(message)s",
)
log = logging.getLogger("watcher")

# pythonw.exe would make the converter's stdout None; run it with python.exe, windowless
PYTHON = sys.executable.replace("pythonw.exe", "python.exe")
NO_WINDOW = getattr(subprocess, "CREATE_NO_WINDOW", 0)

jobs = queue.Queue()
pending = set()            # queued or in progress, guards against duplicate events
pending_lock = threading.Lock()
state = {}               # abs video path -> record of verified conversion


def load_state():
    try:
        with open(STATE_FILE, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return {}


def save_state(state):
    tmp = STATE_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(state, f, indent=2)
    os.replace(tmp, STATE_FILE)


def mp3_path_for(video):
    # must match convertmp4to3.py's naming
    base = os.path.splitext(os.path.basename(video))[0]
    return os.path.join(os.path.dirname(video), f"mp3_{base}_Output.mp3")


def is_candidate(path):
    name = os.path.basename(path)
    return (name.lower().endswith(VIDEO_EXTS) and not name.startswith(("~", "."))
            and os.path.dirname(os.path.abspath(path)) == WATCH_DIR)


def wait_until_ready(path):
    """True once the file is non-empty, unchanged for STABLE_SECONDS and not locked by a writer."""
    last, stable_since = -1, time.time()
    while True:
        if not os.path.exists(path):
            return False
        size = os.path.getsize(path)
        if size != last:
            last, stable_since = size, time.time()
        elif time.time() - stable_since >= STABLE_SECONDS:
            if size == 0:
                return False  # empty file; move it out and back in once it has content
            try:
                with open(path, "r+b"):  # fails on Windows while another process is writing
                    return True
            except OSError:
                stable_since = time.time()
        time.sleep(2)


def convert(path):
    mp3 = mp3_path_for(path)
    if os.path.exists(mp3):
        log.warning("SKIP %s: %s already exists, not overwriting", path, mp3)
        return
    log.info("WAITING for file to finish writing: %s", path)
    if not wait_until_ready(path):
        log.warning("SKIP %s: file vanished or is empty", path)
        return
    log.info("START conversion: %s", path)
    t0 = time.time()
    try:
        r = subprocess.run([PYTHON, CONVERTER, path], cwd=HERE, capture_output=True,
                           text=True, errors="replace", timeout=CONVERT_TIMEOUT,
                           creationflags=NO_WINDOW)
        tail = " | ".join([l.strip() for l in r.stderr.splitlines() if l.strip()][-3:])
        err = None if r.returncode == 0 else f"exit code {r.returncode}: {tail}"
    except subprocess.TimeoutExpired:
        err = f"timed out after {CONVERT_TIMEOUT}s"
    if not err and not (os.path.exists(mp3) and os.path.getsize(mp3) > 0):
        err = f"converter finished but {mp3} is missing or empty"
    if err:
        if os.path.exists(mp3):  # didn't exist before we started, so it's our partial output
            os.remove(mp3)
        log.error("FAILED %s (%.0fs): %s", path, time.time() - t0, err)
        return
    state[path] = {"mp3": mp3, "mp3_bytes": os.path.getsize(mp3),
                   "video_bytes": os.path.getsize(path),
                   "converted_at": datetime.now().isoformat(timespec="seconds")}
    save_state(state)
    log.info("DONE %s -> %s (%.0fs)", path, mp3, time.time() - t0)


def worker():
    while True:
        path = jobs.get()
        try:
            if path in state:
                log.info("SKIP %s: already converted", path)
            else:
                convert(path)
        except Exception:
            log.exception("FAILED %s: unexpected error", path)
        finally:
            with pending_lock:
                pending.discard(path)


def enqueue(path, why):
    path = os.path.abspath(path)
    if not is_candidate(path):
        return
    with pending_lock:
        if path in pending:
            return
        pending.add(path)
    log.info("DETECTED (%s): %s", why, path)
    jobs.put(path)


class Handler(FileSystemEventHandler):
    def on_created(self, e):
        if not e.is_directory:
            enqueue(e.src_path, "created")

    def on_moved(self, e):  # covers rename from .crdownload/.tmp and moves into the folder
        if not e.is_directory:
            enqueue(e.dest_path, "moved")


def main():
    lock = socket.socket()
    try:
        lock.bind(("127.0.0.1", LOCK_PORT))
    except OSError:
        log.info("Another watcher instance is already running; exiting.")
        return
    if not os.path.isdir(WATCH_DIR):
        log.error("Watch folder not found: %s  (set the right path in %s)", WATCH_DIR, CONFIG_FILE)
        sys.exit(1)
    state.update(load_state())
    threading.Thread(target=worker, daemon=True).start()
    observer = Observer()
    observer.schedule(Handler(), WATCH_DIR, recursive=False)
    observer.start()
    log.info("Watcher started (pid %s), watching %s", os.getpid(), WATCH_DIR)
    # catch up on videos that arrived while the watcher was off (or before it was installed)
    for name in sorted(os.listdir(WATCH_DIR)):
        path = os.path.join(WATCH_DIR, name)
        if name.endswith(".partial.mp3"):  # left by a killed conversion; that video is redone below
            with contextlib.suppress(OSError):
                os.remove(path)
        elif path not in state and not os.path.exists(mp3_path_for(path)):
            enqueue(path, "existing")
    while observer.is_alive():
        observer.join(5)
    log.error("Observer stopped unexpectedly; exiting so the service manager restarts it")
    sys.exit(1)


if __name__ == "__main__":
    main()
