#!/bin/bash
# Włącza usługę Docker i dodaje użytkownika do grupy docker
# (członkostwo grupy działa po przelogowaniu).
sudo systemctl enable --now docker.service
sudo usermod -aG docker "$(id -un)"
echo "OK: docker włączony"
