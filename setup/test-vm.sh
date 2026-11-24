#!/bin/bash
set -euo pipefail

# test-vm.sh — testowanie instalatora na wirtualnych maszynach QEMU/KVM.
# Używa oficjalnych obrazów cloud (cloud-init) + backing file: każdy 'up'
# zaczyna od czystej maszyny, bazowy obraz nigdy się nie zmienia.
#
# Użycie:
#   ./setup/test-vm.sh up <arch|fedora|debian|ubuntu>     # świeża VM (nowy dysk + okno qemu)
#   ./setup/test-vm.sh start <dystrybucja>                # qemu na ISTNIEJĄCYM dysku (podgląd bez resetu)
#   ./setup/test-vm.sh ssh <dystrybucja>                  # ssh do działającej VM
#   ./setup/test-vm.sh clean <dystrybucja>                # usuń dysk VM (reset)
#   ./setup/test-vm.sh list                               # stan obrazów i dysków
#
# Logowanie w VM: user 'test', hasło 'test123' (i klucz SSH).
#
# Zmienne: MEM (domyślnie 4G), SMP (2), QEMU_DISPLAY (gtk|none — NIE używamy nazwy
# DISPLAY, bo to specjalna zmienna środowiskowa X11), FEDORA_URL (nadpisz wersję
# Fedory), VM_DIR (katalog roboczy, domyślnie ~/.cache/dotfiles-vm), QEMU_EXTRA
# (dodatkowe flagi qemu, np. GL: QEMU_EXTRA='-device virtio-vga-gl -display gtk,gl=on').
#
# W VM katalog dotfiles jest podmontowany przez 9p pod /mnt/host — testujesz
# DOKŁADNIE ten kod, który masz lokalnie, bez klonowania z GitHuba.

VM_DIR="${VM_DIR:-$HOME/.cache/dotfiles-vm}"
# repo dotfiles = katalog nadrzędny nad setup/ (to ono jest udostępniane przez 9p)
DOTFILES_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MEM="${MEM:-4G}"
SMP="${SMP:-2}"
QEMU_DISPLAY="${QEMU_DISPLAY:-gtk}"   # nie DISPLAY — to zmienna X11 hosta (:0)!
SSH_PORT_BASE=2222    # arch=22221 fedora=22222 debian=22223 ubuntu=22224

declare -A IMAGE_URL=(
    [arch]="https://geo.mirror.pkgbuild.com/images/latest/Arch-Linux-x86_64-cloudimg.qcow2"
    [debian]="https://cloud.debian.org/images/cloud/bookworm/latest/debian-12-generic-amd64.qcow2"
    [ubuntu]="https://cloud-images.ubuntu.com/noble/current/noble-server-cloudimg-amd64.img"
    # Fedora: nazwa pliku zmienia się z każdym wydaniem — wykrywana dynamicznie (patrz image_url)
)
declare -A DISK_SIZE=( [arch]=10G [debian]=10G [ubuntu]=20G [fedora]=20G )
declare -A PORT_OFFSET=( [arch]=1 [fedora]=2 [debian]=3 [ubuntu]=4 )

die() { echo "[!] $*" >&2; exit 1; }
ssh_port() { echo "$((SSH_PORT_BASE * 10 + ${PORT_OFFSET[$1]}))"; }

# --- Obrazy -------------------------------------------------------------------

# URL obrazu Fedora — wykryj najnowsze wydanie z listingu (nazwa pliku się zmienia)
fedora_latest_url() {
    local base="https://dl.fedoraproject.org/pub/fedora/linux/releases"
    local rel file
    for rel in 45 44 43; do
        file=$(curl -s "$base/$rel/Cloud/x86_64/images/" \
            | grep -oE '"Fedora-Cloud-Base-Generic[^"]*qcow2"' \
            | tr -d '"' | sort -V | tail -1)
        [ -n "$file" ] && { echo "$base/$rel/Cloud/x86_64/images/$file"; return 0; }
    done
    return 1
}

image_url() {
    if [ "$1" = "fedora" ]; then
        echo "${FEDORA_URL:-$(fedora_latest_url)}"
    else
        echo "${IMAGE_URL[$1]}"
    fi
}

ensure_image() {
    local distro=$1 url image
    image="$VM_DIR/$(basename "$(image_url "$distro")")"
    if [ ! -f "$image" ]; then
        echo "==> Pobieram obraz: $(image_url "$distro")" >&2   # stderr: nie psuje $(ensure_image ...)
        curl -fL --progress-bar -o "$image" "$(image_url "$distro")"
    fi
    echo "$image"   # na stdout WYŁĄCZNIE ścieżka (cmd substitution)
}

# --- Dysk + seed cloud-init ----------------------------------------------------

disk_path()   { echo "$VM_DIR/$1-disk.qcow2"; }
seed_path()   { echo "$VM_DIR/$1-seed.iso"; }

make_disk() {
    local distro=$1 base
    base=$(ensure_image "$distro")
    # backing file: bazowy obraz tylko do odczytu, dysk testowy = throwaway
    qemu-img create -f qcow2 -b "$base" -F qcow2 "$(disk_path "$distro")" "${DISK_SIZE[$distro]}" >/dev/null
    echo "==> Dysk: $(disk_path "$distro") (${DISK_SIZE[$distro]}, backing: $(basename "$base"))"
}

