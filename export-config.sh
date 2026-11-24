#!/bin/bash
set -e

# NIE uruchamiaj przez sudo — dane są w $HOME zwykłego usera, a sudo skrypt
# wywołuje sam (tylko do odczytu /etc/*). Przy sudo HOME=/root -> puste kopie.
[ "$(id -u)" -eq 0 ] && { echo "BŁĄD: uruchom jako zwykły użytkownik, BEZ sudo (skrypt sam używa sudo do /etc/*)"; exit 1; }

if ! command -v pv &>/dev/null; then
  if command -v dnf &>/dev/null; then
    sudo dnf install -y pv gnupg2 tar
  elif command -v apt &>/dev/null; then
    sudo apt update && sudo apt install -y pv gnupg tar
  elif command -v pacman &>/dev/null; then
    sudo pacman -S --needed --noconfirm pv gnupg tar
  else
    echo "Nieznany menedżer pakietów"; exit 1
  fi
fi

BACKUP_DIR=~/backup_export
rm -rf "$BACKUP_DIR"
mkdir -p "$BACKUP_DIR"

find ~/.dotfiles -type f -name '*.tar.gpg' -delete 2>/dev/null || true

copy_item() {
  local src=$1 dst=$2 label=$3
  [ -e "$src" ] || { echo "  -> $label: pomijam (brak $src)"; return 0; }
  local size=$(du -sb "$src" 2>/dev/null | cut -f1)
  echo "  -> $label ($(du -sh "$src" | cut -f1))"
  mkdir -p "$dst"                    # <-- to naprawia błąd
  tar -C "$(dirname "$src")" -cf - "$(basename "$src")" \
    | pv -s "$size" \
    | tar -C "$dst" -xf -
}

# Kopiowanie danych — każda sekcja warunkowa: brak elementu = pomijamy (nie błąd)

if [ -f ~/.my-git-credentials ]; then
    cp ~/.my-git-credentials "$BACKUP_DIR/my-git-credentials"
else
    echo "  -> my-git-credentials: pomijam (brak pliku)"
fi

if [ -d ~/.ssh ]; then
    # ostrzeż o nieczytelnych wpisach (np. katalogi bez prawa wejścia)
    UNREADABLE=$(find ~/.ssh -mindepth 1 ! -readable 2>/dev/null || true)
    [ -n "$UNREADABLE" ] && echo "[!] ~/.ssh: pomijam nieczytelne wpisy (napraw: chmod -R u+rwX ~/.ssh): $(echo "$UNREADABLE" | tr '\n' ' ')"
    # rsync zamiast cp: nie ubija się na pojedynczych błędnych wpisach
    rsync -a ~/.ssh/ "$BACKUP_DIR/ssh/" 2>/dev/null || true
    # kopie plików w archiwum muszą być czytelne dla finalnego tara
    chmod -R u+rwX "$BACKUP_DIR/ssh" 2>/dev/null || true
else
    echo "  -> ssh: pomijam (brak ~/.ssh)"
fi

if sudo test -d /etc/openvpn; then
    sudo cp -r /etc/openvpn "$BACKUP_DIR/openvpn"
    sudo chown -R "$USER:$USER" "$BACKUP_DIR/openvpn"
else
    echo "  -> openvpn: pomijam (brak /etc/openvpn)"
fi

if sudo test -f /etc/hosts; then
    sudo cp /etc/hosts "$BACKUP_DIR/hosts"
    sudo chown "$USER:$USER" "$BACKUP_DIR/hosts"
fi

# wpis fstab dotyczący /work|/data|/backup — opcjonalny (grep kończy się błędem, gdy pusto)
if sudo grep -E '^\s*[^#].*\s(/work|/data|/backup)\s' /etc/fstab > /tmp/fstab_snippet 2>/dev/null; then
    sudo chown "$USER:$USER" /tmp/fstab_snippet
    mv /tmp/fstab_snippet "$BACKUP_DIR/fstab_snippet"
else
    echo "  -> fstab_snippet: pomijam (brak pasujących wpisów)"
    rm -f /tmp/fstab_snippet
fi

if sudo test -s /etc/crypttab; then
    sudo cp /etc/crypttab "$BACKUP_DIR/crypttab"
    sudo chown "$USER:$USER" "$BACKUP_DIR/crypttab"
else
    echo "  -> crypttab: pomijam (brak /etc/crypttab)"
fi

if sudo test -d /etc/luks-keys; then
    sudo cp -r /etc/luks-keys "$BACKUP_DIR/luks-keys"
    sudo chown -R "$USER:$USER" "$BACKUP_DIR/luks-keys"
else
    echo "  -> luks-keys: pomijam (brak /etc/luks-keys)"
fi

copy_item ~/.thunderbird "$BACKUP_DIR/thunderbird" "thunderbird"

# Firefox — profil (hasła logins.json+key4.db, zakładki, rozszerzenia).
# Firefox od 147+ trzyma profil w układzie XDG (~/.config/mozilla); NIGDY nie
# stowujemy go do repo (publiczne!) — tylko zaszyfrowany eksport.
if pgrep -x firefox >/dev/null 2>&1 || pgrep -x firefox-esr >/dev/null 2>&1; then
    echo "[!] Firefox jest uruchomiony — zamknij go przed eksportem (Ctrl+C, powtórz)"
fi
ff_any=false
if [ -d ~/.config/mozilla ]; then
    copy_item ~/.config/mozilla "$BACKUP_DIR/firefox-xdg" "firefox (~/.config/mozilla)"
    ff_any=true
fi
if [ -d ~/snap/firefox/common/.config/mozilla ]; then
    copy_item ~/snap/firefox/common/.config/mozilla "$BACKUP_DIR/firefox-snap-xdg" "firefox (snap)"
    ff_any=true
fi
$ff_any || echo "  -> firefox: pomijam (brak profilu ~/.config/mozilla)"

# Pakowanie + szyfrowanie (AES-256)
read -s -p "Podaj hasło do archiwum: " PASS; echo
read -s -p "Podaj hasło do archiwum: " PASS2; echo
if [ "$PASS" != "$PASS2" ]; then
  echo "BŁĄD: Hasła się nie zgadzają"
  rm -rf "$BACKUP_DIR"
  exit 1
fi

SIZE=$(du -sb "$BACKUP_DIR" | cut -f1)
tar -c -C "$BACKUP_DIR" . \
  | pv -s "$SIZE" \
  | gpg --batch --yes --passphrase-fd 3 \
        --cipher-algo AES256 --symmetric \
        -o backup_$(date +%Y%m%d).tar.gpg 3<<<"$PASS"
unset PASS PASS2

rm -rf "$BACKUP_DIR"
echo "Gotowe: backup_$(date +%Y%m%d).tar.gpg"
echo "Nie zapomnij system-setup.sh"
