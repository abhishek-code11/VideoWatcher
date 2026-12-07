# Video Watcher: automatic MP4 to MP3 (Windows and Linux)

Every `.mp4` in the watched folder (default `~/Videos/Captures`) is converted to `mp3_<name>_Output.mp3`,
saved next to the video. This covers videos that are already in the folder and new ones as they arrive.
It runs in the background from logon,
waits until a video has finished saving, converts one video at a time, never converts the same video twice,
and never overwrites an existing MP3.

## Set up on a new PC (one time)

Copy only `video_watcher.py`, `convertmp4to3.py`, `manage.ps1`, `manage.sh`, `requirements.txt` and
`README.md` into a folder anywhere. Do not copy `processed_videos.json`, `video_watcher.log` or `.venv`:
they belong to the previous install.

**Windows**: install Python 3 from python.org and tick **Add python.exe to PATH**. Then open PowerShell in that folder:

```
powershell -ExecutionPolicy Bypass -File .\manage.ps1 install -WatchDir "D:\My Videos"
```

**Linux** (systemd, e.g. Ubuntu/Fedora/Debian): you need `python3` and `python3-venv`
(`sudo apt install python3 python3-venv`). Then open a terminal in that folder:

```
bash manage.sh install "/home/me/My Videos"
```

If you leave the folder out, it watches `~/Videos/Captures`. To switch to a different folder later,
run `install` again with the new folder.

## Everyday commands

Windows: `powershell -ExecutionPolicy Bypass -File .\manage.ps1 <command>`
Linux: `bash manage.sh <command>`

| Command     | What it does                                                        |
|-------------|---------------------------------------------------------------------|
| `status`    | Is it running, which folder it watches, last log lines              |
| `logs`      | Follow the log live (Ctrl+C to quit)                                |
| `stop`      | Stop it; stays off, even after logon, until `start`                 |
| `start`     | Start it again (also converts any videos that arrived while it was off) |
| `restart`   | Stop + start                                                        |
| `unprotect` | Windows only: allow deleting or renaming the files here (`protect` turns it back on) |
| `uninstall` | Remove the background task/service (and on Windows, the protection) |

## Good to know

- On every start, it converts all videos in the folder that don't have an MP3 yet. Subfolders are not included.
- Windows: the script files are protected against accidental deletion. To move or delete this folder,
  run `uninstall` first (or `unprotect`). After moving it, run `install` again from the new location.
- Linux: it runs as a systemd *user* service while you are logged in. To keep it running on a server
  with nobody logged in, run `sudo loginctl enable-linger $USER` once.
  Python packages go into a `.venv` folder here, not system-wide.
- The conversion log is `video_watcher.log`. The list of converted videos is `processed_videos.json`.
