#!/bin/bash
# Utwardza sshd: logowanie TYLKO kluczem (hasło wyłączone), root zablokowany,
# dopuszczony tylko bieżący użytkownik (AllowUsers).
# Kolejność na świeżej maszynie: ssh-key-unlock on → ssh-copy-id z klienta
# → ssh-key-unlock off. Podgląd stanu: ssh-key-unlock (bez argumentu).
set -euo pipefail

USER_NAME="${SUDO_USER:-$(id -un)}"

sudo tee /etc/ssh/sshd_config.d/50-dotfiles-hardening.conf >/dev/null <<EOF
# Dotfiles: hardening sshd (setup/tweaks/sshd.sh)
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
MaxAuthTries 3
LoginGraceTime 30
AllowUsers $USER_NAME
EOF

sudo sshd -t || { echo "BŁĄD: sshd -t nie przeszedł — nie restartuję sshd"; exit 1; }
sudo systemctl enable --now sshd.service
sudo systemctl restart sshd.service
echo "OK: sshd utwardzony — logowanie tylko kluczem, użytkownik: $USER_NAME"
