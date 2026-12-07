import moviepy.editor as mp
import os
import sys

def convert_mp4_to_mp3(mp4_path, mp3_path):
    # Write under a temp name and rename only when complete, so a conversion that is killed
    # (stop/restart/shutdown) never leaves a half-written MP3 that looks finished.
    # The name must still end in .mp3: ffmpeg picks the format from it.
    tmp = mp3_path[:-len(".mp3")] + ".partial.mp3"
    clip = mp.VideoFileClip(mp4_path)
    try:
        if clip.audio is None:  # e.g. a screen recording made without sound
            sys.exit("no audio track in this video, nothing to convert")
        clip.audio.write_audiofile(tmp)
        os.replace(tmp, mp3_path)
    finally:
        clip.close()
        if os.path.exists(tmp):
            os.remove(tmp)

if __name__ == "__main__":
    mp4_file = "Call_Finaance_not_imp.mp4"
    if len(sys.argv) > 1:  # path passed by video_watcher.py
        mp4_file = sys.argv[1]
    base_name = os.path.splitext(os.path.basename(mp4_file))[0]
    # MP3 goes next to the video ("" dir = current dir, same as before)
    mp3_file = os.path.join(os.path.dirname(mp4_file), f"mp3_{base_name}_Output.mp3")
    convert_mp4_to_mp3(mp4_file, mp3_file)
