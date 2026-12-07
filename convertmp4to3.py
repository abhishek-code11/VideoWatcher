import moviepy.editor as mp
import os
import sys

def convert_mp4_to_mp3(mp4_path, mp3_path):
    clip = mp.VideoFileClip(mp4_path)
    clip.audio.write_audiofile(mp3_path)

if __name__ == "__main__":
    mp4_file = "Call_Finaance_not_imp.mp4"
    if len(sys.argv) > 1:  # path passed by video_watcher.py
        mp4_file = sys.argv[1]
    base_name = os.path.splitext(os.path.basename(mp4_file))[0]
    # MP3 goes next to the video ("" dir = current dir, same as before)
    mp3_file = os.path.join(os.path.dirname(mp4_file), f"mp3_{base_name}_Output.mp3")
    convert_mp4_to_mp3(mp4_file, mp3_file)
