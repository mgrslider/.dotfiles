#!/bin/bash
# Fedora: włącza COPR z ghostty — wymagane PRZED instalacją pakietu ghostty.
set -e
sudo dnf copr enable -y scottames/ghostty
echo "OK: COPR scottames/ghostty włączony"
