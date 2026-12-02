#!/bin/bash
# Fedora: włącza RPM Fusion (free + nonfree) — wymagane dla pakietów nvidia.
# Uruchom PRZED zaznaczeniem akmod-nvidia na liście pakietów.
set -e
sudo dnf install -y "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm"
sudo dnf install -y "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm"
echo "OK: RPM Fusion włączone"
