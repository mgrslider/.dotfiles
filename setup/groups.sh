#!/bin/bash
# Definicje komponentów — nazwy KANONICZNE, mapowane na nazwy dystrybucji
# w setup/lib/pkg/<dystrybucja>.sh (PKG_MAP).
#
# Grupy wzajemnie wykluczalne: wm-i3 i de-gnome (twardo: albo i3, albo DE).
# "core" jest zawsze instalowany.

# UWAGA: nie nazywaj tej tablicy GROUPS — to specjalna zmienna basha (ID grup użytkownika)
COMPONENTS=(core wm-i3 de-gnome audio apps extra games nvidia backup)

GROUP_CORE=(
    git vim neovim tmux stow fzf zsh
    curl gnupg rsync htop btop tar unzip pv
    starship bash-completion
    network-manager openvpn
    nautilus
    build-tools          # kompilator C — nvim-treesitter kompiluje parsery sam
    android-tools        # adb — używany przez bin/adb_log
    ghostty              # terminal; na debianie instalowany skryptem (patrz pkg/debian.sh)
)

GROUP_WM_I3=(
    i3-wm i3blocks i3lock
    xorg-server
    # logowanie: ly (TUI DM) + xorg-xauth (wymagane dla sesji X11)
    ly xorg-xauth
    rofi feh dunst maim xclip xdotool redshift
    polybar
    ddcutil lm-sensors smartmontools
    network-manager-applet
    fonts-nerd
)

GROUP_DE_GNOME=(gnome)

GROUP_AUDIO=(pipewire pipewire-pulse pipewire-alsa wireplumber pavucontrol)

GROUP_APPS=(firefox thunderbird keepassxc libreoffice gnome-disk-utility)

GROUP_EXTRA=(docker scrcpy)

GROUP_GAMES=(steam)

GROUP_NVIDIA=(nvidia-driver nvidia-settings)

GROUP_BACKUP=(borg rclone onedrive)

# Domyślne zestawy per profil (komponenty opcjonalne dokłada menu/--with)
profile_default_groups() {
    case "$1" in
        i3)      echo "core wm-i3 audio apps" ;;
        gnome)   echo "core de-gnome apps" ;;
        minimal) echo "core" ;;
        *) return 1 ;;
    esac
}

# Grupa pakietów wg nazwy
group_packages() {
    case "$1" in
        core)     echo "${GROUP_CORE[@]}" ;;
        wm-i3)    echo "${GROUP_WM_I3[@]}" ;;
        de-gnome) echo "${GROUP_DE_GNOME[@]}" ;;
        audio)    echo "${GROUP_AUDIO[@]}" ;;
        apps)     echo "${GROUP_APPS[@]}" ;;
        extra)    echo "${GROUP_EXTRA[@]}" ;;
        games)    echo "${GROUP_GAMES[@]}" ;;
        nvidia)   echo "${GROUP_NVIDIA[@]}" ;;
        backup)   echo "${GROUP_BACKUP[@]}" ;;
        *) return 1 ;;
    esac
}
