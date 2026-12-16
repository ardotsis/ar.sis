#!/usr/bin/env bash
set -Eeuo pipefail

FLAKE="github:ardotsis/ar.sis?ref=test#vmware"
DISKO="github:nix-community/disko/latest#disko-install"
DISK="${1:-/dev/sda}"

HASH_FILE="$(mktemp /tmp/kana-password.XXXXXX)"
trap 'rm -f "$HASH_FILE"' EXIT

echo "== NixOS Installation =="

# Resize mount size for '.rw-store'
mount -o remount,size=14G,noatime /nix/.rw-store

# Require UEFI
if [[ ! -d /sys/firmware/efi ]]; then
    echo "Error: VM is not booted in UEFI mode." >&2
    exit 1
fi

# Check target disk
if [[ ! -b "$DISK" ]]; then
    echo "Error: Disk not found: $DISK" >&2
    exit 1
fi

echo
echo "Target disk:"
lsblk -d -o NAME,SIZE,MODEL "$DISK"

if lsblk -nrpo MOUNTPOINT "$DISK" | grep -qE '^/'; then
    echo "Error: Target disk has mounted partitions." >&2
    exit 1
fi

# Generate password hash
echo
echo "== Set kana login password =="

nix --extra-experimental-features 'nix-command flakes' shell \
    github:NixOS/nixpkgs/nixos-26.11#openssl \
    github:NixOS/nixpkgs/nixos-26.11#coreutils \
    --command bash -c \
    'openssl passwd -6 > "$1"' _ "$HASH_FILE"

if ! grep -q '^\$6\$' "$HASH_FILE"; then
    echo "Error: Password hash generation failed." >&2
    exit 1
fi

chmod 600 "$HASH_FILE"

echo "Password hash generated."

# Final confirmation
echo
echo "WARNING: ALL DATA ON $DISK WILL BE ERASED."
read -r -p "Type ERASE $DISK to continue: " CONFIRM

if [[ "$CONFIRM" != "ERASE $DISK" ]]; then
    echo "Installation cancelled."
    exit 1
fi

# Install
echo
echo "== Installing NixOS =="

sudo nix --extra-experimental-features 'nix-command flakes' run \
    "$DISKO" -- \
    --write-efi-boot-entries \
    --flake "$FLAKE" \
    --disk main "$DISK" \
    --extra-files "$HASH_FILE" /etc/secrets/kana-password

echo
echo "Installation completed."
