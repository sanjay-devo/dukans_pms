#!/usr/bin/env bash
# Runs inside the emulator: (1) cold-launch the RELEASE apk and check for a
# crash, (2) run the integration smoke test (debug build) over main screens.
set -u
mkdir -p /tmp/smoke
PKG=com.dukansindia.icc
adb install -r /tmp/apk/app-release.apk
adb logcat -c
adb shell am start -W -n $PKG/.MainActivity
sleep 30
adb logcat -d > /tmp/smoke/release-logcat.txt
adb exec-out screencap -p > /tmp/smoke/release-launch.png || true
PID=$(adb shell pidof $PKG | tr -d '\r')
FATAL=$(grep -c "FATAL EXCEPTION" /tmp/smoke/release-logcat.txt || true)
echo "release pid=[$PID] fatal=$FATAL"
grep -A30 "FATAL EXCEPTION" /tmp/smoke/release-logcat.txt | head -60 || true
RC=0
if [ -z "$PID" ] || [ "$FATAL" != "0" ]; then echo "RELEASE LAUNCH FAILED"; RC=1; else echo "RELEASE LAUNCH OK"; fi
adb uninstall $PKG || true
timeout 900 flutter test integration_test/smoke_test.dart -d emulator-5554 -r expanded 2>&1 | tee /tmp/smoke/integration.txt
IT=${PIPESTATUS[0]}
echo "integration exit=$IT"
adb logcat -d | grep -E "FATAL EXCEPTION|flutter" | tail -80 || true
[ "$IT" != "0" ] && RC=1
exit $RC
