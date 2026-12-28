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
  for screen in welcome first trips create join people trip dates place suggest picked allset answer consent group searching matches vote paused ideas idea costs cost settle square account; do
    adb shell am force-stop com.roopesh.togetherwhere
    adb shell am force-stop com.google.android.apps.nexuslauncher   # takes its notice away too
    if [ "$screen" = welcome ]; then
      adb shell am start -W -n com.roopesh.togetherwhere/.MainActivity
    else
      adb shell am start -W -n com.roopesh.togetherwhere/.MainActivity --es demo "$screen"
    fi
    sleep 5
    case "$screen" in trips|first|place|suggest|picked|matches|vote|paused|ideas)
      # The map takes a while to draw without a graphics chip
      adb exec-out screencap -p > "shots/early-$prefix$screen.png"
      sleep 10;;
    esac
    adb exec-out screencap -p > "shots/$prefix$screen.png"
  done
done
# Says why if the app or the map failed
adb logcat -d | grep -iE "AndroidRuntime|maplibre|Mbgl" | tail -40 || true
