#!/usr/bin/env bash
set -euo pipefail
umask 077

LUKS_PASSWORD_FILE="/tmp/luks-password"
PASSWORD_HASH=""
USER_PASSWORD=""
LUKS_PASSWORD=""

remove_luks_password() {
	sudo rm -f "$LUKS_PASSWORD_FILE"
}

cleanup() {
	if [[ -n "$PASSWORD_HASH" ]]; then
		rm -f "$PASSWORD_HASH"
	fi
	remove_luks_password
}

prompt_passwords() {
	read -r -s -p "User password: " USER_PASSWORD </dev/tty
	printf '\n'
	read -r -s -p "LUKS password: " LUKS_PASSWORD </dev/tty
	printf '\n'

	if [[ -z "$USER_PASSWORD" || -z "$LUKS_PASSWORD" ]]; then
		echo "Passwords must not be empty." >&2
		exit 1
	fi
}

run_nix() {
	nix --extra-experimental-features 'nix-command flakes' "$@"
}

prepare_luks_password() {
	local luks_password="$1"

	printf '%s\n' "$luks_password" | sudo install -m 600 /dev/stdin "$LUKS_PASSWORD_FILE"
}

create_password_hash() {
	local user_password="$1"
	local nixpkgs="$2"

	# Hash the user password before disk setup.
	printf '%s\n' "$user_password" | run_nix shell \
		"$nixpkgs#openssl" \
		"$nixpkgs#coreutils" \
		-c sh -c 'umask 077; openssl passwd -6 -stdin > "$1"' \
		sh "$PASSWORD_HASH"
}

partition_and_mount() {
	local nixpkgs="$1"
	local flake="$2"

	# 1. Disko: partition, format and mount
	run_nix shell "$nixpkgs#disko" \
		-c sh -c '
            sudo -E "$(command -v disko)" \
                --mode destroy,format,mount \
                --yes-wipe-all-disks \
                --flake "$1"
        ' sh "$flake" </dev/tty
}

install_password_hash() {
	sudo install -d -m 700 /mnt/etc/secrets
	sudo install -m 600 "$PASSWORD_HASH" /mnt/etc/secrets/kana-password
	rm -f "$PASSWORD_HASH"
	PASSWORD_HASH=""
}

install_system() {
	local flake="$1"

	sudo nixos-install --root /mnt --flake "$flake"
	sudo reboot now
}

main() {
	local host="${1:?Usage: $0 <host>}"
	local nixpkgs="github:NixOS/nixpkgs/nixos-26.11"
	local flake="github:ardotsis/ar.sis?ref=main#$host"

	prompt_passwords

	PASSWORD_HASH="$(mktemp /tmp/kana-password.XXXXXX)"
	trap cleanup EXIT

	prepare_luks_password "$LUKS_PASSWORD"
	unset LUKS_PASSWORD

	create_password_hash "$USER_PASSWORD" "$nixpkgs"
	unset USER_PASSWORD

	partition_and_mount "$nixpkgs" "$flake"

	remove_luks_password
	install_password_hash
	install_system "$flake"
}

main "$@"
