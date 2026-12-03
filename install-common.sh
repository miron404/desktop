#!/usr/bin/env bash

fail() {
    printf '%s\n' "$*" >&2
    exit 1
}

prepare_install_paths() {
    (( EUID != 0 )) || fail "Run as the unprivileged desktopdev user."
    local home
    home=$(realpath -e -- "${HOME:?}")
    [[ -d $home && $(stat -c %u -- "$home") == "$EUID" ]] ||
        fail "HOME must be a directory owned by the invoking user."
    config_root=$(realpath -m -- "${XDG_CONFIG_HOME:-$home/.config}")
    [[ $config_root == "$home" || $config_root == "$home/"* ]] || fail "XDG_CONFIG_HOME must be inside HOME."
    target="$config_root/awesome-desktop"
    backup_root="$config_root/awesome-desktop-backups"
    [[ ! -L $backup_root ]] || fail "The backup directory must be a real directory."
    mkdir -p -- "$config_root" "$backup_root"
}

lock_installation() {
    local lock="$backup_root/.lock"
    [[ ! -L $lock ]] || fail "The installation lock must be a regular file."
    exec {install_lock}>"$lock"
    flock -n "$install_lock" || fail "Another installation or rollback is running."
}

archive_current() {
    local archive
    archive=$(mktemp -d "$backup_root/$(date -u +%Y%m%dT%H%M%SZ).XXXXXXXX")
    if ! mv -T -- "$target" "$archive/config"; then
        rmdir -- "$archive"
        return 1
    fi
    printf '%s\n' "$archive/config"
}

managed_installation() {
    [[ -d $target && ! -L $target && -f $target/.awesome-desktop-managed ]]
}
