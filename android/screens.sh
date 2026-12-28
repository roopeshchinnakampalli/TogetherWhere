#!/bin/sh
set -e
mkdir -p shots
adb install -r app/build/outputs/apk/debug/app-debug.apk
for t in texture surface circle; do
  adb shell am force-stop com.roopesh.bunchaway
  adb logcat -c
  adb shell am start -W -n com.roopesh.bunchaway/.MainActivity --es demo place --es try $t
  sleep 5; adb exec-out screencap -p > shots/$t-5.png
  sleep 20; adb exec-out screencap -p > shots/$t-25.png
  adb shell input swipe 500 700 600 800 600
  sleep 3; adb exec-out screencap -p > shots/$t-moved.png
  echo "=== $t"; adb logcat -d | grep -E "MapTry|Mbgl|AndroidRuntime" | cut -c1-300 | uniq -c -f 6 | tail -40
done
