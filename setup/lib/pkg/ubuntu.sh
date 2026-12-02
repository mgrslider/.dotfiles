#!/bin/bash
# Ubuntu (i pochodne: mint, pop!_os itd. — traktowane jak ubuntu)

declare -gA PKG_MAP=(
    [build-tools]=build-essential
    [gnome]=ubuntu-desktop
    [i3-wm]=i3
    [xorg-server]=xserver-xorg
    [xorg-xauth]=xauth
    # ly: brak w repozytoriach — pomijany (distro_install warn); do ręcznej budowy patrz README ly
    [lm-sensors]=lm-sensors
    [network-manager]=network-manager
    [network-manager-applet]=network-manager-gnome
    [fonts-nerd]=fonts-jetbrains-mono   # brak pełnych nerd fonts w repo — glify mogą być niepełne
    [android-tools]=adb
    [docker]=docker.io
    [nvidia-driver]=nvidia-driver-580
)

env_setup() {
    sudo apt update
    # universe/multiverse przydatne dla i3, steam itd.
    sudo add-apt-repository -y universe multiverse || true
    sudo apt update
}

distro_install() {
    local p
    for p in "$@"; do
        if ! apt-cache show "$p" &>/dev/null; then
            warn "Ubuntu: pomijam '$p' — brak w repozytoriach"
            continue
        fi
        sudo apt install -y "$p"
    done
}

# ghostty: oficjalnie w repo od Ubuntu 26.04; starsze wersje -> skrypt społecznościowy
install_special_ghostty() {
    . /etc/os-release
    # porównanie wersji "24.04"/"26.04" przez sort -V (VERSION_ID nie jest liczbą całkowitą)
    local lowest="$(printf '%s\n' "26.04" "${VERSION_ID:-0}" | sort -V | head -n1)"
    if [ "$lowest" = "26.04" ]; then
        log "Ghostty: instalacja z oficjalnego repozytorium"
        sudo apt install -y ghostty && return 0
    fi
    log "Ghostty: instalacja ze skryptu społecznościowego (mkasberg/ghostty-ubuntu)"
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/mkasberg/ghostty-ubuntu/HEAD/install.sh)" \
        || warn "Nie udało się zainstalować ghostty ze skryptu"
}

# starship: instalator oficjalny
install_special_starship() {
    curl -sS https://starship.rs/install.sh | sh -s -- -y
}

post_install() {
    post_install_services
}
