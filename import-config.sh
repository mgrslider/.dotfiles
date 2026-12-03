#!/bin/bash
set -e

# Import danych z zaszyfrowanego archiwum (export-config.sh).
# Sekcje opcjonalne — pytania na starcie (thunderbird domyślnie NIE);
# sekcja jest też pomijana, gdy w archiwum jej nie ma.
#
# Użycie: ./import-config.sh backup_XXXXXXXX.tar.gpg [--yes]
#
# NIE uruchamiaj przez sudo — dane wracają do $HOME zwykłego usera, a sudo
# skrypt wywołuje sam (tylko do zapisu w /etc/*).
[ "$(id -u)" -eq 0 ] && { echo "BŁĄD: uruchom jako zwykły użytkownik, BEZ sudo"; exit 1; }

FILE=""
for a in "$@"; do
    case "$a" in
        --yes) YES_ALL=true ;;
        *) FILE="$a" ;;
    esac
done
if [ -z "$FILE" ]; then
    echo "Użycie: ./import-config.sh backup_XXXXXXXX.tar.gpg [--yes]"
    exit 1
fi

# zależności (arch/fedora) — dociągamy brakujące (acl z setfacl często nieobecne)
if ! command -v pv >/dev/null || ! command -v gpg >/dev/null || ! command -v tar >/dev/null || ! command -v setfacl >/dev/null; then
    if command -v pacman >/dev/null; then
        sudo pacman -S --needed --noconfirm pv gnupg tar acl
    elif command -v dnf >/dev/null; then
        sudo dnf install -y pv gnupg2 tar acl
    else
        echo "Zainstaluj ręcznie: pv, gnupg, tar, acl"; exit 1
    fi
fi
if ! command -v setfacl >/dev/null; then
    echo "[!] Brak setfacl — sekcje ACL zostaną pominięte (zainstaluj pakiet acl)"
fi

copy_item() {
    local src=$1 dst=$2 label=$3
    [ -e "$src" ] || { echo "  -> $label: pomijam (brak $src)"; return 0; }
    local size=$(du -sb "$src" 2>/dev/null | cut -f1)
    echo "  -> $label ($(du -sh "$src" | cut -f1))"
    mkdir -p "$dst"
    tar -C "$src" -cf - . | pv -s "$size" | tar -C "$dst" -xf -
}

RESTORE_DIR=~/backup_restore
mkdir -p "$RESTORE_DIR"

read -s -p "Podaj hasło do archiwum: " PASS; echo
SIZE=$(stat -c%s "$FILE")
gpg --batch --yes --passphrase-fd 3 -d "$FILE" 3<<<"$PASS" \
    | pv -s "$SIZE" \
    | tar -x -C "$RESTORE_DIR"
unset PASS

# --- sekcje -----------------------------------------------------------------------
sec_git_credentials() {
    if [ -f "$RESTORE_DIR/my-git-credentials" ]; then
        cp "$RESTORE_DIR/my-git-credentials" ~/.my-git-credentials
        chmod 600 ~/.my-git-credentials
    else
        echo "  -> my-git-credentials: pomijam (brak w archiwum)"
    fi
}

sec_ssh() {
    if [ -d "$RESTORE_DIR/ssh" ]; then
        # scal do istniejącego ~/.ssh — cp -r bez /. przy istniejącym katalogu
        # robiłby zagnieżdżony ~/.ssh/ssh
        mkdir -p ~/.ssh
        cp -r "$RESTORE_DIR/ssh/." ~/.ssh/
        chmod 700 ~/.ssh
        # rekurencyjnie (podkatalogi też), a pliki .pub wracają do 644
        chmod -R u+rwX,go-rwx ~/.ssh
        find ~/.ssh -name '*.pub' -exec chmod 644 {} +
    else
        echo "  -> ssh: pomijam (brak w archiwum)"
    fi
}

