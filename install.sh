#!/usr/bin/env bash
set -euo pipefail
umask 077

# ===========================================================================
# Global configuration
# ===========================================================================

readonly NIXPKGS="github:NixOS/nixpkgs/nixos-26.11"

readonly GIT_REPO="ardotsis/ar.sis"
readonly GIT_BRANCH="main"

readonly USER_NAME="ardotsis"
readonly USER_PASSWORD_HASH_PATH="/mnt/etc/secrets/${USER_NAME}-password"

readonly LUKS_PASSWORD_FILE="/tmp/luks-password"

USER_PASSWORD=""
LUKS_PASSWORD=""
PASSWORD_HASH_FILE=""
LUKS_PASSWORD_FILE_READY=0

# ===========================================================================
# Cleanup
# ===========================================================================

cleanup() {
	if [[ -n "$PASSWORD_HASH_FILE" ]]; then
		rm -f -- "$PASSWORD_HASH_FILE"
	fi

	if (( LUKS_PASSWORD_FILE_READY )); then
		sudo rm -f -- "$LUKS_PASSWORD_FILE" || true
	fi

	unset USER_PASSWORD LUKS_PASSWORD
}

trap cleanup EXIT

# ===========================================================================
# Host configuration
# ===========================================================================

get_disk_mode() {
	local host="$1"

	case "$host" in
		vmware)
			printf 'luks'
			;;
		kagoya)
			printf 'plain'
			;;
		*)
			echo "Unknown host: $host" >&2
			return 1
			;;
	esac
}

get_boot_mode() {
	local host="$1"

	case "$host" in
		vmware)
			printf 'UEFI'
			;;
		kagoya)
			printf 'BIOS'
			;;
		*)
			echo "Unknown host: $host" >&2
			return 1
			;;
	esac
}

get_current_boot_mode() {
	if [[ -d /sys/firmware/efi ]]; then
		printf 'UEFI'
	elif [[ -d /sys/firmware ]]; then
		printf 'BIOS'
	else
		printf 'UNKNOWN'
	fi
}

# ===========================================================================
# Common utilities
# ===========================================================================

run_nix() {
	nix --extra-experimental-features 'nix-command flakes' "$@"
}

prompt_user_password() {
	read -r -s -p "User password: " USER_PASSWORD </dev/tty
	printf '\n'

	if [[ -z "$USER_PASSWORD" ]]; then
		echo "User password must not be empty." >&2
		return 1
	fi
}

create_password_hash() {
	PASSWORD_HASH_FILE="$(mktemp /tmp/ardotsis-password.XXXXXX)"

	printf '%s\n' "$USER_PASSWORD" |
		run_nix shell "$NIXPKGS#openssl" \
			-c openssl passwd -6 -stdin \
			> "$PASSWORD_HASH_FILE"
}

install_password_hash() {
	sudo install -d -m 700 /mnt/etc/secrets

	sudo install -m 600 \
		"$PASSWORD_HASH_FILE" \
		"$USER_PASSWORD_HASH_PATH"

	rm -f -- "$PASSWORD_HASH_FILE"
	PASSWORD_HASH_FILE=""
}

# ===========================================================================
# Disko
# ===========================================================================

partition_and_mount() {
	local flake="$1"

	# WARNING: Destructive operation.
	# Destroys, formats and mounts disks defined in the Disko configuration.

	run_nix shell "$NIXPKGS#disko" \
		-c sh -c '
			disko_bin="$(command -v disko)"

			sudo -E "$disko_bin" \
				--mode destroy,format,mount \
				--yes-wipe-all-disks \
				--flake "$1"
		' sh "$flake" </dev/tty
}

# ===========================================================================
# LUKS setup: VMware
# ===========================================================================

prompt_luks_password() {
	read -r -s -p "LUKS password: " LUKS_PASSWORD </dev/tty
	printf '\n'

	if [[ -z "$LUKS_PASSWORD" ]]; then
		echo "LUKS password must not be empty." >&2
		return 1
	fi
}

