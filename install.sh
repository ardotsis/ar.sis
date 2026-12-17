#!/usr/bin/env bash
set -euo pipefail

HOST="$1"
BRANCH="test"

FLAKE="github:ardotsis/ar.sis?ref=$BRANCH#$HOST"

# disko automatically mount the disk (/mnt)
nix-shell -p disko --run \
    "sudo -E \"\$(command -v disko)\" \
    --mode destroy,format,mount \
    --yes-wipe-all-disks \
    --flake '$FLAKE'"

# generate password hash (sha-512)
sudo mkdir -p /mnt/etc/secrets

nix-shell -p openssl --run 'openssl passwd -6' |
    sudo tee /mnt/etc/secrets/kana-password >/dev/null

sudo chmod 600 /mnt/etc/secrets/kana-password

sudo nixos-install --root /mnt --flake "$FLAKE"
