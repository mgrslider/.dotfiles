#!/bin/bash
set -euo pipefail

# Instalator dotfiles — niezależny od środowiska.
# Obsługuje: arch, fedora, debian, ubuntu (i pochodne przez ID_LIKE).
#
# Użycie:
#   ./system-setup.sh                          # menu interaktywne
#   ./system-setup.sh --profile i3|gnome|minimal
#   ./system-setup.sh --profile i3 --with docker,backup --without audio
#   ./system-setup.sh --list                   # pokaż komponenty
#   ./system-setup.sh --dry-run                # pokaż plan, nic nie wykonuj
#   ./system-setup.sh [1|2] [opcje]            # pojedynczy krok
#
# Kroki: 1=pakiety 2=dotfiles, all=wszystko

MARKER="$HOME/.system_setup"
SETUP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck disable=SC1091
source "$SETUP_DIR/setup/lib/common.sh"
# shellcheck disable=SC1091
source "$SETUP_DIR/setup/groups.sh"

PROFILE=""
SELECTED=""
WITH_LIST=""
WITHOUT_LIST=""
STEP="all"
LIST_ONLY=false
DRY_RUN=false

usage() {
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
}

# --- Parsowanie argumentów ---------------------------------------------------

parse_args() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --profile)  PROFILE="${2:-}"; shift 2 ;;
            --with)     WITH_LIST="${2:-}"; shift 2 ;;
            --without)  WITHOUT_LIST="${2:-}"; shift 2 ;;
            --list)     LIST_ONLY=true; shift ;;
            --dry-run)  DRY_RUN=true; shift ;;
            -h|--help)  usage ;;
            1|2|all) STEP="$1"; shift ;;
            *) die "Nieznany argument: $1 (użyj --help)" ;;
        esac
    done
}

resolve_profile() {
    [ -n "$PROFILE" ] || die "Brak profilu (--profile i3|gnome|minimal)"
    profile_default_groups "$PROFILE" >/dev/null || die "Nieznany profil: $PROFILE"
    SELECTED=""
    add_components "$(profile_default_groups "$PROFILE")"
    [ -n "$WITH_LIST" ]    && add_components "$(echo "$WITH_LIST" | tr ',' ' ')"
    [ -n "$WITHOUT_LIST" ] && remove_components "$(echo "$WITHOUT_LIST" | tr ',' ' ')"
    validate_selection
}

menu_select() {
    local choice toggles g num
    echo "Wykryta dystrybucja: $DISTRO"
    echo
    echo "Wybierz środowisko:"
    echo "  1) i3       (tiling WM + Xorg)"
    echo "  2) GNOME    (pełne środowisko)"
    echo "  3) minimal  (tylko core — serwer/od zera)"
    read -rp "Wybór [1-3]: " choice
    case "$choice" in
        1) PROFILE=i3 ;;
        2) PROFILE=gnome ;;
        3) PROFILE=minimal ;;
        *) die "Nieprawidłowy wybór: $choice" ;;
    esac
    SELECTED=""
    add_components "$(profile_default_groups "$PROFILE")"

    # komponenty opcjonalne do zaznaczenia
    local optional=() names=()
    for g in "${COMPONENTS[@]}"; do
        case "$g" in
            core|wm-i3|de-gnome) continue ;;
            *) [ "$(profile_default_groups "$PROFILE" | grep -c "$g")" -eq 0 ] && optional+=("$g") ;;
        esac
    done
    if [ "${#optional[@]}" -gt 0 ]; then
        echo
        echo "Opcjonalne komponenty:"
        num=1
        for g in "${optional[@]}"; do
            local mark=" "
            echo " $SELECTED " | grep -q " $g " && mark="x"
            printf "  [%s] %2d) %-8s %s\n" "$mark" "$num" "$g" "$(group_packages "$g" | tr '\n' ' ' | head -c 70)"
            num=$((num + 1))
        done
        read -rp "Numery do PRZEŁĄCZENIA (np. 1 3), Enter = zostaw domyślne: " toggles
        for num in $toggles; do
            g="${optional[$((num - 1))]:-}"
            [ -z "$g" ] && die "Brak komponentu o numerze: $num"
            if echo " $SELECTED " | grep -q " $g "; then
                remove_components "$g"
            else
                add_components "$g"
            fi
        done
    fi
    validate_selection
    echo
    log "Wybrano profil: $PROFILE — komponenty:$SELECTED"
}

list_components() {
    local g
    echo "Dostępne komponenty:"
    for g in "${COMPONENTS[@]}"; do
        printf "  %-9s %s\n" "$g" "$(group_packages "$g" | tr '\n' ' ')"
    done
}

# --- Instalacja pakietów -----------------------------------------------------

step1_packages() {
    if $DRY_RUN; then
        log "[1/2] Instalacja pakietów ($DISTRO, profil: $PROFILE) — DRY-RUN"
    else
        log "[1/2] Instalacja pakietów ($DISTRO, profil: $PROFILE)"
    fi
    local g p
    for g in $SELECTED; do
        log "  komponent: $g"
        # shellcheck disable=SC2086
        pkg_install $(group_packages "$g")
    done
    env_setup
    post_install
    log "Zainstalowane komponenty:$_INSTALLED_PKGS"
}


step2_install_dotfiles() {
    if $DRY_RUN; then
        log "[dry-run] uruchomiłby: ./update.sh (stow + usługi)"
        return 0
    fi
    log "==> [2/2] Instalacja dotfiles (stow)"
    (cd "$HOME/.dotfiles" && ./update.sh)
}

# --- Uruchamianie -------------------------------------------------------------

run_all() {
    local selection="profil=$PROFILE komponenty=$SELECTED"
    if ! $DRY_RUN && [ -f "$MARKER" ] && grep -qF "$selection" "$MARKER"; then
        echo "Skrypt już wykonany dla tego wyboru ($selection)."
        echo "Usuń $MARKER aby powtórzyć, lub uruchom pojedynczy krok: $0 <1|2>"
        exit 0
    fi
    step1_packages
    step2_install_dotfiles
    if $DRY_RUN; then
        log "[dry-run] pomijam zapis markera $MARKER"
    else
        echo "$selection" > "$MARKER"
    fi
    log "Gotowe. Zalecany reboot."
}

main() {
    detect_distro
    load_distro_lib
    parse_args "$@"

    if $LIST_ONLY; then
        list_components
        exit 0
    fi

    if [ -n "$PROFILE" ]; then
        resolve_profile
    elif load_profile && [ -n "$PROFILE" ]; then
        # brak --profile, ale jest zapisany profil (np. kroki 1-2 po instalacji) — użyj go
        SELECTED=""
        add_components "$(echo "$COMPONENTS" | tr ',' ' ')"
        log "Używam zapisanego profilu: $PROFILE (komponenty:$SELECTED)"
    elif [ -t 0 ]; then
        menu_select
    else
        usage
    fi

    if $DRY_RUN; then
        dry_run_init
        log "[dry-run] zapisalby profil: profile=$PROFILE; komponenty:$SELECTED"
    else
        save_profile
    fi

    case "$STEP" in
        1)    step1_packages ;;
        2)    step2_install_dotfiles ;;
        all)  run_all ;;
    esac
}

# main tylko przy bezpośrednim uruchomieniu (source = tylko definicje, do testów)
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
