#!/bin/bash
set -e

# Eksport danych wrażliwych do zaszyfrowanego archiwum (gpg, AES-256).
# Każda sekcja jest opcjonalna — o wyborze decydują pytania na starcie
# (thunderbird domyślnie NIE). Brakujące elementy są pomijane, nie kończą błędem.
#
# Użycie: ./export-config.sh [--yes]     (--yes = wszystkie domyślne, bez pytań)
#
# NIE uruchamiaj przez sudo — dane są w $HOME zwykłego usera, a sudo skrypt
# wywołuje sam (tylko do odczytu /etc/*). Przy sudo HOME=/root -> puste kopie.
[ "$(id -u)" -eq 0 ] && { echo "BŁĄD: uruchom jako zwykły użytkownik, BEZ sudo"; exit 1; }

YES_ALL=false
[ "${1:-}" = "--yes" ] && YES_ALL=true

# --- zależności (arch/fedora) ----------------------------------------------------
if ! command -v pv >/dev/null || ! command -v gpg >/dev/null || ! command -v tar >/dev/null; then
    if command -v pacman >/dev/null; then
        sudo pacman -S --needed --noconfirm pv gnupg tar
    elif command -v dnf >/dev/null; then
        sudo dnf install -y pv gnupg2 tar
    else
        echo "Zainstaluj ręcznie: pv, gnupg, tar"; exit 1
    fi
fi

copy_contents() {
    # kopiuje ZAWARTOŚĆ katalogu src do dst — tak czyta import (stary copy_item
    # zachowywał nazwę katalogu i robił podwójne zagnieżdżenie, np.
    # ~/.config/mozilla/mozilla/firefox)
    local src=$1 dst=$2 label=$3
    [ -d "$src" ] || { echo "  -> $label: pomijam (brak $src)"; return 0; }
    local size=$(du -sb "$src" 2>/dev/null | cut -f1)
    echo "  -> $label ($(du -sh "$src" | cut -f1))"
    mkdir -p "$dst"
    tar -C "$src" -cf - . \
        | pv -s "$size" \
        | tar -C "$dst" -xf -
}

BACKUP_DIR=~/backup_export
rm -rf "$BACKUP_DIR"
mkdir -p "$BACKUP_DIR"
find ~/.dotfiles -type f -name '*.tar.gpg' -delete 2>/dev/null || true

# --- sekcje -----------------------------------------------------------------------
sec_git_credentials() {
    if [ -f ~/.my-git-credentials ]; then
        cp ~/.my-git-credentials "$BACKUP_DIR/my-git-credentials"
    else
        echo "  -> my-git-credentials: pomijam (brak pliku)"
    fi
}

sec_ssh() {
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
}

sec_openvpn() {
    if sudo test -d /etc/openvpn; then
        sudo cp -r /etc/openvpn "$BACKUP_DIR/openvpn"
        sudo chown -R "$USER:$USER" "$BACKUP_DIR/openvpn"
    else
        echo "  -> openvpn: pomijam (brak /etc/openvpn)"
    fi
}

sec_hosts() {
    if sudo test -f /etc/hosts; then
        sudo cp /etc/hosts "$BACKUP_DIR/hosts"
        sudo chown "$USER:$USER" "$BACKUP_DIR/hosts"
    fi
}

# wpis fstab dotyczący /work|/data|/backup — opcjonalny (grep kończy się błędem, gdy pusto)
sec_fstab() {
    if sudo grep -E '^\s*[^#].*\s(/work|/data|/backup)\s' /etc/fstab > /tmp/fstab_snippet 2>/dev/null; then
        sudo chown "$USER:$USER" /tmp/fstab_snippet
        mv /tmp/fstab_snippet "$BACKUP_DIR/fstab_snippet"
    else
        echo "  -> fstab_snippet: pomijam (brak pasujących wpisów)"
        rm -f /tmp/fstab_snippet
    fi
}

