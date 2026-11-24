# AGENTS.md

Dotfiles repo managed with **GNU Stow**. Every top-level directory (except `.git`, `setup`, and the shell scripts) is a separate stow package laid out relative to `$HOME` — e.g. `nvim/.config/nvim` → `~/.config/nvim`, `git/.gitconfig` → `~/.gitconfig`. Profile-aware: `update.sh` skips packages that don't match the environment chosen in `system-setup.sh` (e.g. `i3/` on a GNOME machine).

## Commands
- `./update.sh` — install/refresh all packages. Backs up any real file that conflicts with a stow target into `~/.dotfiles-backup/<timestamp>/`, then `stow -D` + `stow` each package. Restarts i3 only inside an i3 session. Run this after adding/modifying anything.
- `./system-setup.sh` — full fresh-machine bootstrap for **arch / fedora / debian / ubuntu** (derived distros resolved via `ID_LIKE`). Interactive menu by default, or flags: `--profile i3|gnome|minimal`, `--with docker,backup`, `--without audio`, `--list`, `--dry-run` (prints every command it would run, changes nothing). Steps: `1`=packages, `2`=fetch dotfiles, `3`=`update.sh`, `4`=login fixes, `all`=everything. Chosen profile is saved to `~/.config/dotfiles/profile` (read by `update.sh`). Idempotent — re-runs only when the selection changes; delete `~/.system_setup` to force.
  - Packages are defined in `setup/groups.sh` as **canonical names**, mapped per-distro in `setup/lib/pkg/<distro>.sh` (`declare -A PKG_MAP`). Special installs (ghostty/starship on debian/ubuntu) live there as `install_special_<name>` functions.
  - Hard rule: `wm-i3` and `de-gnome` are mutually exclusive.
  - Login fixes: profile `i3` → disable DM, `multi-user.target`, `~/.xinitrc` with `exec i3`. Profile with a DM (GNOME) → **autologin only when LUKS disk encryption is detected** (`has_luks` in `setup/lib/common.sh`); without encryption the password prompt stays.
  - `backup` component installs borg/rclone/onedrive and stows `backup/` (systemd **user timer** `onedrive.timer` — replaces the old cron entry).
- `./export-config.sh` / `./import-config.sh` — encrypted backup/restore (`gpg` AES-256, passphrase-prompted) of **sensitive, non-stow data**: `~/.ssh`, `~/.my-git-credentials`, Thunderbird, **Firefox profile** (`~/.mozilla` + snap variant `~/snap/firefox/common/.mozilla` — passwords via `logins.json`/`key4.db`, so nothing to reconfigure or log in again after restore; Firefox must be closed), `/etc/openvpn`, `/etc/hosts`, fstab/crypttab, LUKS keys. Produces/consumes `backup_YYYYMMDD.tar.gpg`. **Every section is conditional** — missing elements are skipped with a message, not an error (safe on machines without LUKS/openvpn/Thunderbird). These are separate from stow — do not move their file lists into stow packages.

## Gotchas
- `scripts` is a **git-tracked symlink** to `bin/.local/bin` (not a stow package — `update.sh` skips it, as it skips `setup/`). Add scripts under `bin/.local/bin/` (e.g. `bin/.local/bin/backup-data` → installed to `~/.local/bin/backup-data`).
- Do **not** name a bash array `GROUPS` — it's a special built-in bash variable (user group IDs); use `COMPONENTS` in `setup/groups.sh`.
- Cron is gone; the hourly `onedrive --synchronize` runs via `~/.config/systemd/user/onedrive.timer` (stowed from `backup/`, enabled by `update.sh` when the `backup` component is selected).
- `.gitignore` excludes `*.tar.gpg`, `*.tar.gz.gpg`, `vpn.list`, and `nvim/.config/nvim/nvim-pack-lock.json`. The 2.3 GB `backup_*.tar.gpg` in the repo root is **not** tracked.
- Scripts, comments, and output are in **Polish** — match that when editing.
- `git/.gitconfig` contains `includeIf` blocks for `/work/...` dirs and a `credential.helper store --file ~/.my-git-credentials`; it holds a real email. Avoid adding keys/tokens anywhere; sensitive material belongs in the export/import flow, not stow packages.
- No README, no test/lint tooling. Verification = run `./update.sh` (or `stow --simulate` on a package) and confirm links resolve; for the installer use `./system-setup.sh --list` and `bash -n`.
- VM testing: `./setup/test-vm.sh up <arch|fedora|debian|ubuntu>` — throws a QEMU/KVM VM at a cloud image (cloud-init, dedicated key in `~/.cache/dotfiles-vm/test_key`), dotfiles shared via 9p at `/mnt/host`. `ssh`/`clean`/`list` subcommands; disk is a backing-file copy, so `clean` + `up` = fresh machine in seconds. Fedora image filename auto-discovered (release URL changes).
