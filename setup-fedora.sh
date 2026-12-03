#!/bin/bash
set -euo pipefail

# setup-fedora.sh — instalator dotfiles dla Fedory. ZERO detekcji systemu.
# Pakiety czyta z setup/packages-fedora.txt (edytor: pkg-picker fedora).
#
# Użycie:
#   ./setup-fedora.sh packages   # [1/3] instalacja zaznaczonych pakietów (dnf)
#   ./setup-fedora.sh stow       # [2/3] linkowanie dotfiles (update.sh fedora)
#   ./setup-fedora.sh tweaks     # [3/3] lista tweaków systemowych do wyboru
#   ./setup-fedora.sh all        # packages → stow → tweaks (domyślnie)
#   [--dry-run]                  # pokaż plan, nic nie wykonuj

DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKG_FILE="$DOTFILES_DIR/setup/packages-fedora.txt"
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
    [ -s "$PKG_FILE" ] || die "Brak $PKG_FILE — uruchom: pkg-picker fedora"
    if $DRY; then
        sudo() { echo "[dry-run] sudo $*"; }
        log "DRY-RUN — nic nie jest wykonywane"
    fi
    log "[1/3] Instalacja pakietów (fedora)"
    sudo dnf makecache -q || true
    local p failed=()
    while read -r p; do
        # grupy dnf (zaczynają się od '@', np. @development-tools)
        if [[ "$p" == @* ]]; then
            # błąd pojedynczej pozycji nie zabija skryptu — raport na końcu
            if ! sudo dnf group install -y "${p#@}"; then
                warn "nie udało się zainstalować '$p'"
                failed+=("$p")
            fi
            continue
        fi
        if ! dnf -q list available "$p" &>/dev/null; then
            warn "pomijam '$p' — brak w repozytoriach"
            continue
        fi
        if ! sudo dnf install -y "$p"; then
            warn "nie udało się zainstalować '$p' — doinstaluj ręcznie po rozwiązaniu konfliktu (dnf install '$p')"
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
        log "[dry-run] pominąłbym: ./update.sh fedora"
        return 0
    fi
    log "[2/3] Linkowanie dotfiles (stow)"
    "$DOTFILES_DIR/update.sh" fedora
}

# opis tweaku = linie '#' w nagłówku (po shebang)
tweak_desc() {
    awk '!/^#/ && NF {exit} /^#/ && !/^#!/ {sub(/^# ?/, ""); print}' "$1"
}

step_tweaks() {
    local tweaks=() t i=1 ans n
    for t in "$DOTFILES_DIR"/setup/tweaks/*.sh; do
        case "$(basename "$t")" in *-arch.sh) continue ;; esac   # nie-fedoraowe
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
