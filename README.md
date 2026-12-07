# Video Watcher: automatic MP4/WebM to MP3 (Windows and Ubuntu/Linux)

Every `.mp4` or `.webm` video in the watched folder is converted to `mp3_<name>_Output.mp3`, saved next to the
video. This covers videos that are already in the folder and new ones as they arrive. By default it watches
`~/Videos/Captures` (Windows screen recordings) or `~/Videos/Screencasts` (Ubuntu's built-in screen recorder).
It runs in the background from logon,
waits until a video has finished saving, converts one video at a time, never converts the same video twice,
and never overwrites an existing MP3.

## Set up on a new PC (one time)

Clone or copy this folder anywhere. Do not copy `processed_videos.json`, `video_watcher.log` or `.venv`
from another PC: they belong to that install.

**Windows**: install Python 3 from python.org and tick **Add python.exe to PATH**. Then open PowerShell in that folder:

```
powershell -ExecutionPolicy Bypass -File .\manage.ps1 install
```

**Ubuntu / Linux** (systemd): you need `python3` and `python3-venv`
(`sudo apt install python3 python3-venv`). Then open a terminal in that folder:

```
bash manage.sh install
```

To use a different folder, add it to the end: `-WatchDir "D:\My Videos"` (Windows) or
`bash manage.sh install "/home/me/My Videos"` (Linux). This replaces what's in `watch_folder.txt`.

## Choosing the folder: `watch_folder.txt`

The folders to watch are listed in **`watch_folder.txt`**, one path per line. Lines starting with `#` are
ignored. Each computer uses the **first folder in the list that exists on it**, so the same file works on
Windows and Ubuntu:

```
~/Videos/Captures
~/Videos/Screencasts
D:\My Videos
```

`~` means your home folder on both systems. Quotes are fine. After editing, run `restart`.

On Ubuntu, `~/Videos/Screencasts` is created by the first screen recording. If install says no folder
exists, make one recording first or run `mkdir -p ~/Videos/Screencasts`.

## Everyday commands

Windows: `powershell -ExecutionPolicy Bypass -File .\manage.ps1 <command>`
Linux: `bash manage.sh <command>`

| Command     | What it does                                                        |
|-------------|---------------------------------------------------------------------|
| `status`    | Is it running, which folder it watches, last log lines              |
| `restart`   | Use after editing `watch_folder.txt`                                |
| `logs`      | Follow the log live (Ctrl+C to quit)                                |
| `stop`      | Stop it; stays off, even after logon, until `start`                 |
| `start`     | Start it again (also converts any videos that arrived while it was off) |
| `unprotect` | Windows only: allow deleting or renaming the files here (`protect` turns it back on) |
| `uninstall` | Remove the background task/service (and on Windows, the protection) |

## Good to know

- On every start, it converts all videos in the folder that don't have an MP3 yet. Subfolders are not included.
- Stopping or restarting during a conversion is safe. The MP3 is written as `*.partial.mp3` and renamed when
  done. A cut-off conversion is cleaned up and redone on the next start.
- Some screen recordings have no sound (e.g. Ubuntu's recorder on some versions). These are skipped, with
  "no audio track" in the log.
- Windows: the script files are protected against accidental deletion. To move or delete this folder,
  run `uninstall` first (or `unprotect`). After moving it, run `install` again from the new location.
- Linux: it runs as a systemd *user* service while you are logged in. To keep it running on a server
  with nobody logged in, run `sudo loginctl enable-linger $USER` once.
  Python packages go into a `.venv` folder here, not system-wide.
- The conversion log is `video_watcher.log`. The list of converted videos is `processed_videos.json`.
  Both are machine-specific and are not committed to git.
