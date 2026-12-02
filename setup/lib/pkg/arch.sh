#!/bin/bash
# Arch Linux (i pochodne: manjaro itp.)

# Mapa: nazwa kanoniczna -> nazwa pakietu w pacmanie
# (brak wpisu = nazwa identyczna; wartości ze spacją rozbijane są na kilka pakietów)
# -g: declare wewnątrz funkcji (source z load_distro_lib) tworzy lokalne — mapa ma być globalna
declare -gA PKG_MAP=(
    [build-tools]=base-devel
    [i3-wm]=i3-wm
    [xorg-server]=xorg-server
    # ly: TUI DM w repo [extra]; xorg-xauth wymagany dla sesji X11
    [ly]=ly
    [xorg-xauth]=xorg-xauth
    [lm-sensors]=lm_sensors
    [network-manager]=networkmanager
    [network-manager-applet]=network-manager-applet
    [fonts-nerd]="ttf-nerd-fonts-symbols ttf-jetbrains-mono-nerd"
    [android-tools]=android-tools
    [docker]=docker
    [nvidia-driver]=nvidia
)

env_setup() {
    # steam wymaga repozytorium [multilib]
    if group_selected games && ! grep -q '^\[multilib\]' /etc/pacman.conf; then
        log "Włączam [multilib] w /etc/pacman.conf (dla steam)"
        sudo sed -i 's/^#\[multilib\]/[multilib]/; /^#Include = \/etc\/pacman.d\/mirrorlist-nonlibre$/s/^#//' /etc/pacman.conf
    fi
    sudo pacman -Sy --noconfirm
}

distro_install() {
    local p
    for p in "$@"; do
        if ! pacman -Si "$p" &>/dev/null; then
            warn "Arch: pomijam '$p' — brak w repozytoriach"
            continue
        fi
        sudo pacman -S --needed --noconfirm "$p"
    done
}

post_install() {
    post_install_services
}