sec_crypttab() {
    if sudo test -s /etc/crypttab; then
        sudo cp /etc/crypttab "$BACKUP_DIR/crypttab"
        sudo chown "$USER:$USER" "$BACKUP_DIR/crypttab"
    else
        echo "  -> crypttab: pomijam (brak /etc/crypttab)"
    fi
}

sec_luks_keys() {
    if sudo test -d /etc/luks-keys; then
        sudo cp -r /etc/luks-keys "$BACKUP_DIR/luks-keys"
        sudo chown -R "$USER:$USER" "$BACKUP_DIR/luks-keys"
    else
        echo "  -> luks-keys: pomijam (brak /etc/luks-keys)"
    fi
}

sec_thunderbird() {
    copy_contents ~/.thunderbird "$BACKUP_DIR/thunderbird" "thunderbird"
}

# Firefox — CAŁY profil, przenośny 1:1 na inną maszynę: logowania
# (logins.json+key4.db), zakładki, rozszerzenia i otwarte karty
# (sessionstore-backups). Firefox 147+ trzyma profil w układzie XDG
# (~/.config/mozilla), starsze wersje w ~/.mozilla — kopiujemy oba, jeśli są.
# NIGDY nie stowujemy ich do repo (publiczne!) — tylko zaszyfrowany eksport.
sec_firefox() {
    if pgrep -x firefox >/dev/null 2>&1 || pgrep -x firefox-esr >/dev/null 2>&1; then
        echo "[!] Firefox jest uruchomiony — eksport z działającego Firefoksa może mieć niespójne dane (hasła/karty)"
        if $YES_ALL; then
            echo "    tryb --yes: przerywam. Zamknij Firefoksa i uruchom ponownie."
            exit 1
        fi
        read -rp "    Kontynuować mimo to? [t/N]: " a; a="${a:-n}"
        [[ "$a" == [Tt]* ]] || { echo "Przerwano. Zamknij Firefoksa i uruchom eksport ponownie."; exit 1; }
    fi
    ff_any=false
    if [ -d ~/.config/mozilla ]; then
        copy_contents ~/.config/mozilla "$BACKUP_DIR/firefox-xdg" "firefox (~/.config/mozilla)"
        rm -f "$BACKUP_DIR"/firefox-xdg/firefox/*/lock \
              "$BACKUP_DIR"/firefox-xdg/firefox/*/.parentlock 2>/dev/null
        ff_any=true
    fi
    if [ -d ~/.mozilla ]; then
        copy_contents ~/.mozilla "$BACKUP_DIR/firefox-legacy" "firefox (~/.mozilla)"
        rm -f "$BACKUP_DIR"/firefox-legacy/firefox/*/lock \
              "$BACKUP_DIR"/firefox-legacy/firefox/*/.parentlock 2>/dev/null
        ff_any=true
    fi
    $ff_any || echo "  -> firefox: pomijam (brak profilu ~/.config/mozilla ani ~/.mozilla)"
}

# --- wybór sekcji -------------------------------------------------------------------
SECTIONS=(git-credentials ssh openvpn hosts fstab crypttab luks-keys thunderbird firefox)

echo "Sekcje do eksportu:"
declare -A DO=()
for s in "${SECTIONS[@]}"; do
    if $YES_ALL; then
        DO[$s]=1
        [ "$s" = "thunderbird" ] && DO[$s]=0      # domyślnie NIE
        continue
    fi
    if [ "$s" = "thunderbird" ]; then
        read -rp "  $s [t/N]: " a; a="${a:-n}"
    else
        read -rp "  $s [T/n]: " a; a="${a:-t}"
    fi
    [[ "$a" == [Tt]* ]] && DO[$s]=1 || DO[$s]=0
done

for s in "${SECTIONS[@]}"; do
    if [ "${DO[$s]}" = 1 ]; then
        "sec_${s//-/_}"
    else
        echo "  -> $s: pomijam (nie wybrano)"
    fi
done

# --- pakowanie + szyfrowanie (AES-256) ----------------------------------------------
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
echo "Na nowej maszynie: import-config.sh, potem setup-<dystrybucja>.sh all"
