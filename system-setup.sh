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
#   ./system-setup.sh [1|2|3|4] [opcje]        # pojedynczy krok
#
# Kroki: 1=pakiety 2=dotfiles 3=stow 4=logowanie, all=wszystko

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
            1|2|3|4|all) STEP="$1"; shift ;;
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
        log "[1/4] Instalacja pakietów ($DISTRO, profil: $PROFILE) — DRY-RUN"
    else
        log "[1/4] Instalacja pakietów ($DISTRO, profil: $PROFILE)"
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

step2_fetch_dotfiles() {
    if $DRY_RUN; then
        log "[dry-run] pomijam: git clone/pull dotfiles"
        return 0
    fi
    log "==> [2/4] Pobieranie dotfiles"
    if [ -d "$HOME/.dotfiles" ]; then
        git -C "$HOME/.dotfiles" pull --ff-only
    else
        git clone https://github.com/mgrslider/.dotfiles.git "$HOME/.dotfiles"
    fi
}

step3_install_dotfiles() {
    if $DRY_RUN; then
        log "[dry-run] uruchomiłby: ./update.sh (stow + usługi)"
        return 0
    fi
    log "==> [3/4] Instalacja dotfiles (stow)"
    (cd "$HOME/.dotfiles" && ./update.sh)
}

# --- Logowanie (krok 4) ------------------------------------------------------

setup_autologin_gdm() {
    local user conf
    user="$(id -un)"
    conf=/etc/gdm/custom.conf
    [ "$(detect_dm)" = "gdm3" ] && conf=/etc/gdm3/custom.conf
    log "Włączam autologin GDM dla '$user' w $conf (LUKS wykryty — hasło podawane przy odszyfrowaniu dysku)"
    sudo mkdir -p "$(dirname "$conf")"
    sudo touch "$conf"
    # idempotentnie: usuń stare wpisy i dopisz nowe
    sudo sed -i '/^AutomaticLoginEnable/d; /^AutomaticLogin=/d' "$conf"
    printf '[daemon]\nAutomaticLoginEnable=True\nAutomaticLogin=%s\n' "$user" | sudo tee -a "$conf" >/dev/null
}

step4_login_fixes() {
    log "[4/4] Poprawki do logowania (profil: $PROFILE)"
    local dm
    dm="$(detect_dm)"
    if [ "$PROFILE" = "i3" ]; then
        # i3: konsolowe logowanie + startx (bez DM)
        if [ -n "$dm" ]; then
            log "Wyłączam DM: $dm"
            sudo systemctl disable "$dm" || true
        fi
        sudo systemctl set-default multi-user.target
        if $DRY_RUN; then
            log "[dry-run] utworzyłby ~/.xinitrc z 'exec i3'"
        else
            echo "exec i3" > "$HOME/.xinitrc"
        fi
    elif [ -n "$dm" ]; then
        # DE (GNOME itp.): zostaw DM + graficzny boot, autologin tylko przy szyfrowaniu dysku.
        # Reguła: LUKS obecny -> autologin OK (hasło podajemy wcześniej przy
        # odszyfrowaniu dysku); bez szyfrowania hasło logowania jest jedyną
        # bramą -> zostawiamy standardowe logowanie.
        sudo systemctl set-default graphical.target
        log "Boot graficzny (graphical.target), DM: $dm"
        if has_luks; then
            setup_autologin_gdm
        else
            log "Brak szyfrowania dysku (LUKS) — nie włączam autologinu, zostawiam logowanie hasłem"
        fi
    else
        # minimal/serwer: bez graficznego logowania
        log "Brak DM — ustawiam multi-user.target"
        sudo systemctl set-default multi-user.target
    fi
}

# --- Uruchamianie -------------------------------------------------------------

run_all() {
    local selection="profil=$PROFILE komponenty=$SELECTED"
    if ! $DRY_RUN && [ -f "$MARKER" ] && grep -qF "$selection" "$MARKER"; then
        echo "Skrypt już wykonany dla tego wyboru ($selection)."
        echo "Usuń $MARKER aby powtórzyć, lub uruchom pojedynczy krok: $0 <1|2|3|4>"
        exit 0
    fi
    step1_packages
    step2_fetch_dotfiles
    step3_install_dotfiles
    step4_login_fixes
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
        # brak --profile, ale jest zapisany profil (np. kroki 1-4 po instalacji) — użyj go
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
        2)    step2_fetch_dotfiles ;;
        3)    step3_install_dotfiles ;;
        4)    step4_login_fixes ;;
        all)  run_all ;;
    esac
}

# main tylko przy bezpośrednim uruchomieniu (source = tylko definicje, do testów)
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