sec_openvpn() {
    if [ -d "$RESTORE_DIR/openvpn" ]; then
        sudo mkdir -p /etc/openvpn
        sudo cp -r "$RESTORE_DIR/openvpn/." /etc/openvpn/
        if command -v setfacl >/dev/null; then
            sudo setfacl -m u:$USER:rx /etc/openvpn/client/
        fi
        # setup sudoers dla vpns (nazwa neutralna środowiskowo — nie openvpn-i3)
        echo "$USER ALL=(root) NOPASSWD: /usr/bin/systemctl start openvpn-client@*, /usr/bin/systemctl stop openvpn-client@*, /usr/bin/ls /etc/openvpn/client/" | sudo tee /etc/sudoers.d/openvpn-user > /dev/null
        sudo chmod 440 /etc/sudoers.d/openvpn-user
        sudo visudo -c
    else
        echo "  -> openvpn: pomijam (brak w archiwum)"
    fi
}

sec_thunderbird() {
    local src="$RESTORE_DIR/thunderbird"
    if [ -d "$src" ]; then
        # stare archiwa trzymały katalog w środku (thunderbird/thunderbird)
        [ -d "$src/thunderbird" ] && src="$src/thunderbird"
        copy_item "$src" ~/.thunderbird "thunderbird"
    else
        echo "  -> thunderbird: pomijam (brak w archiwum)"
    fi
}

