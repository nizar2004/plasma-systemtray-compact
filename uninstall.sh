#!/usr/bin/env bash
# Restore Arch Linux's packaged KDE Plasma system tray plugin.
set -Eeuo pipefail

readonly PLUGIN_PATH="/usr/lib/qt6/plugins/plasma/applets/org.kde.plasma.systemtray.so"
readonly DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
readonly BACKUP_ROOT="$DATA_HOME/plasma-systemtray-compact"

if (( EUID == 0 )); then
    printf 'Run this as your normal Plasma user, not as root.\n' >&2
    exit 1
fi

for command_name in pacman systemctl; do
    command -v "$command_name" >/dev/null 2>&1 || {
        printf 'Required command not found: %s\n' "$command_name" >&2
        exit 1
    }
done

printf '\033[1;36m==>\033[0m Restoring the stock plasma-workspace package\n'
sudo pacman -S --noconfirm plasma-workspace

if [[ -f "$PLUGIN_PATH" ]] && ! pacman -Qo "$PLUGIN_PATH" >/dev/null 2>&1; then
    printf '\033[1;31merror:\033[0m %s is not owned by any package.\n' "$PLUGIN_PATH" >&2
    exit 1
fi

printf '\033[1;36m==>\033[0m Restarting plasmashell\n'
systemctl --user restart plasma-plasmashell.service
sleep 3
systemctl --user is-active --quiet plasma-plasmashell.service

rm -f "$BACKUP_ROOT/installed.conf"

printf '\n\033[1;32mStock system tray restored.\033[0m\n'
if [[ -d "$BACKUP_ROOT/backups" ]]; then
    printf 'Backups were kept in %s/backups.\n' "$BACKUP_ROOT"
fi
printf '%s\n' 'The compact icon-only popup and the per-icon hover frame are gone.'
