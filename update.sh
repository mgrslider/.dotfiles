#!/bin/bash
set -e

# update.sh — stow dotfiles do $HOME z backupem kolidujących plików.
#
# Użycie: ./update.sh [arch|fedora]
#   Z argumentem czyta setup/packages-<dystrybucja>.txt (zaznaczone pakiety):
#     pakiet i3-wm (arch) / i3 (fedora) → stowuje folder 'i3', inaczej czyści linki
#     pakiet onedrive lub borg         → stowuje 'backup' + timer onedrive, inaczej czyści
#   Bez argumentu stowuje wszystkie pakiety.

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DOTFILES_DIR"

BACKUP_DIR="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

PKG_FILE=""
if [ -n "${1:-}" ]; then
    PKG_FILE="setup/packages-$1.txt"
    [ -f "$PKG_FILE" ] || { echo "[!] Brak pliku pakietów: $PKG_FILE"; exit 1; }
    echo "Pakiety z $PKG_FILE:"
fi

# czy pakiet jest zaznaczony na liście (brak listy = zawsze tak → stowuj wszystko)
want()      { [ -z "$PKG_FILE" ] && return 0; grep -vE '^[[:space:]]*(#|$)' "$PKG_FILE" | grep -qx "$1"; }
want_i3()   { [ -z "$PKG_FILE" ] && return 0; grep -vE '^[[:space:]]*(#|$)' "$PKG_FILE" | grep -qxE 'i3(-wm)?'; }

STOW_FOLDERS="$(find . -maxdepth 1 -mindepth 1 -type d \
    -not -path './.*' \
    -not -name 'scripts' \
    -not -name 'setup' \
    -printf '%f\n')"

for folder in $STOW_FOLDERS; do
    # pakiet nieobecny na liście = wyczyść stare linki i pomiń (inaczej zostają
    # resztki poprzedniego środowiska)
    case "$folder" in
        i3)     want_i3                      || { stow -D -t "$HOME" "$folder" 2>/dev/null || true; echo "Pomijam + czyszczę linki: $folder (brak i3 na liście)"; continue; } ;;
        backup) want onedrive || want borg   || { stow -D -t "$HOME" "$folder" 2>/dev/null || true; systemctl --user disable --now onedrive.timer 2>/dev/null || true; echo "Pomijam + czyszczę linki i timer: backup (brak onedrive/borg na liście)"; continue; } ;;
    esac

    # znajdź kolidujące pliki (symulacja) — cel jawny: $HOME (skrypt może być
    # odpalany też z udostępnienia 9p, wtedy katalog nadrzędny to /mnt)
    conflicts="$(stow --simulate -t "$HOME" "$folder" 2>&1 \
        | grep 'existing target' \
        | sed 's/.*existing target //' | sed 's/ since.*//')"

    while IFS= read -r target; do
        [ -z "$target" ] && continue                 # guard: nie ruszaj pustych
        src="$HOME/$target"
        [ -e "$src" ] || continue
        [ -L "$src" ] && continue                    # symlink = już stowowane, pomiń

        # backup z zachowaniem struktury katalogów
        mkdir -p "$BACKUP_DIR/$(dirname "$target")"
        echo "Backup: $src -> $BACKUP_DIR/$target"
        mv "$src" "$BACKUP_DIR/$target"
    done <<< "$conflicts"

    stow -D -t "$HOME" "$folder" 2>/dev/null || true    # reset istniejących linków
    stow -t "$HOME" "$folder"
    echo "Stowed: $folder"

    # komponent backup: po stow włącz timer OneDrive
    if [ "$folder" = "backup" ]; then
        systemctl --user daemon-reload 2>/dev/null || true
        systemctl --user enable --now onedrive.timer 2>/dev/null \
            && echo "Włączono: onedrive.timer (co godzinę)" \
            || echo "[!] Nie udało się włączyć onedrive.timer — włącz ręcznie po zalogowaniu"
    fi
done

echo ""
echo "Backup oryginałów w: $BACKUP_DIR"

# restart i3 tylko, gdy faktycznie działamy w sesji i3 (np. nie na GNOME)
if [ "${XDG_CURRENT_DESKTOP:-}" = "i3" ] || pgrep -x i3 >/dev/null 2>&1; then
    i3-msg restart || true
fi

echo "==> gotowe!"
