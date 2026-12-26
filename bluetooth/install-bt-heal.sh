#!/usr/bin/env bash
# Install the MacBookPro14,1 Bluetooth auto-heal service.
# Reloads hci_uart at boot if bluetoothctl sees no controller.
#
#   sudo bash bluetooth/install-bt-heal.sh
set -euo pipefail

SCRIPT_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

if [[ ${EUID} -ne 0 ]]; then
    echo "Please run with sudo: sudo bash ${SCRIPT_DIR}/install-bt-heal.sh" >&2
    exit 1
fi

[[ -f ${SCRIPT_DIR}/macbook-bt-heal.sh ]] || { echo "Missing macbook-bt-heal.sh" >&2; exit 1; }
[[ -f ${SCRIPT_DIR}/macbook-bt-heal.service ]] || { echo "Missing macbook-bt-heal.service" >&2; exit 1; }

install -D -m 0755 "${SCRIPT_DIR}/macbook-bt-heal.sh" /usr/local/sbin/macbook-bt-heal
install -D -m 0644 "${SCRIPT_DIR}/macbook-bt-heal.service" /etc/systemd/system/macbook-bt-heal.service

systemctl daemon-reload
systemctl enable --now macbook-bt-heal.service

echo "macbook-bt-heal.service enabled."
systemctl is-enabled macbook-bt-heal.service
