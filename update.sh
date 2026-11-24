#!/bin/bash
set -e

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DOTFILES_DIR"

BACKUP_DIR="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

# Profil zapisany przez system-setup.sh (opcjonalny)
PROFILE=""
COMPONENTS=""
if [ -f "$HOME/.config/dotfiles/profile" ]; then
    while IFS='=' read -r k v; do
        case "$k" in
            profile)    PROFILE="$v" ;;
            components) COMPONENTS="$v" ;;
        esac
    done < "$HOME/.config/dotfiles/profile"
fi

# komponent stowowany tylko, gdy wybrany w profilu (np. backup)
component_selected() {
    echo ",$COMPONENTS," | grep -q ",$1,"
}

# foldery stow: wszystkie katalogi poza ukrytymi, skryptami i setupem.
# 'scripts' to wewnętrzny symlink do bin/.local/bin — NIE jest pakietem stow.
STOW_FOLDERS="$(find . -maxdepth 1 -mindepth 1 -type d \
    -not -path './.*' \
    -not -name 'scripts' \
    -not -name 'setup' \
    -printf '%f\n')"

for folder in $STOW_FOLDERS; do
    # profile-aware: pomijaj pakiety niezgodne z wybranym środowiskiem.
    # Przy pomijaniu ODINSTALUJ stare linki (stow -D) — inaczej po zmianie
    # profilu (np. i3 -> gnome) zostają resztki poprzedniego środowiska.
    if [ -n "$PROFILE" ]; then
        case "$folder" in
            i3)       [ "$PROFILE" = "i3" ]      || { stow -D -t "$HOME" "$folder" 2>/dev/null || true; echo "Pomijam + czyszczę linki: $folder (profil=$PROFILE)"; continue; } ;;
            de-gnome) [ "$PROFILE" = "gnome" ]   || { stow -D -t "$HOME" "$folder" 2>/dev/null || true; echo "Pomijam + czyszczę linki: $folder (profil=$PROFILE)"; continue; } ;;
            backup)   component_selected backup || { stow -D "$folder" 2>/dev/null || true; systemctl --user disable --now onedrive.timer 2>/dev/null || true; echo "Pomijam + czyszczę linki i timer: backup (nie wybrany)"; continue; } ;;
        esac
    fi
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
