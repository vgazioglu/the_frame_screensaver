#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
APPLET_ID="the-frame-screensaver@vgazioglu"
SOURCE_DIR="${PROJECT_DIR}/cinnamon-applet/${APPLET_ID}"
APPLET_DIR="${HOME}/.local/share/cinnamon/applets/${APPLET_ID}"

if [[ ! -f "${SOURCE_DIR}/metadata.json" || ! -f "${SOURCE_DIR}/applet.js" || ! -f "${SOURCE_DIR}/icon.svg" || ! -f "${SOURCE_DIR}/icon-symbolic.svg" || ! -f "${SOURCE_DIR}/icon-inactive-symbolic.svg" ]]; then
  echo "[-] Hata: Cinnamon uygulamacığı kaynak dosyaları bulunamadı." >&2
  exit 1
fi

mkdir -p "${APPLET_DIR}"
install -m 644 "${SOURCE_DIR}/metadata.json" "${APPLET_DIR}/metadata.json"
install -m 644 "${SOURCE_DIR}/applet.js" "${APPLET_DIR}/applet.js"
install -m 644 "${SOURCE_DIR}/icon.svg" "${APPLET_DIR}/icon.svg"
install -m 644 "${SOURCE_DIR}/icon-symbolic.svg" "${APPLET_DIR}/icon-symbolic.svg"
install -m 644 "${SOURCE_DIR}/icon-inactive-symbolic.svg" "${APPLET_DIR}/icon-inactive-symbolic.svg"

if command -v dbus-send >/dev/null 2>&1; then
  dbus-send --session --dest=org.Cinnamon --type=method_call \
    /org/Cinnamon org.Cinnamon.ReloadXlet \
    string:"${APPLET_ID}" string:"APPLET" >/dev/null 2>&1 || true
fi

echo "[+] Cinnamon uygulamacığı kuruldu: ${APPLET_DIR}"
echo "    Panel'e eklemek için paneli sağ tıklayın > Uygulamacıklar > Yüklü."
