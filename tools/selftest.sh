#!/bin/zsh
# Runs the in-app self-test with settings in /tmp. Exit code 0 when every check passed.
set -u
rm -rf ~/Library/Saved\ Application\ State/com.rosskeen.moyo.savedState
settings=/tmp/Moyo-self
rm -rf $settings && mkdir -p $settings
APP_SETTINGS=$settings ~/Applications/Moyo.app/Contents/MacOS/Moyo --selftest
