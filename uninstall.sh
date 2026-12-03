#!/usr/bin/env bash
set -euo pipefail
umask 077

source_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck source=install-common.sh
source "$source_dir/install-common.sh"

prepare_install_paths
lock_installation

case "${1:-}" in
    "")
        managed_installation || fail "No managed installation at $target."
        saved=$(archive_current)
        printf 'Uninstalled. Configuration kept in %s\n' "${saved%/config}"
        ;;
    --list)
        [[ $# -eq 1 ]] || fail "Usage: ./uninstall.sh --list"
        for item in "$backup_root"/*/config; do
            if [[ -e $item || -L $item ]]; then
                item=${item%/config}
                printf '%s\n' "${item##*/}"
            fi
        done
        ;;
    --rollback)
        [[ $# -eq 2 && $2 =~ ^[0-9]{8}T[0-9]{6}Z\.[[:alnum:]]{8}$ ]] ||
            fail "Usage: ./uninstall.sh --rollback BACKUP_ID"
        selected="$backup_root/$2"
        [[ -d $selected && ! -L $selected && ( -e $selected/config || -L $selected/config ) ]] ||
            fail "Backup not found: $2"
        saved=
        rollback_cleanup() {
            local status=$?
            if (( status != 0 )) && [[ -n $saved && ! -e $target && ! -L $target ]]; then
                mv -T -- "$saved" "$target" || :
            fi
            exit "$status"
        }
        trap rollback_cleanup EXIT
        trap 'exit 130' INT
        trap 'exit 143' TERM
        if [[ -e $target || -L $target ]]; then
            managed_installation || fail "An unmanaged configuration already exists at $target."
            saved=$(archive_current)
        fi
        mv -T -- "$selected/config" "$target"
        rmdir -- "$selected"
        printf 'Restored %s to %s\n' "$2" "$target"
        if [[ -n $saved ]]; then printf 'Previous installation kept in %s\n' "${saved%/config}"; fi
        ;;
    *) fail "Usage: ./uninstall.sh [--list | --rollback BACKUP_ID]" ;;
esac