# Firefox — CAŁY profil (logowania, zakładki, rozszerzenia, otwarte karty) wraca
# takim, jakim był na starej maszynie: nic nie trzeba konfigurować ani logować.
# Profil NIGDY nie idzie do stow/repo — tylko przez ten szyfrowany import.
# UWAGA: Firefox wybiera profil po hashu ŚCIEŻKI instalacji (installs.ini i
# sekcje [Install...] w profiles.ini). Hash na nowej maszynie jest inny, więc
# bez naprawy poniżej Firefox otworzyłby świeży, PUSTY profil zamiast
# przywróconego — ff_fix_default_profile przepina profil domyślny pod tę maszynę.
ff_fix_default_profile() {
    local dir=$1 ini="$1/profiles.ini" def tmp
    [ -f "$ini" ] || return 0
    # profil domyślny wg starej instalacji: installs.ini albo [Install...] w profiles.ini
    # (warunki przez if — [ ... ] && ... pod set -e potrafi zabić skrypt)
    def=""
    if [ -f "$dir/installs.ini" ]; then
        def=$(awk -F= '/^\[/{take=1; next} take&&/^Default=/{d=$2} END{print d}' "$dir/installs.ini")
    fi
    if [ -z "$def" ]; then
        def=$(awk -F= '/^\[Install/{take=1; next} /^\[/{take=0} take&&/^Default=/{d=$2} END{print d}' "$ini")
    fi
    if [ -z "$def" ]; then
        return 0
    fi
    rm -f "$dir/installs.ini"
    tmp="$ini.tmp"
    # usuń sekcje [Install...] (hash innej maszyny) i stare wpisy Default,
    # a właściwemu profilowi (Path=$def) wpisz Default=1
    awk -F= -v def="$def" '
        /^\[Install/      {skip=1; next}
        /^\[/             {skip=0}
        skip              {next}
        /^Default[ \t]*=/ {next}
        {print}
        /^\[Profile[0-9]+\]/ {sec=$0}
        sec!="" && /^Path[ \t]*=/ && ($2==def) {print "Default=1"}
    ' "$ini" > "$tmp" && mv "$tmp" "$ini"
    echo "  -> firefox: profil domyślny ustawiono na '$def' (dopasowany do tej maszyny)"
}

sec_firefox() {
    if ! [ -d "$RESTORE_DIR/firefox-xdg" ] && ! [ -d "$RESTORE_DIR/firefox-legacy" ]; then
        echo "  -> firefox: pomijam (brak w archiwum)"
        return 0
    fi
    if pgrep -x firefox >/dev/null 2>&1 || pgrep -x firefox-esr >/dev/null 2>&1; then
        echo "BŁĄD: Firefox jest uruchomiony — zamknij go i uruchom import ponownie"
        exit 1
    fi
    if [ -d "$RESTORE_DIR/firefox-xdg" ]; then
        # stare archiwa trzymały katalog w środku (firefox-xdg/mozilla)
        local xdg="$RESTORE_DIR/firefox-xdg"
        [ -d "$xdg/mozilla" ] && xdg="$xdg/mozilla"
        # całość zamiast scalania — nadpisujemy lokalne dane profilem z archiwum
        [ -d ~/.config/mozilla ] && rm -rf ~/.config/mozilla
        copy_item "$xdg" ~/.config/mozilla "firefox (~/.config/mozilla)"
    fi
    if [ -d "$RESTORE_DIR/firefox-legacy" ]; then
        local leg="$RESTORE_DIR/firefox-legacy"
        [ -d "$leg/mozilla" ] && leg="$leg/mozilla"
        [ -d ~/.mozilla ] && rm -rf ~/.mozilla
        copy_item "$leg" ~/.mozilla "firefox (~/.mozilla)"
    fi
    ff_fix_default_profile ~/.config/mozilla/firefox
    ff_fix_default_profile ~/.mozilla/firefox
}

# UWAGA: set -e — funkcja MUSI zwrócić 0, gdy elementu nie ma w archiwum
# (jednolinijkowiec [...] && ... kończyłby skrypt; crypttab/hosts są warunkowe).
sec_hosts() {
    if [ -f "$RESTORE_DIR/hosts" ]; then
        sudo cp "$RESTORE_DIR/hosts" /etc/hosts
    else
        echo "  -> hosts: pomijam (brak w archiwum)"
    fi
}

sec_crypttab() {
    if [ -s "$RESTORE_DIR/crypttab" ]; then
        sudo cp "$RESTORE_DIR/crypttab" /etc/crypttab
    else
        echo "  -> crypttab: pomijam (brak w archiwum)"
    fi
}

sec_fstab() {
    if [ -f "$RESTORE_DIR/fstab_snippet" ]; then
        sudo tee -a /etc/fstab < "$RESTORE_DIR/fstab_snippet" > /dev/null
        sudo systemctl daemon-reload
        sudo mount -a && echo "OK — montowanie działa." \
            || echo "BŁĄD montowania — sprawdź /etc/fstab!"
    else
        echo "  -> fstab_snippet: pomijam (brak w archiwum)"
    fi
}

sec_luks_keys() {
    if [ -d "$RESTORE_DIR/luks-keys" ]; then
        sudo mkdir -p /etc/luks-keys
        sudo cp -r "$RESTORE_DIR/luks-keys/." /etc/luks-keys/
    else
        echo "  -> luks-keys: pomijam (brak w archiwum)"
    fi
}

# --- wybór sekcji -------------------------------------------------------------------
SECTIONS=(git-credentials ssh openvpn hosts fstab crypttab luks-keys thunderbird firefox)

echo "Sekcje do importu:"
declare -A DO=()
for s in "${SECTIONS[@]}"; do
    if $YES_ALL; then
        DO[$s]=1
        [ "$s" = "thunderbird" ] && DO[$s]=0      # domyślnie NIE
        continue
    fi
    if [ "$s" = "thunderbird" ]; then
        read -rp "  $s [t/N]: " a; a="${a:-n}"
    else
        read -rp "  $s [T/n]: " a; a="${a:-t}"
    fi
    [[ "$a" == [Tt]* ]] && DO[$s]=1 || DO[$s]=0
done

for s in "${SECTIONS[@]}"; do
    if [ "${DO[$s]}" = 1 ]; then
        "sec_${s//-/_}"
    else
        echo "  -> $s: pomijam (nie wybrano)"
    fi
done

# Fix remote dla .dotfiles (jeśli repo już sklonowane)
if [ -d ~/.dotfiles/.git ]; then
    git -C ~/.dotfiles remote set-url origin git@github.com:mgrslider/.dotfiles.git
fi

rm -rf "$RESTORE_DIR"
echo "Przywrócono. Dalej: setup-<dystrybucja>.sh all"
