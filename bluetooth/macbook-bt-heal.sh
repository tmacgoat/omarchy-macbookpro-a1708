#!/usr/bin/env bash
set -euo pipefail

has_controller() {
  /usr/bin/bluetoothctl list 2>/dev/null | grep -q '^Controller '
}

# Wait briefly for bluetoothd/hci0 on fresh boot
for _ in 1 2 3 4 5; do
  if has_controller; then
    exit 0
  fi
  sleep 1
done

for attempt in 1 2; do
  /usr/bin/logger -t macbook-bt-heal "No Bluetooth controller detected; reloading hci_uart (attempt ${attempt})"
  /usr/bin/modprobe -r hci_uart 2>/dev/null || true
  sleep 2
  /usr/bin/modprobe hci_uart
  sleep 2
  if has_controller; then
    /usr/bin/logger -t macbook-bt-heal "Bluetooth controller recovered on attempt ${attempt}"
    exit 0
  fi
done

/usr/bin/logger -t macbook-bt-heal "Bluetooth controller still missing after hci_uart reload attempts"
exit 1
