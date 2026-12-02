#!/bin/bash
# Fedora

declare -gA PKG_MAP=(
    [build-tools]=@development-tools
    [gnome]=@gnome-desktop    # Fedora 45: grupa "GNOME" ma id 'gnome-desktop'
    [i3-wm]=i3
    [xorg-server]=xorg-x11-server-Xorg
    # ly: w oficjalnych repo; ly-selinux = polityka SELinux (sesje bez niej bywają blokowane)
    [ly]="ly ly-selinux"
    [xorg-xauth]=xorg-x11-xauth
    [network-manager]=NetworkManager
    [fonts-nerd]="nerd-fonts jetbrains-mono-fonts"
    [android-tools]=android-tools
    [docker]=docker
    [nvidia-driver]=akmod-nvidia
    [nvidia-settings]=xorg-x11-drv-nvidia
)

env_setup() {
    # ghostty: COPR (oficjalna droga wg ghostty.org/docs/install/binary)
    if group_packages core | grep -q ghostty; then
        sudo dnf copr enable -y scottames/ghostty || warn "Nie udało się włączyć COPR scottames/ghostty"
    fi
    # sterowniki NVIDIA wymagają RPM Fusion (nonfree)
    if group_selected nvidia; then
        sudo dnf install -y "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-$(rpm -E %fedora).noarch.rpm" || true
        sudo dnf install -y "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-$(rpm -E %fedora).noarch.rpm" || true
    fi
    sudo dnf makecache -q || true
}

distro_install() {
    local p
    for p in "$@"; do
        # grupy dnf (np. @development-tools) instalujemy przez `dnf group install`
        if [[ "$p" == @* ]]; then
            sudo dnf group install -y "${p#@}"
            continue
        fi
        if ! dnf -q list available "$p" &>/dev/null; then
            warn "Fedora: pomijam '$p' — brak w repozytoriach"
            continue
        fi
        sudo dnf install -y "$p"
    done
}

post_install() {
    post_install_services
}
