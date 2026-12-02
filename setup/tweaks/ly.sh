#!/bin/bash
# Włącza ly jako menedżera logowania (potrzebny dla sesji i3).
# Fedora: zwykłe ly.service; Arch: szablon ly@tty1 + wyłączenie getty@tty1.
# Wymaga: pakiet ly (jest na liście setup/packages-*.txt).
set -e
if sudo systemctl enable ly.service 2>/dev/null; then
    echo "OK: ly.service włączony"
    exit 0
fi
sudo systemctl enable ly@tty1.service
sudo systemctl disable getty@tty1.service 2>/dev/null || true
echo "OK: ly@tty1 włączony (Arch)"