prepare_luks_password() {
	# Mark the file for cleanup even if installation fails.
	LUKS_PASSWORD_FILE_READY=1

	# Do not append a newline to the password.
	printf '%s' "$LUKS_PASSWORD" |
		sudo install -m 600 /dev/stdin "$LUKS_PASSWORD_FILE"

	unset LUKS_PASSWORD
}

remove_luks_password() {
	if (( LUKS_PASSWORD_FILE_READY )); then
		sudo rm -f -- "$LUKS_PASSWORD_FILE"
		LUKS_PASSWORD_FILE_READY=0
	fi
}

setup_luks_disk() {
	local flake="$1"

	prompt_luks_password
	prepare_luks_password

	partition_and_mount "$flake"

	remove_luks_password
}

# ===========================================================================
# Unencrypted disk setup: Kagoya
# ===========================================================================

setup_plain_disk() {
	local flake="$1"

	partition_and_mount "$flake"
}

# ===========================================================================
# Disk setup dispatcher
# ===========================================================================

setup_disk() {
	local disk_mode="$1"
	local flake="$2"

	case "$disk_mode" in
		luks)
			setup_luks_disk "$flake"
			;;
		plain)
			setup_plain_disk "$flake"
			;;
		*)
			echo "Unsupported disk mode: $disk_mode" >&2
			return 1
			;;
	esac
}

# ===========================================================================
# NixOS installation
# ===========================================================================

install_system() {
	local flake="$1"

	sudo nixos-install --root /mnt --flake "$flake"
}

# ===========================================================================
# Main
# ===========================================================================

main() {
	if (( $# != 1 )); then
		echo "Usage: $0 <host>" >&2
		exit 1
	fi

	local host="$1"
	local disk_mode
	local boot_mode
	local current_boot_mode
	local flake="github:${GIT_REPO}?ref=${GIT_BRANCH}#${host}"
	local green=$'\033[32m'
	local red=$'\033[31m'
	local reset=$'\033[0m'
	local boot_status
	local firmware_status
	local boot_modes_match=0

	# -----------------------------------------------------------------------
	# Configuration
	# -----------------------------------------------------------------------

	disk_mode="$(get_disk_mode "$host")"
	boot_mode="$(get_boot_mode "$host")"
	current_boot_mode="$(get_current_boot_mode)"
	boot_status="${green}OK${reset}"

	if [[ "$boot_mode" == "$current_boot_mode" ]]; then
		firmware_status="${green}OK${reset}"
		boot_modes_match=1
	else
		firmware_status="${red}BAD${reset}"
	fi

	echo "========================================"
	echo " NixOS Installation"
	echo "========================================"
	echo " Host:       $host"
	echo " Disk mode:  $disk_mode"
	echo " User:       $USER_NAME"
	echo " Repository: $GIT_REPO"
	echo " Branch:     $GIT_BRANCH"
	echo " Flake:      $flake"
	printf ' Host boot:  %-8s %s\n' "$boot_mode" "$boot_status"
	printf ' Firmware:   %-8s %s\n' "$current_boot_mode" "$firmware_status"
	echo "========================================"
	echo

	if (( ! boot_modes_match )); then
		exit 1
	fi

	# -----------------------------------------------------------------------
	# 1. User password
	# -----------------------------------------------------------------------

	prompt_user_password
	create_password_hash
	unset USER_PASSWORD

	# -----------------------------------------------------------------------
	# 2. Disk preparation
	# -----------------------------------------------------------------------

	setup_disk "$disk_mode" "$flake"

	# -----------------------------------------------------------------------
	# 3. Install user password hash
	# -----------------------------------------------------------------------

	install_password_hash

	# -----------------------------------------------------------------------
	# 4. Install NixOS
	# -----------------------------------------------------------------------

	install_system "$flake"
	
	sudo reboot now
}

main "$@"
