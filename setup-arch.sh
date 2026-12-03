#!/bin/bash
set -euo pipefail

# setup-arch.sh — instalator dotfiles dla Arch Linux. ZERO detekcji systemu.
# Pakiety czyta z setup/packages-arch.txt (edytor: pkg-picker arch).
#
# Użycie:
#   ./setup-arch.sh packages   # [1/3] instalacja zaznaczonych pakietów (pacman)
#   ./setup-arch.sh stow       # [2/3] linkowanie dotfiles (update.sh arch)
#   ./setup-arch.sh tweaks     # [3/3] lista tweaków systemowych do wyboru
#   ./setup-arch.sh all        # packages → stow → tweaks (domyślnie)
#   [--dry-run]                # pokaż plan, nic nie wykonuj

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_FILE="$DOTFILES_DIR/setup/packages-arch.txt"
log()  { echo "==> $*"; }
warn() { echo "[!] $*" >&2; }
die()  { warn "$*"; exit 1; }

STEP=all
DRY=false
usage() { sed -n '3,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

while [ $# -gt 0 ]; do
    case "$1" in
        packages|stow|tweaks|all) STEP="$1"; shift ;;
        --dry-run) DRY=true; shift ;;
        -h|--help) usage ;;
        *) die "Nieznany argument: $1 (użyj --help)" ;;
    esac
done

step_packages() {
    [ -s "$PKG_FILE" ] || die "Brak $PKG_FILE — uruchom: pkg-picker arch"
    if $DRY; then
        sudo() { echo "[dry-run] sudo $*"; }
        log "DRY-RUN — nic nie jest wykonywane"
    fi
    log "[1/3] Instalacja pakietów (arch)"
    sudo pacman -Sy --noconfirm
    local p failed=()
    while read -r p; do
        # zależność już spełniona (zainstalowana albo przez Provides, np.
        # ttf-jetbrains-mono-nerd = spełnione przez omarchy'owy -basic) → pomiń
        if pacman -T "$p" &>/dev/null; then
            log "pomijam '$p' — już zainstalowane (lub spełnione przez Provides)"
            continue
        fi
        # pakiety ORAZ grupy (base-devel jest grupą — pacman -Si na niej zawodzi)
        if ! pacman -Si "$p" &>/dev/null && ! pacman -Sg "$p" &>/dev/null; then
            warn "pomijam '$p' — brak w repozytoriach"
            continue
        fi
        # błąd pojedynczego pakietu (np. konflikt z pakietem systemowym na
        # Omarchy) nie zabija skryptu — raportujemy na końcu i idziemy dalej
        if ! sudo pacman -S --needed --noconfirm "$p"; then
            warn "nie udało się zainstalować '$p' — doinstaluj ręcznie po rozwiązaniu konfliktu (pacman -S '$p')"
            failed+=("$p")
        fi
    done < <(grep -vE '^[[:space:]]*(#|$)' "$PKG_FILE")
    if [ ${#failed[@]} -gt 0 ]; then
        warn "Nie zainstalowano (${#failed[@]}): ${failed[*]}"
        warn "Reszta poszła — stow i tweaki idą dalej."
    fi
    log "Gotowe: pakiety"
}

step_stow() {
    if $DRY; then
        log "[dry-run] pominąłbym: ./update.sh arch"
        return 0
    fi
    log "[2/3] Linkowanie dotfiles (stow)"
    "$DOTFILES_DIR/update.sh" arch
}

# opis tweaku = linie '#' w nagłówku (po shebang)
tweak_desc() {
    awk '!/^#/ && NF {exit} /^#/ && !/^#!/ {sub(/^# ?/, ""); print}' "$1"
}

step_tweaks() {
    local tweaks=() t i=1 ans n
    for t in "$DOTFILES_DIR"/setup/tweaks/*.sh; do
        case "$(basename "$t")" in *-fedora.sh) continue ;; esac   # nie-archowe
        tweaks+=("$t")
    done
    [ ${#tweaks[@]} -gt 0 ] || { log "Brak tweaków"; return 0; }

    log "[3/3] Tweaki systemowe (każdy można uruchomić też ręcznie: bash <plik>)"
    echo
    for t in "${tweaks[@]}"; do
        printf "  %2d) %-22s %s\n" "$i" "$(basename "$t" .sh)" \
            "$(tweak_desc "$t" | head -1)"
        i=$((i + 1))
    done
    echo
    if $DRY; then
        log "[dry-run] uruchomiłby wybrane tweaki"
        return 0
    fi
    read -rp "Numery do uruchomienia TERAZ (Enter = pomiń): " ans
    for n in $ans; do
        t="${tweaks[$((n - 1))]:-}"
        [ -n "$t" ] || die "Brak tweaku o numerze: $n"
        echo
        log "Tweak: $(basename "$t") — $(tweak_desc "$t" | head -1)"
        bash "$t"
    done
}

case "$STEP" in
    packages) step_packages ;;
    stow)     step_stow ;;
    tweaks)   step_tweaks ;;
    all)      step_packages; step_stow; step_tweaks ;;
esac
