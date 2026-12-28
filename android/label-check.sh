#!/bin/sh
# Temporary: how each possible name looks in the app list and on the home screen
mkdir -p labels
adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell settings put global hide_error_dialogs 1
adb shell input keyevent HOME; sleep 10
at_label() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb exec-out cat /sdcard/ui.xml > labels/ui.xml
  tr '>' '\n' < labels/ui.xml | grep -E "(text|content-desc)=\"$1\"" | head -1 |
    sed -E 's/.*bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]".*/\1 \2 \3 \4/'
}
n=0
for label in "Together Where" "Togetherwhere" "Togwhere" "Twhere" "ToWhere"; do
  adb shell input keyevent HOME; sleep 3
  adb shell input swipe 540 1900 540 500 300; sleep 4
  at=
  for i in 1 2 3 4 5; do
    at=$(at_label "$label"); [ -n "$at" ] && break
    adb shell input swipe 540 1800 540 1000 800; sleep 2
  done
  echo "$label: $at"
  adb exec-out screencap -p > "labels/apps-$n.png"
  [ -n "$at" ] || { cp labels/ui.xml "labels/missing-$n.xml"; n=$((n + 1)); continue; }
  set -- $at
  x=$((200 + (n % 3) * 340)); y=$((900 + (n / 3) * 350))
  adb shell input draganddrop $((($1 + $3) / 2)) $((($2 + $4) / 2)) $x $y 2500; sleep 4
  n=$((n + 1))
done
adb shell input keyevent HOME; sleep 3
adb exec-out screencap -p > labels/home.png
adb shell dumpsys package com.google.android.apps.nexuslauncher | grep versionName | head -1
rm -f labels/ui.xml
