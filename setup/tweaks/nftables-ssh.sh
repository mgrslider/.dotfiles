#!/bin/bash
# Filtr SSH w nftables: port 22 akceptowany tylko z LAN (192.168.100.0/24).
# Celowana tabela inet dotfiles_ssh_filter (hook input, priority -10, bez
# policy drop) — celowo NIE pełny firewall, żeby nie ruszać reguł Dockera
# i OpenVPN. Wychodzące SSH z tej maszyny nie jest filtrowane (hook input).
# UWAGA: nie włączaj stockowej usługi nftables (/etc/nftables.conf ma policy
# drop na input i forward — położy Dockera); ten tweak używa własnej usługi.
set -euo pipefail

sudo mkdir -p /etc/nftables.d
sudo tee /etc/nftables.d/ssh-filter.nft >/dev/null <<'EOF'
#!/usr/bin/nft -f
# SSH tylko z LAN — ładowane przez dotfiles-ssh-filter.service (tweak:
# setup/tweaks/nftables-ssh.sh). LAN: 192.168.100.0/24.
table inet dotfiles_ssh_filter {
  chain input {
    type filter hook input priority -10; policy accept;
    ct state established,related accept
    ip saddr 192.168.100.0/24 tcp dport 22 accept
    tcp dport 22 counter drop
  }
}
EOF

sudo tee /etc/systemd/system/dotfiles-ssh-filter.service >/dev/null <<'EOF'
[Unit]
Description=Dotfiles: filtr SSH (port 22 tylko z LAN)
After=network-pre.target
Before=network.target sshd.service

[Service]
Type=oneshot
ExecStartPre=/bin/sh -c '/usr/bin/nft delete table inet dotfiles_ssh_filter 2>/dev/null || true'
ExecStart=/usr/bin/nft -f /etc/nftables.d/ssh-filter.nft
ExecStop=/bin/sh -c '/usr/bin/nft delete table inet dotfiles_ssh_filter 2>/dev/null || true'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now dotfiles-ssh-filter.service
echo "OK: port 22 otwarty tylko z 192.168.100.0/24 (podgląd: nft list table inet dotfiles_ssh_filter)"