make_seed() {
    local distro=$1 key="$VM_DIR/test_key" pub
    [ -f "$key" ] || { ssh-keygen -q -t ed25519 -N "" -f "$key" -C dotfiles-vm-test; echo "==> Wygenerowano klucz testowy: $key"; }
    pub=$(cat "$key.pub")

    cat > "$VM_DIR/user-data" <<EOF
#cloud-config
users:
  - name: test
    sudo: ALL=(ALL) NOPASSWD:ALL
    shell: /bin/bash
    lock_passwd: false
    ssh_authorized_keys:
      - $pub
# hasło do logowania na konsoli (tty) — potrzebne do testu profilu i3 (login + startx)
# maszyna testowa lokalna w QEMU, więc proste hasło jest OK
chpasswd:
  expire: false
  users:
    - name: test
      password: test123
      type: text
mounts:
  # katalog dotfiles z hosta — testujesz dokładnie lokalny kod
  - ["hostshare", "/mnt/host", "9p", "trans=virtio,version=9p2000.L,rw", "0", "0"]
growpart:
  mode: auto
EOF
    echo "instance-id: dotfiles-$distro-01
local-hostname: dotfiles-$distro" > "$VM_DIR/meta-data"

    # cloud-localds jeśli jest, w przeciwnym razie genisoimage/xorriso (label "cidata" obowiązkowy)
    if command -v cloud-localds >/dev/null 2>&1; then
        cloud-localds "$(seed_path "$distro")" "$VM_DIR/user-data" "$VM_DIR/meta-data"
    elif command -v genisoimage >/dev/null 2>&1; then
        genisoimage -output "$(seed_path "$distro")" -volid cidata -joliet -rock \
            "$VM_DIR/user-data" "$VM_DIR/meta-data" >/dev/null
    elif command -v xorriso >/dev/null 2>&1; then
        xorriso -as mkisofs -output "$(seed_path "$distro")" -volid cidata -joliet -rock \
            "$VM_DIR/user-data" "$VM_DIR/meta-data" >/dev/null
    else
        die "Brak cloud-localds ani genisoimage/xorriso (pakiet cloud-image-utils / cdrtools)"
    fi
}

# --- Komendy -------------------------------------------------------------------

# Uruchom qemu z oknem (gtk) — wspólne dla up i start
launch_qemu() {
    local distro=$1 display_flag="-display $QEMU_DISPLAY"
    [ "$QEMU_DISPLAY" = "none" ] && display_flag=""

    echo "==> Start VM: $distro (ssh: port $(ssh_port "$distro"), user: test)"
    echo "    w VM: dotfiles pod /mnt/host, np.:"
    echo "      /mnt/host/system-setup.sh --profile i3 --dry-run"
    echo "    (gotowość ssh trwa ~30-60 s; klucz: $VM_DIR/test_key)"
    # shellcheck disable=SC2086
    exec qemu-system-x86_64 -enable-kvm \
        -m "$MEM" -smp "$SMP" \
        -drive file="$(disk_path "$distro")",if=virtio \
        -drive file="$(seed_path "$distro")",if=virtio,format=raw \
        -nic user,hostfwd=tcp::$(ssh_port "$distro")-:22 \
        -virtfs local,path="$DOTFILES_DIR",mount_tag=hostshare,security_model=none,multidevs=remap \
        $display_flag ${QEMU_EXTRA:-}
}

# świeża maszyna: nowy dysk (backing file) + seed + qemu z oknem
cmd_up() {
    local distro="${1:-}"
    [ -n "$distro" ] && [ -n "${PORT_OFFSET[$distro]:-}" ] || die "Użycie: $0 up <arch|fedora|debian|ubuntu>"
    mkdir -p "$VM_DIR"

    make_disk "$distro"
    make_seed "$distro"
    launch_qemu "$distro"
}

# kontynuacja: qemu na istniejącym dysku, bez utraty stanu (np. po reboocie VM)
cmd_start() {
    local distro="${1:-}"
    [ -n "$distro" ] && [ -n "${PORT_OFFSET[$distro]:-}" ] || die "Użycie: $0 start <arch|fedora|debian|ubuntu>"
    mkdir -p "$VM_DIR"

    if [ ! -f "$(disk_path "$distro")" ]; then
        echo "==> Brak dysku dla '$distro' — tworzę świeży (jak 'up')"
        make_disk "$distro"
        make_seed "$distro"
    fi
    launch_qemu "$distro"
}

cmd_ssh() {
    local distro="${1:-}"
    [ -n "$distro" ] && [ -n "${PORT_OFFSET[$distro]:-}" ] || die "Użycie: $0 ssh <arch|fedora|debian|ubuntu>"
    exec ssh -i "$VM_DIR/test_key" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -p "$(ssh_port "$distro")" test@localhost
}

cmd_clean() {
    local distro="${1:-}"
    [ -n "$distro" ] && [ -n "${PORT_OFFSET[$distro]:-}" ] || die "Użycie: $0 clean <arch|fedora|debian|ubuntu>"
    rm -f "$(disk_path "$distro")"
    echo "==> Wyczyszczono: $distro (obraz bazowy został — 'up' da czystą VM)"
}

cmd_list() {
    echo "Katalog: $VM_DIR"
    local d f
    for d in arch fedora debian ubuntu; do
        f="$VM_DIR/$(basename "$(image_url "$d" 2>/dev/null || echo x)")"
        local img="brak"; [ -f "$f" ] && img="jest"
        local disk="—"; [ -f "$(disk_path "$d")" ] && disk="działa/zaśmiecony"
        printf "  %-7s obraz: %-6s dysk: %s (ssh port %s)\n" "$d" "$img" "$disk" "$(ssh_port "$d")"
    done
}

case "${1:-}" in
    up)    shift; cmd_up "$@" ;;
    start) shift; cmd_start "$@" ;;
    ssh)   shift; cmd_ssh "$@" ;;
    clean) shift; cmd_clean "$@" ;;
    list)  cmd_list ;;
    *)     sed -n '3,18p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
