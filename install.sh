#!/usr/bin/env bash
# Install the compact KDE Plasma 6 system tray popup.
#
# This patches KDE's existing org.kde.plasma.systemtray applet. It does not
# create a new plasmoid and it does not replace the panel.
set -Eeuo pipefail

# A user's pager configuration must not block a curl-piped installation.
export GIT_PAGER=cat

readonly REPO_URL="https://github.com/nizar2004/plasma-systemtray-compact.git"
readonly REPO_REF="${PLASMA_SYSTEMTRAY_REF:-main}"
readonly PLUGIN_PATH="/usr/lib/qt6/plugins/plasma/applets/org.kde.plasma.systemtray.so"
readonly DATA_HOME="${XDG_DATA_HOME:-$HOME/.local/share}"
readonly BACKUP_ROOT="$DATA_HOME/plasma-systemtray-compact"
readonly JOBS="${JOBS:-2}"

log() { printf '\033[1;36m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

if (( EUID == 0 )); then
    die "Run this as your normal Plasma user, not as root. The script uses sudo when needed."
fi

for command_name in pacman plasmashell git cmake ninja; do
    command -v "$command_name" >/dev/null 2>&1 \
        || die "Required command not found: $command_name (Arch Linux with KDE Plasma is required)."
done

plasma_version="$(plasmashell --version | awk '{print $2}')"
[[ "$plasma_version" =~ ^6\.[0-9]+\.[0-9]+$ ]] \
    || die "Could not determine a Plasma 6 version from: $plasma_version"

script_dir=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
    script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
fi

patch_relative="patches/plasma-${plasma_version}-systemtray-compact.patch"
workdir="$(mktemp -d /tmp/plasma-systemtray.XXXXXXXX)"
trap 'rm -rf -- "$workdir"' EXIT

if [[ -n "${PLASMA_SYSTEMTRAY_SOURCE_DIR:-}" ]]; then
    source_dir="$PLASMA_SYSTEMTRAY_SOURCE_DIR"
elif [[ -n "$script_dir" && -f "$script_dir/$patch_relative" ]]; then
    source_dir="$script_dir"
else
    log "Downloading installer sources ($REPO_REF)"
    git clone --depth 1 --branch "$REPO_REF" "$REPO_URL" "$workdir/repository"
    source_dir="$workdir/repository"
fi

patch_file="$source_dir/$patch_relative"
if [[ ! -f "$patch_file" ]]; then
    warn "This repository currently ships patches for these Plasma versions:"
    find "$source_dir/patches" -maxdepth 1 -name 'plasma-*-systemtray-compact.patch' \
        -printf '  %f\n' 2>/dev/null | sed -E 's/plasma-([^-]+)-.*/  \1/' || true
    die "No patch is available for Plasma $plasma_version. No system files were changed."
fi

log "Checking administrator access"
sudo -v

if [[ "${PLASMA_SYSTEMTRAY_SKIP_DEPS:-0}" != 1 ]]; then
    log "Installing build dependencies with pacman"
    sudo pacman -S --needed --noconfirm \
        base-devel git cmake ninja extra-cmake-modules intltool wayland-protocols \
        qt6-declarative qt6-5compat qt6-wayland qcoro accountsservice \
        kirigami kirigami-addons kwayland kstatusnotifieritem \
        plasma-activities plasma-activities-stats libplasma libksysguard libkscreen \
        layer-shell-qt plasma5support kdeclarative \
        kconfigwidgets kcoreaddons kiconthemes kwidgetsaddons kjobwidgets \
        kpackage kservice kglobalaccel kcrash kdbusaddons kauth karchive kio
else
    log "Skipping dependency installation (PLASMA_SYSTEMTRAY_SKIP_DEPS=1)"
fi

log "Downloading KDE Plasma Workspace source tag v$plasma_version"
git clone --depth 1 --branch "v$plasma_version" \
    https://invent.kde.org/plasma/plasma-workspace.git "$workdir/plasma-workspace"

log "Applying and checking the system tray patch"
git -C "$workdir/plasma-workspace" apply --check "$patch_file"
git -C "$workdir/plasma-workspace" apply "$patch_file"
git -C "$workdir/plasma-workspace" diff --check

log "Configuring the existing Plasma Workspace project"
cmake -S "$workdir/plasma-workspace" -B "$workdir/build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DBUILD_TESTING=OFF

log "Building only org.kde.plasma.systemtray (JOBS=$JOBS)"
cmake --build "$workdir/build" --target org.kde.plasma.systemtray -j"$JOBS"
built_plugin="$workdir/build/bin/plasma/applets/org.kde.plasma.systemtray.so"
[[ -s "$built_plugin" ]] || die "The build completed without producing $built_plugin"

backup_dir="$BACKUP_ROOT/backups/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$backup_dir"
cp -a "$PLUGIN_PATH" "$backup_dir/org.kde.plasma.systemtray.so.previous"
cp -a "$built_plugin" "$backup_dir/org.kde.plasma.systemtray.so.patched"
cp -a "$patch_file" "$backup_dir/"
if [[ -f "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" ]]; then
    cp -a "$HOME/.config/plasma-org.kde.plasma.desktop-appletsrc" \
        "$backup_dir/plasma-org.kde.plasma.desktop-appletsrc.before"
fi
sha256sum "$backup_dir"/*.so.* > "$backup_dir/SHA256SUMS"

log "Installing the patched plugin atomically (backup: $backup_dir)"
sudo -v
sudo install -m 0755 "$built_plugin" "$PLUGIN_PATH.plasma-systemtray-new"
sudo mv "$PLUGIN_PATH.plasma-systemtray-new" "$PLUGIN_PATH"

restore_after_failure() {
    warn "Restoring the previous plugin because plasmashell did not restart cleanly"
    sudo install -m 0755 "$backup_dir/org.kde.plasma.systemtray.so.previous" \
        "$PLUGIN_PATH.plasma-systemtray-rollback" || true
    sudo mv "$PLUGIN_PATH.plasma-systemtray-rollback" "$PLUGIN_PATH" || true
    systemctl --user restart plasma-plasmashell.service || true
}

if [[ "${PLASMA_SYSTEMTRAY_NO_RESTART:-0}" == 1 ]]; then
    warn "Restart skipped. Run: systemctl --user restart plasma-plasmashell.service"
else
    log "Restarting plasmashell (applications and KWin stay running)"
    if ! systemctl --user restart plasma-plasmashell.service; then
        restore_after_failure
        die "plasmashell restart failed; the previous plugin was restored."
    fi
    sleep 3
    if ! systemctl --user is-active --quiet plasma-plasmashell.service; then
        restore_after_failure
        die "plasmashell is not active; the previous plugin was restored."
    fi
fi

cat > "$BACKUP_ROOT/installed.conf" <<EOF
repository=$REPO_URL
reference=$REPO_REF
plasma_version=$plasma_version
backup_dir=$backup_dir
installed_at=$(date --iso-8601=seconds)
EOF

printf '\n\033[1;32mInstallation complete.\033[0m\n'
printf 'Backup: %s\n' "$backup_dir"
printf 'Open:   click the system tray, or press the keyboard shortcut of the applet\n'
printf 'Remove: curl -fsSL https://raw.githubusercontent.com/nizar2004/plasma-systemtray-compact/main/uninstall.sh | bash\n'
