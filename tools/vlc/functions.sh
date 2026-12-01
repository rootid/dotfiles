#!/usr/bin/env zsh

VLC="$HOME/Applications/VLC.app/Contents/MacOS/VLC"

# Install cli by building code
# https://handbrake.fr/docs/en/latest/developer/build-mac.html
# Issue SSL: CERTIFICATE_VERIFY_FAILED Fix - https://stackoverflow.com/questions/27835619/urllib-and-ssl-certificate-verify-failed-error
# file updated - make/df-fetch.py
HBCLI=HandBrakeCLI

function go_vlc_open_all_mp4() {
  find "$PWD" -name "*mp4" -type f -exec "$VLC" --rate 2.0 --playlist-autostart --playlist-tree '{}' +
}

function go_vlc_play_2x() {
  "$VLC" --rate 2.0 --playlist-autostart "$1"
}

function go_vlc_clear_playlist() {
  if pgrep -x "VLC" >/dev/null; then
    osascript -e 'tell application "VLC" to quit' >/dev/null 2>&1
    sleep 1
  fi

  # Clear VLC's internal recent media and resume points
  defaults delete org.videolan.vlc recentlyPlayedMedia 2>/dev/null
  defaults delete org.videolan.vlc recentlyPlayedMediaList 2>/dev/null
  defaults delete org.videolan.vlc NSRecentDocumentsRecords 2>/dev/null

  # Clear macOS Dock recent documents for VLC via SharedFileList XPC (bypasses TCC folder restriction)
  osascript -l JavaScript -e '
    ObjC.import("CoreServices");
    $.SFLManager.sharedInstance.recentDocumentsForBundleIdentifier("org.videolan.vlc").removeAllItems;
  ' >/dev/null 2>&1

  killall Dock 2>/dev/null
  echo "Cleared VLC playlist and Dock recent items."
}

function go_video_compress() {
  $HBCLI -i $1 -o $1_convert.mp4 -e x265 -q 22 -r 15 -B 64 -X 960 -O
}

# convert "a b c" to "a_b_c"
# eg. go_file_remove_space a\ b\ c.t
function go_file_remove_space() {
  mv "$1" `echo $1 | tr ' ' '_'`
}
