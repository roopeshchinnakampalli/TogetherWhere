#!/bin/sh
# Takes a picture of each screen on the running emulator, using the sample trip in the debug app.
set -e
mkdir -p shots
adb install -r app/build/outputs/apk/debug/app-debug.apk
# The system on a slow machine can show "Pixel Launcher isn't responding" over the app
adb shell settings put global hide_error_dialogs 1
for look in light dark; do
  night=no; prefix=
  [ "$look" = dark ] && night=yes && prefix=dark-
  adb shell cmd uimode night "$night"
  for screen in welcome age ageindia young first trips create join people new trip triplow tripfull dates place suggest picked allset answer consent group searching matches vote paused things ideas idea costs cost settle chat chatlink chatpaste chatadd nophotos photos addphoto bookings booking packing remind dateset pay upi square account; do
    adb shell am force-stop com.roopesh.togetherwhere
    adb shell am force-stop com.google.android.apps.nexuslauncher   # takes its notice away too
    if [ "$screen" = welcome ]; then
      adb shell am start -W -n com.roopesh.togetherwhere/.MainActivity
    else
      adb shell am start -W -n com.roopesh.togetherwhere/.MainActivity --es demo "$screen"
    fi
    sleep 5
    case "$screen" in trips|first|trip|triplow|tripfull|chat|allset|place|suggest|picked|matches|vote|paused|ideas)
      # The map takes a while to draw without a graphics chip
      adb exec-out screencap -p > "shots/early-$prefix$screen.png"
      sleep 10;;
    esac
    adb exec-out screencap -p > "shots/$prefix$screen.png"
  done
done
# The name under the icon, in the app list and then dragged onto the home screen
spot() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1 || true
  adb exec-out cat /sdcard/ui.xml | tr '>' '\n' | grep 'text="TogetherWR' | head -1 |
    sed -E 's/.*bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]".*/\1 \2 \3 \4/'
}
adb shell cmd uimode night no
adb shell input keyevent HOME; sleep 8
adb shell input swipe 540 1900 540 500 300; sleep 5
at=$(spot)
for i in 1 2 3; do
  [ -n "$at" ] && break
  adb shell input swipe 540 1800 540 900 600; sleep 3
  at=$(spot)
done
adb exec-out screencap -p > shots/launcher-apps.png
if [ -n "$at" ]; then
  set -- $at
  adb shell input draganddrop $((($1 + $3) / 2)) $((($2 + $4) / 2)) 540 1000 2500; sleep 4
  adb shell input keyevent HOME; sleep 3
  adb exec-out screencap -p > shots/launcher-home.png
else
  echo "The app's icon wasn't found in the app list"
fi
# Says why if the app or the map failed
adb logcat -d | grep -iE "AndroidRuntime|maplibre|Mbgl" | tail -40 || true
