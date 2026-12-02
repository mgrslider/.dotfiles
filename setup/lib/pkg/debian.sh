#!/bin/bash
# Debian (wersje >= bookworm)

declare -gA PKG_MAP=(
    [build-tools]=build-essential
    [i3-wm]=i3
    [xorg-server]=xserver-xorg
    [xorg-xauth]=xauth
    # ly: brak w repozytoriach — pomijany (distro_install warn); do ręcznej budowy patrz README ly
    [lm-sensors]=lm-sensors
    [network-manager]=network-manager
    [network-manager-applet]=network-manager-gnome
    [firefox]=firefox-esr
    [fonts-nerd]=fonts-jetbrains-mono   # brak pełnych nerd fonts w repo — glify mogą być niepełne
    [android-tools]=adb
    [docker]=docker.io
    [steam]=steam-installer
    [nvidia-driver]=nvidia-driver
)

env_setup() {
    sudo apt update
    # repozytoria contrib/non-free (do 2025 przez add-apt-repository)
    sudo apt install -y software-properties-common
    sudo add-apt-repository -y contrib non-free non-free-firmware
    # steam (i386) — tylko gdy wybrany
    if group_selected games; then
        sudo dpkg --add-architecture i386
    fi
    sudo apt update
}

distro_install() {
    local p
    for p in "$@"; do
        if ! apt-cache show "$p" &>/dev/null; then
            warn "Debian: pomijam '$p' — brak w repozytoriach"
            continue
        fi
        sudo apt install -y "$p"
    done
}

# ghostty: brak w repo debiana — instalacja skryptem społecznościowym
# (mkasberg/ghostty-ubuntu, wg ghostty.org/docs/install/binary obsługuje też debiana)
install_special_ghostty() {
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
