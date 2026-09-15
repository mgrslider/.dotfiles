# AGENTS.md

Dotfiles repo managed with **GNU Stow**. Every top-level directory (except `.cronjobs`, `.git`, and the shell scripts) is a separate stow package laid out relative to `$HOME` — e.g. `nvim/.config/nvim` → `~/.config/nvim`, `git/.gitconfig` → `~/.gitconfig`.

## Commands
- `./update.sh` — install/refresh all packages. Backs up any real file that conflicts with a stow target into `~/.dotfiles-backup/<timestamp>/`, then `stow -D` + `stow` each package. Ends with `i3-msg restart`. Run this after adding/modifying anything.
- `./system-setup.sh` — full fresh-machine bootstrap (Arch/Fedora/Debian): packages, clone+`update.sh`, display-manager/i3 login. **Idempotent** — refuses to re-run unless you delete `~/.system_setup`. Supports `./system-setup.sh <1|2|3|4>` to run a single step.
- `./export-config.sh` / `./import-config.sh` — encrypted backup/restore (`gpg` AES-256, passphrase-prompted) of **sensitive, non-stow data**: `~/.ssh`, `~/.my-git-credentials`, Thunderbird, `/etc/openvpn`, `/etc/hosts`, fstab/crypttab, LUKS keys. Produces/consumes `backup_YYYYMMDD.tar.gpg`. These are separate from stow — do not move their file lists into stow packages.

## Gotchas
- `scripts` is a **git-tracked symlink** to `bin/.local/bin`. Keep the symlink; add scripts under `bin/.local/bin/` (e.g. `bin/.local/bin/backup-data` → installed to `~/.local/bin/backup-data`).
- `.cronjobs/cronjobs` holds raw cron lines (currently `@hourly onedrive --synchronize`) used at install time.
- `.gitignore` excludes `*.tar.gpg`, `*.tar.gz.gpg`, `vpn.list`, and `nvim/.config/nvim/nvim-pack-lock.json`. The 2.3 GB `backup_*.tar.gpg` in the repo root is **not** tracked.
- Scripts, comments, and output are in **Polish** — match that when editing.
- `git/.gitconfig` contains `includeIf` blocks for `/work/...` dirs and a `credential.helper store --file ~/.my-git-credentials`; it holds a real email. Avoid adding keys/tokens anywhere; sensitive material belongs in the export/import flow, not stow packages.
- No README, no test/lint tooling. Verification = run `./update.sh` (or `stow --simulate` on a package) and confirm links resolve.
