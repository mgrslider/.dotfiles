#!/bin/bash
# Arch: włącza repozytorium [multilib] w /etc/pacman.conf — wymagane dla steam.
# Uruchom PRZED zaznaczeniem steam na liście pakietów.
set -e
if grep -q '^\[multilib\]' /etc/pacman.conf; then
    echo "OK: multilib już włączone"
    exit 0
fi
sudo sed -i 's/^#\[multilib\]/[multilib]/; /^#Include = \/etc\/pacman.d\/mirrorlist-nonlibre$/s/^#//' /etc/pacman.conf
sudo pacman -Sy --noconfirm
echo "OK: [multilib] włączone"
