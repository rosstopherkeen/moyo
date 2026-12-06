#!/bin/zsh
# Snapshots of every window page and Settings tab in light and dark, with settings in /tmp.
# Usage: tools/snap.sh            all pages
#        APP_SNAPSHOT_PAGES=viewer,settings tools/snap.sh
set -u
app=~/Applications/Moyo.app/Contents/MacOS/Moyo
settings=/tmp/Moyo-test
shots=/tmp/Moyo-shots
# A crashed run leaves saved window state, and the next launch would wait on a "reopen windows?" alert.
rm -rf ~/Library/Saved\ Application\ State/com.rosskeen.moyo.savedState
rm -rf $settings $shots && mkdir -p $settings
APP_SETTINGS=$settings APP_SNAPSHOT=$shots $app "$@"
