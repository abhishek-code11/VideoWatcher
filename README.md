# Video Watcher: automatic MP4 to MP3

Every `.mp4` saved into the watched folder (default `%USERPROFILE%\Videos\Captures`) is converted
automatically to `mp3_<name>_Output.mp3`, saved next to the video. It runs in the background from logon,
waits until a video has finished saving, converts one video at a time, never converts the same video twice,
and never overwrites an existing MP3.

## Set up on a new PC (one time)

1. Install Python 3 from python.org and tick **Add python.exe to PATH**.
2. Copy this folder anywhere, for example `C:\Users\<you>\VideoWatcher`. Copy only
   `video_watcher.py`, `convertmp4to3.py`, `manage.ps1`, `requirements.txt` and `README.md`,
   not `processed_videos.json` or `video_watcher.log` (they hold the previous owner's history).
3. Open PowerShell in that folder and run:

   ```
   powershell -ExecutionPolicy Bypass -File .\manage.ps1 install
   ```

   To watch a different folder, add it to the end: `-WatchDir "D:\My Videos"`

## Everyday commands

Run from this folder: `powershell -ExecutionPolicy Bypass -File .\manage.ps1 <command>`

| Command     | What it does                                                        |
|-------------|---------------------------------------------------------------------|
| `status`    | Is it running, which folder it watches, last log lines              |
| `logs`      | Follow the log live (Ctrl+C to quit)                                |
| `stop`      | Stop it; stays off, even after logon, until `start`                 |
| `start`     | Start it again                                                      |
| `restart`   | Stop + start                                                        |
| `unprotect` | Allow deleting or renaming the files here (`protect` turns it back on) |
| `uninstall` | Remove the background task and the protection                       |

## Good to know

- Videos already in the folder before setup are not converted. To convert one, move it out and back in.
- The script files are protected against accidental deletion. To move or delete this folder,
  run `uninstall` first (or `unprotect`). After moving it, run `install` again from the new location.
- The conversion log is `video_watcher.log`. The list of converted videos is `processed_videos.json`.
