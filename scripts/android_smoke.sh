#!/usr/bin/env bash
# 가상 안드로이드 폰에 debug APK 를 깔고 켜서 화면과 앱 로그를 남긴다. (GitHub Actions android-smoke.yml 전용)
# 사용: scripts/android_smoke.sh <apk> <결과 폴더>
# 통과 기준: Firebase 가 켜지고, 로그인 요청이 Firebase Auth 까지 가고, 앱이 죽지 않는다.
# 실제 계정 로그인은 하지 않는다. 화면 내용은 찍힌 그림으로 사람이 본다.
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
# 없는 주소로 로그인을 한 번 눌러 Firebase Auth 까지 요청이 가는지 본다(계정은 만들어지지 않는다).
# 좌표는 pixel_5(1080x2340) 로그인 화면 기준이다. 화면 키보드가 뜨면 입력칸이 밀리므로 닫고 누른다.
close_keyboard() {
  if "$adb" shell dumpsys input_method | grep -q 'mInputShown=true'; then
    "$adb" shell input keyevent 4
    sleep 3
  fi
}
"$adb" shell input tap 540 943
sleep 3
"$adb" shell input text 'nobody@example.com'
sleep 2
close_keyboard
"$adb" shell input tap 540 1108
sleep 3
"$adb" shell input text 'not-a-real-password'
sleep 3
"$adb" exec-out screencap -p > "$OUT/login_filled.png"
"$adb" shell input keyevent 66
sleep 2
"$adb" exec-out screencap -p > "$OUT/login_try.png"
sleep 10
"$adb" logcat -d -v time flutter:V AndroidRuntime:E FirebaseAuth:V '*:S' > "$OUT/app_log.txt"
grep -vc '^---' "$OUT/app_log.txt" || true

"$adb" shell pidof "$APP" > /dev/null || { echo '실패: 앱이 꺼졌다'; exit 1; }
if grep -E 'Firebase init error|FATAL EXCEPTION|core/no-app' "$OUT/app_log.txt"; then
  echo '실패: Firebase 가 켜지지 않았거나 앱이 죽었다'
  exit 1
fi
grep -q 'nobody@example.com' "$OUT/app_log.txt" || { echo '실패: 로그인 요청이 Firebase Auth 까지 가지 않았다'; exit 1; }
echo '통과: Firebase 가 켜졌고, 로그인 요청이 Firebase Auth 까지 갔고, 앱이 떠 있다'
