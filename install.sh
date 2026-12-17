#!/usr/bin/env bash
set -euo pipefail
umask 077

HOST="${1:?Usage: $0 <host>}"
BRANCH="test"

NIXPKGS="github:NixOS/nixpkgs/nixos-26.11"
FLAKE="github:ardotsis/ar.sis?ref=$BRANCH#$HOST"

NIX=(nix --extra-experimental-features 'nix-command flakes')


# 1. Disko: partition, format and mount
"${NIX[@]}" shell "$NIXPKGS#disko" \
    -c sh -c '
        sudo -E "$(command -v disko)" \
            --mode destroy,format,mount \
            --yes-wipe-all-disks \
            --flake "$1"
    ' sh "$FLAKE" </dev/tty


# 2. Generate password hash
sudo install -d -m 700 /mnt/etc/secrets

PASSWORD_HASH="$(mktemp /tmp/kana-password.XXXXXX)"
trap 'rm -f "$PASSWORD_HASH"' EXIT

"${NIX[@]}" shell \
    "$NIXPKGS#openssl" \
    "$NIXPKGS#coreutils" \
    -c sh -c 'umask 077; openssl passwd -6 > "$1"' \
    sh "$PASSWORD_HASH" </dev/tty

sudo install -m 600 \
    "$PASSWORD_HASH" \
    /mnt/etc/secrets/kana-password


# 3. Install NixOS
sudo nixos-install --root /mnt --flake "$FLAKE"
