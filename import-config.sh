#!/bin/bash
set -e

FILE="$1"
if [ -z "$FILE" ]; then
  echo "Użycie: ./import-config.sh backup_XXXXXXXX.tar.gpg"
  exit 1
fi

if ! command -v pv &>/dev/null || ! command -v gpg &>/dev/null || ! command -v tar &>/dev/null; then
  if command -v dnf &>/dev/null; then
    sudo dnf install -y pv gnupg2 tar acl
  elif command -v apt &>/dev/null; then
    sudo apt update && sudo apt install -y pv gnupg tar acl
  elif command -v pacman &>/dev/null; then
    sudo pacman -S --needed --noconfirm pv gnupg tar acl
  else
    echo "Nieznany menedżer pakietów"; exit 1
  fi
fi
# setfacl (używany niżej dla /etc/openvpn) — wymagany pakiet acl
if ! command -v setfacl &>/dev/null; then
  echo "[!] Brak setfacl — sekcje ACL zostaną pominięte (zainstaluj pakiet acl)"
fi

copy_item() {
  local src=$1 dst=$2 label=$3
  [ -e "$src" ] || { echo "  -> $label: pomijam (brak $src)"; return 0; }
  local size=$(du -sb "$src" 2>/dev/null | cut -f1)
  echo "  -> $label ($(du -sh "$src" | cut -f1))"
  mkdir -p "$dst"
  tar -C "$src" -cf - . | pv -s "$size" | tar -C "$dst" -xf -
}

RESTORE_DIR=~/backup_restore
mkdir -p "$RESTORE_DIR"

read -s -p "Podaj hasło do archiwum: " PASS; echo
SIZE=$(stat -c%s "$FILE")
gpg --batch --yes --passphrase-fd 3 -d "$FILE" 3<<<"$PASS" \
  | pv -s "$SIZE" \
  | tar -x -C "$RESTORE_DIR"
unset PASS

