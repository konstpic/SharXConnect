#!/usr/bin/env bash
# Сборка LibXray.xcframework из [XTLS/libXray](https://github.com/XTLS/libXray) (обёртка над
# [XTLS/Xray-core](https://github.com/XTLS/Xray-core)). Используется официальный скрипт
# `python3 build/main.py apple gomobile`, как в README upstream; перед запуском подменяем
# только цели gomobile (по умолчанию: iOS + Simulator + Mac Catalyst, без Android и нативного macOS).
#
# Зависимости (macOS):
#   Xcode + «iOS Simulator Runtime»
#   brew install go python3
#
# Переменные окружения:
#   LIBXRAY_GIT_REF      — ветка или тег libXray (по умолчанию: main)
#   LIBXRAY_IOS_VERSION  — минимальная iOS для gomobile (по умолчанию: 18.0)
#   LIBXRAY_TARGETS      — список целей gomobile через запятую
#                          (по умолчанию: ios,iossimulator,maccatalyst).
#                          Допустимо: ios, iossimulator, maccatalyst, macos.
#
# Результат: Vendor/LibXrayLocal/LibXray.xcframework со срезами:
#   ios-arm64                         (iPhone/iPad)
#   ios-arm64_x86_64-simulator        (iOS Simulator)
#   ios-arm64_x86_64-maccatalyst      (Mac Catalyst)
#
# Версия Xray внутри LibXray задаётся upstream (тег/ветка libXray и зависимость на Xray-core).
# Outbound’ы вроде hysteria (Hysteria2) и транспорты (xhttp и т.д.) нужно сверять с релизом Xray;
# при необходимости обновите LIBXRAY_GIT_REF и пересоберите.

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DST="${ROOT}/Vendor/LibXrayLocal"
SRC="${ROOT}/Build/libxray-src"
REF="${LIBXRAY_GIT_REF:-main}"
IOS_VER="${LIBXRAY_IOS_VERSION:-18.0}"
TARGETS="${LIBXRAY_TARGETS:-ios,iossimulator,maccatalyst}"

export GOTOOLCHAIN="${GOTOOLCHAIN:-auto}"
export GOPATH="${GOPATH:-${HOME}/go}"
export PATH="/opt/homebrew/bin:/usr/local/bin:${GOPATH}/bin:${PATH}"

for cmd in git go python3; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "error: required command not found: ${cmd} (hint: brew install go python3)" >&2
    exit 1
  fi
done

mkdir -p "${ROOT}/Build" "${DST}"

if [[ ! -d "${SRC}/.git" ]]; then
  rm -rf "${SRC}"
  git clone --depth 1 "https://github.com/XTLS/libXray.git" "${SRC}" --branch "${REF}"
else
  echo "Updating existing clone at ${SRC} …"
  git -C "${SRC}" fetch --depth 1 origin "${REF}"
  git -C "${SRC}" checkout FETCH_HEAD
fi

APPLE_PY="${SRC}/build/app/apple_gomobile.py"
if [[ ! -f "${APPLE_PY}" ]]; then
  echo "error: missing ${APPLE_PY}" >&2
  exit 1
fi

git -C "${SRC}" checkout -- build/app/apple_gomobile.py
# Выбираем цели gomobile (см. $TARGETS) и выравниваем минимальную iOS с приложением.
sed -i '' "s/\"ios,iossimulator,macos,maccatalyst\"/\"${TARGETS}\"/g" "${APPLE_PY}"
sed -i '' "s/\"15.0\"/\"${IOS_VER}\"/g" "${APPLE_PY}"

echo "Running upstream Apple gomobile build (patched targets) …"
( cd "${SRC}/build" && python3 main.py apple gomobile )

if [[ ! -d "${SRC}/LibXray.xcframework" ]]; then
  echo "error: expected ${SRC}/LibXray.xcframework" >&2
  exit 1
fi

rm -rf "${DST}/LibXray.xcframework"
cp -R "${SRC}/LibXray.xcframework" "${DST}/"

echo "Done: ${DST}/LibXray.xcframework"
echo "Open the Xcode project and build (SwiftPM: LibXrayLocal)."
