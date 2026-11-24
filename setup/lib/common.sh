#!/bin/bash
# Wspólne funkcje pomocnicze instalatora dotfiles.
# Detekcja dystrybucji, menedżera pakietów, LUKS i menedżera wyświetlania.

DRY_RUN="${DRY_RUN:-false}"

log()  { echo "==> $*"; }
warn() { echo "[!] $*" >&2; }
die()  { warn "$*"; exit 1; }

# Tryb dry-run: nadpisuje sudo tak, by zamiast wykonywać — wypisywać komendy.
# (funkcja musi być zdefiniowana w tym samym procesie co wywołujące skrypty)
dry_run_init() {
    sudo() { echo "[dry-run] sudo $*"; }
    log "TRYB DRY-RUN — nic nie jest wykonywane na pewno"
}

# --- Detekcja dystrybucji ---------------------------------------------------

detect_distro() {
    [ -f /etc/os-release ] || die "Nie można wykryć dystrybucji (brak /etc/os-release)"
    . /etc/os-release
    case "${ID:-}" in
        arch)   DISTRO=arch ;;
        fedora) DISTRO=fedora ;;
        debian) DISTRO=debian ;;
        ubuntu) DISTRO=ubuntu ;;
        *)
            # Dystrybucje pochodne: manjaro/arch->arch, mint/pop!_os/kubuntu->ubuntu itd.
            case "${ID_LIKE:-}" in
                *arch*)   DISTRO=arch ;;
                *fedora*|*suse*) DISTRO=fedora ;;
                *debian*) DISTRO=ubuntu ;;
                *) die "Nieobsługiwana dystrybucja: ${ID:-nieznana} (ID_LIKE: ${ID_LIKE:-brak})" ;;
            esac
            ;;
    esac
}

# --- Ładowanie bibliotek dystrybucji ----------------------------------------

load_distro_lib() {
    local lib="$(dirname "${BASH_SOURCE[0]}")/pkg/${DISTRO}.sh"
    [ -f "$lib" ] || die "Brak biblioteki dla dystrybucji: $DISTRO"
    # shellcheck disable=SC1090
    source "$lib"
}

# --- Wykrywanie stanu systemu ------------------------------------------------

# Czy system używa szyfrowania dysku (LUKS/dm-crypt)?
# Reguła: LUKS obecny -> autologin OK (hasło podajemy wcześniej do odszyfrowania).
has_luks() {
    # 1) niepusty /etc/crypttab (poza komentarzami)
    if [ -s /etc/crypttab ] && grep -Eqv '^\s*(#|$)' /etc/crypttab 2>/dev/null; then
        return 0
    fi
    # 2) aktywny wolumen dm-crypt
    if command -v dmsetup >/dev/null 2>&1 && dmsetup status 2>/dev/null | grep -q 'crypt'; then
        return 0
    fi
    # 3) urządzenie typu crypt w drzewie blokowym
    if command -v lsblk >/dev/null 2>&1 && lsblk -rno TYPE 2>/dev/null | grep -qx 'crypt'; then
        return 0
    fi
    return 1
}

# Nazwa aktywnego menedżera wyświetlania (gdm/gdm3/sddm/lightdm) lub pusta.
detect_dm() {
    if [ -L /etc/systemd/system/display-manager.service ]; then
        basename "$(readlink -f /etc/systemd/system/display-manager.service)" .service 2>/dev/null
    fi
}

# --- Profil (zapis wyboru, używa też update.sh) ------------------------------

PROFILE_FILE="$HOME/.config/dotfiles/profile"

save_profile() {
    mkdir -p "$(dirname "$PROFILE_FILE")"
    {
        echo "profile=$PROFILE"
        echo "components=$(echo "$SELECTED" | tr ' ' ',')"
    } > "$PROFILE_FILE"
    log "Zapisano profil: $PROFILE_FILE (profile=$PROFILE; komponenty: $SELECTED)"
}

load_profile() {
    [ -f "$PROFILE_FILE" ] || return 1
    PROFILE=""
    COMPONENTS=""
    while IFS='=' read -r k v; do
        case "$k" in
            profile)    PROFILE="$v" ;;
            components) COMPONENTS="$v" ;;
        esac
    done < "$PROFILE_FILE"
    return 0
}

# Czy komponent jest w wybranym zestawie (do post-install)?
group_selected() {
    echo " $SELECTED " | grep -q " $1 "
}

# --- Usługi systemowe po instalacji (wspólne) --------------------------------

post_install_services() {
    # NetworkManager
    if pkg_installed network-manager; then
        sudo systemctl enable --now NetworkManager 2>/dev/null || true
    fi
    # Docker
    if group_selected extra; then
        sudo systemctl enable --now docker.service 2>/dev/null || true
        sudo usermod -aG docker "$(whoami)" 2>/dev/null || true
    fi
    # Polski układ klawiatury (konsola)
    if command -v localectl >/dev/null 2>&1; then
        sudo localectl set-keymap pl 2>/dev/null || true
    fi
}

# Czy kanoniczny pakiet został wybrany (po zmapowaniu jest w zainstalowanych)?
pkg_installed() {
    echo " $_INSTALLED_PKGS " | grep -q " $1 "
}

# --- Wybór komponentów -------------------------------------------------------

add_components() {  # add_components "a b c"
    local g
    for g in $1; do
        group_packages "$g" >/dev/null || die "Nieznany komponent: $g"
        echo " $SELECTED " | grep -q " $g " || SELECTED="$SELECTED $g"
    done
}

remove_components() {
    local g out=""
    for g in $SELECTED; do
        echo " $1 " | grep -q " $g " || out="$out $g"
    done
    SELECTED="${out# }"
}

# twarda reguła: środowisko musi być jedno (albo i3, albo GNOME)
validate_selection() {
    if echo " $SELECTED " | grep -q ' wm-i3 ' && echo " $SELECTED " | grep -q ' de-gnome '; then
        die "Wybrano wm-i3 i de-gnome naraz — środowisko musi być jedno"
    fi
}

# --- Instalacja pakietów -----------------------------------------------------

# pkg_install <kanoniczne nazwy...> — mapuje na nazwy dystrybucji i instaluje.
# Pakiety ze "specjalną" instalacją obsługują funkcje install_special_<nazwa>
# zdefiniowane w bibliotece dystrybucji.
pkg_install() {
    local p mapped list="" canonicals=""
    for p in "$@"; do
        mapped="${PKG_MAP[$p]:-$p}"
        if declare -f "install_special_${p}" >/dev/null 2>&1; then
            if $DRY_RUN; then
                echo "[dry-run] instalacja specjalna: $p"
            else
                log "Instaluję (specjalnie): $p"
                "install_special_${p}" || warn "Nie udało się: $p"
            fi
            canonicals+=" $p"
            continue
        fi
        list+=" $mapped"
        canonicals+=" $p"
    done
    if [ -n "$list" ]; then
        # rozbicie wartości typu "ttf-nerd-fonts-symbols ttf-jetbrains-mono-nerd"
        # shellcheck disable=SC2086
        distro_install $list
    fi
    _INSTALLED_PKGS+=" $canonicals"
}