# SSH (opcjonalnie — tylko jeśli jest w archiwum)
if [ -d "$RESTORE_DIR/ssh" ]; then
  cp -r "$RESTORE_DIR/ssh" ~/.ssh
  chmod 700 ~/.ssh
  chmod 600 ~/.ssh/* 2>/dev/null || true
  chmod 644 ~/.ssh/*.pub 2>/dev/null || true
else
  echo "  -> ssh: pomijam (brak w archiwum)"
fi
# Fix remote dla .dotfiles
if [ -d ~/.dotfiles/.git ]; then
  git -C ~/.dotfiles remote set-url origin git@github.com:mgrslider/.dotfiles.git
fi

# OpenVPN (opcjonalnie)
if [ -d "$RESTORE_DIR/openvpn" ]; then
  sudo mkdir -p /etc/openvpn
  sudo cp -r "$RESTORE_DIR/openvpn/." /etc/openvpn/
  if command -v setfacl &>/dev/null; then
    sudo setfacl -m u:$USER:rx /etc/openvpn/client/
  fi
  # setup sudoers dla vpns (nazwa neutralna środowiskowo — nie openvpn-i3)
  echo "$USER ALL=(root) NOPASSWD: /usr/bin/systemctl start openvpn-client@*, /usr/bin/systemctl stop openvpn-client@*, /usr/bin/ls /etc/openvpn/client/" | sudo tee /etc/sudoers.d/openvpn-user > /dev/null
  sudo chmod 440 /etc/sudoers.d/openvpn-user
  sudo visudo -c
else
  echo "  -> openvpn: pomijam (brak w archiwum)"
fi

# Thunderbird (opcjonalnie)
if [ -d "$RESTORE_DIR/thunderbird" ]; then
  copy_item "$RESTORE_DIR/thunderbird" ~/.thunderbird "thunderbird"
else
  echo "  -> thunderbird: pomijam (brak w archiwum)"
fi

# Firefox (opcjonalnie) — hasła, zakładki i rozszerzenia siedzą w profilu,
# więc po przywróceniu nie trzeba nic konfigurować ani logować się ponownie.
if ls -d "$RESTORE_DIR"/firefox-* >/dev/null 2>&1; then
  if pgrep -x firefox >/dev/null 2>&1 || pgrep -x firefox-esr >/dev/null 2>&1; then
    echo "BŁĄD: Firefox jest uruchomiony — zamknij go i uruchom import ponownie (inaczej profil może się uszkodzić)"
    exit 1
  fi
fi
if [ -d "$RESTORE_DIR/firefox-xdg" ]; then
  copy_item "$RESTORE_DIR/firefox-xdg" ~/.config/mozilla "firefox (XDG ~/.config/mozilla)"
else
  echo "  -> firefox (XDG): pomijam (brak w archiwum)"
fi
if [ -d "$RESTORE_DIR/firefox-legacy" ]; then
  copy_item "$RESTORE_DIR/firefox-legacy" ~/.mozilla "firefox (legacy ~/.mozilla)"
else
  echo "  -> firefox (legacy): pomijam (brak w archiwum)"
fi
if [ -d "$RESTORE_DIR/firefox-snap-xdg" ]; then
  mkdir -p ~/snap/firefox/common/.config
  copy_item "$RESTORE_DIR/firefox-snap-xdg" ~/snap/firefox/common/.config/mozilla "firefox (snap XDG)"
else
  echo "  -> firefox (snap XDG): pomijam (brak w archiwum)"
fi
if [ -d "$RESTORE_DIR/firefox-snap-legacy" ]; then
  mkdir -p ~/snap/firefox/common
  copy_item "$RESTORE_DIR/firefox-snap-legacy" ~/snap/firefox/common/.mozilla "firefox (snap legacy)"
else
  echo "  -> firefox (snap legacy): pomijam (brak w archiwum)"
fi
# Firefox jako snap nie widzi profili poza ~/snap — gdy system ma snapa,
# zdubluj lokalnie przywrócone profile do katalogu snapa
if snap list firefox >/dev/null 2>&1; then
  if [ -d ~/.config/mozilla ] && [ ! -d ~/snap/firefox/common/.config/mozilla ]; then
    mkdir -p ~/snap/firefox/common/.config
    copy_item ~/.config/mozilla ~/snap/firefox/common/.config/mozilla "firefox (kopia XDG do snapa)"
  fi
  if [ -d ~/.mozilla/firefox ] && [ ! -d ~/snap/firefox/common/.mozilla ]; then
    mkdir -p ~/snap/firefox/common
    copy_item ~/.mozilla ~/snap/firefox/common/.mozilla "firefox (kopia legacy do snapa)"
  fi
fi

# git-credentials (opcjonalnie)
if [ -f "$RESTORE_DIR/my-git-credentials" ]; then
  cp "$RESTORE_DIR/my-git-credentials" ~/.my-git-credentials
  chmod 600 ~/.my-git-credentials
else
  echo "  -> my-git-credentials: pomijam (brak w archiwum)"
fi

# hosts / fstab / crypttab / luks-keys (opcjonalne — tylko gdy system ich używa)
if [ -f "$RESTORE_DIR/hosts" ]; then
  sudo cp "$RESTORE_DIR/hosts" /etc/hosts
fi

if [ -f "$RESTORE_DIR/crypttab" ]; then
  sudo cp "$RESTORE_DIR/crypttab" /etc/crypttab
fi

if [ -f "$RESTORE_DIR/fstab_snippet" ]; then
  sudo tee -a /etc/fstab < "$RESTORE_DIR/fstab_snippet" > /dev/null
fi

if [ -d "$RESTORE_DIR/luks-keys" ]; then
  sudo mkdir -p /etc/luks-keys
  sudo cp -r "$RESTORE_DIR/luks-keys/." /etc/luks-keys/
fi

# weryfikacja fstab (tylko gdy coś przywrócono)
if [ -f "$RESTORE_DIR/fstab_snippet" ]; then
  sudo systemctl daemon-reload
  sudo mount -a && echo "OK — montowanie działa." || echo "BŁĄD montowania — sprawdź /etc/fstab!"
fi

rm -rf "$RESTORE_DIR"
echo "Przywrócono."
