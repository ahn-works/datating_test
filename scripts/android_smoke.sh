#!/usr/bin/env bash
# 가상 안드로이드 폰에 debug APK 를 깔고 켜서 화면과 앱 로그를 남긴다. (GitHub Actions android-smoke.yml 전용)
# 사용: scripts/android_smoke.sh <apk> <결과 폴더>
# 통과 기준: Firebase 가 켜지고, 앱이 죽지 않는다. 화면 내용은 찍힌 그림으로 사람이 본다.
set -euo pipefail
APK="$1"
OUT="$2"
APP=com.codenmood.oomu
mkdir -p "$OUT"

SDK="${ANDROID_HOME:?}"
BIN="$SDK/cmdline-tools/latest/bin"
# avdmanager 와 emulator 가 서로 다른 폴더를 보지 않게 한곳으로 정한다.
export ANDROID_AVD_HOME="$HOME/.android/avd"
mkdir -p "$ANDROID_AVD_HOME"
IMAGE='system-images;android-34;google_apis;x86_64'
set +o pipefail
yes | "$BIN/sdkmanager" --install "$IMAGE" emulator platform-tools > /dev/null
echo no | "$BIN/avdmanager" create avd --force -n oomu -k "$IMAGE" -d pixel_5 > /dev/null
set -o pipefail

"$SDK/emulator/emulator" -avd oomu -no-window -gpu swiftshader_indirect -no-snapshot \
  -noaudio -no-boot-anim > "$OUT/emulator.txt" 2>&1 &
EMULATOR=$!
trap 'kill "$EMULATOR" 2>/dev/null || true' EXIT

adb="$SDK/platform-tools/adb"
sleep 5
kill -0 "$EMULATOR" 2>/dev/null || { cat "$OUT/emulator.txt"; echo '실패: 가상 폰이 켜지지 않았다'; exit 1; }
timeout 300 "$adb" wait-for-device
timeout 300 bash -c "until [ \"\$('$adb' shell getprop sys.boot_completed | tr -d '\r')\" = 1 ]; do sleep 3; done"
"$adb" shell settings put global window_animation_scale 0
"$adb" install -r "$APK" > /dev/null
"$adb" logcat -c
"$adb" shell am start -W -n "$APP/.MainActivity"

for at in 20 60; do
  sleep "$([ "$at" = 20 ] && echo 20 || echo 40)"
  "$adb" exec-out screencap -p > "$OUT/home_${at}s.png"
done
"$adb" logcat -d -v time flutter:V AndroidRuntime:E '*:S' > "$OUT/app_log.txt"
grep -vc '^---' "$OUT/app_log.txt" || true

"$adb" shell pidof "$APP" > /dev/null || { echo '실패: 앱이 꺼졌다'; exit 1; }
if grep -E 'Firebase init error|FATAL EXCEPTION' "$OUT/app_log.txt"; then
  echo '실패: Firebase 가 켜지지 않았거나 앱이 죽었다'
  exit 1
fi
echo '통과: Firebase 가 켜졌고 앱이 떠 있다'
