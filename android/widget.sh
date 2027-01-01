#!/bin/sh
# Puts the widget on the home screen of the running emulator the way a person does, and takes pictures. Uses the debug app's sample trips.
mkdir -p shots
app=com.roopesh.togetherwhere
shoot() { adb exec-out screencap -p > "shots/$1.png"; }
# The middle of the first thing on the screen whose text or description has these words
spot() {
  adb shell uiautomator dump /sdcard/ui.xml >/dev/null 2>&1
  adb exec-out cat /sdcard/ui.xml | tr '>' '\n' | grep -iE "(text|content-desc)=\"[^\"]*$1" | head -1 |
    sed -E 's/.*bounds="\[([0-9]+),([0-9]+)\]\[([0-9]+),([0-9]+)\]".*/\1 \2 \3 \4/' | awk '{ print int(($1 + $3) / 2), int(($2 + $4) / 2) }'
}
press() { at=$(spot "$1"); echo "$1: $at"; [ -n "$at" ] && adb shell input tap $at; }

adb install -r app/build/outputs/apk/debug/app-debug.apk
adb shell settings put global hide_error_dialogs 1
adb shell input keyevent HOME; sleep 8
adb shell am start -W -n $app/.MainActivity --es demo widget; sleep 8
shoot asks
press "Add to home screen" || press "Add automatically" || press "^Add"
sleep 6
adb shell input keyevent HOME; sleep 6
shoot home-light
adb shell cmd uimode night yes; sleep 8
shoot home-dark
adb shell cmd uimode night no; sleep 4
# The list that holding the widget and its settings opens
id=$(adb shell dumpsys appwidget | grep -A3 "TripWidgetReceiver" | grep -oE "id=[0-9]+" | head -1 | cut -d= -f2)
echo "widget $id"
adb shell dumpsys appwidget | grep -n -B2 -A8 togetherwhere | head -60
adb shell am start -W -a android.appwidget.action.APPWIDGET_CONFIGURE -n $app/.widget.PickTripActivity --ei appWidgetId "${id:-1}"; sleep 4
shoot pick
press "Spring getaway"; sleep 6
adb shell input keyevent HOME; sleep 4
shoot home-picked
# A tap opens the app
press "Spring getaway"; sleep 6
shoot tapped
adb logcat -d | grep -iE "AndroidRuntime|GlanceAppWidget|Togetherwhere" | tail -40 || true
