# Plasma System Tray Compact Grid

A compact, icon-only **Status & Notifications** popup for KDE Plasma 6's existing **System Tray** applet on Arch Linux.

This is a patch to KDE's own `org.kde.plasma.systemtray` applet — **not** a new plasmoid, not a replacement dock, and not a new panel. It only changes how the existing popup is drawn.

![Compact system tray popup](assets/popup-preview.png)

## What you get

* **Icon-only grid** — four columns of icons, no wide two-column text rows.
* **Per-icon hover frame** — every entry draws its own small rounded frame around *its own* icon. Hovering one icon never highlights the whole cell or the whole panel.
* **Fixed popup size** — the popup cannot be resized by dragging its corners. Its height follows the number of icon rows, so it stays compact and never leaves empty space.
* **Tooltips still work** — hovering an entry shows the app/service name and status in the native KDE tooltip.
* **Slim header** — "Status & Notifications" with the configure, actions and pin controls.
* **Live footer** — battery and power profile, for example `Fully Charged • Performance mode`.

## One-command installation

```bash
curl -fsSL https://raw.githubusercontent.com/nizar2004/plasma-systemtray-compact/main/install.sh | bash
```

The installer:

1. Detects the running Plasma version.
2. Installs the required Arch build packages.
3. Downloads the matching official KDE source tag.
4. Applies the patch and builds **only** `org.kde.plasma.systemtray`.
5. Backs up the current plugin and the panel configuration.
6. Atomically installs the patched plugin.
7. Restarts `plasmashell`, leaving KWin and your applications running.
8. Restores the previous plugin automatically if `plasmashell` cannot restart.

**Currently supported source version: Plasma 6.8.4.** The installer refuses unsupported versions without changing system files. Do not install the 6.8.4 binary over another Plasma release.

To inspect the script before running it:

```bash
curl -fsSL https://raw.githubusercontent.com/nizar2004/plasma-systemtray-compact/main/install.sh | less
```

### Installer options

| Variable | Effect |
| --- | --- |
| `PLASMA_SYSTEMTRAY_REF` | Branch or tag to install from (default `main`). |
| `PLASMA_SYSTEMTRAY_SKIP_DEPS=1` | Do not touch pacman, assume the build dependencies are present. |
| `PLASMA_SYSTEMTRAY_NO_RESTART=1` | Do not restart `plasmashell` at the end. |
| `PLASMA_SYSTEMTRAY_SOURCE_DIR` | Use a local checkout that contains `patches/` instead of cloning. |
| `JOBS` | Parallel build jobs (default `2`). |

## One-command removal

```bash
curl -fsSL https://raw.githubusercontent.com/nizar2004/plasma-systemtray-compact/main/uninstall.sh | bash
```

This reinstalls Arch's `plasma-workspace` package, which puts the stock system tray plugin back, and restarts `plasmashell`.

## Manual rollback

Every installation keeps a backup of the previous plugin:

```bash
backup="$HOME/.local/share/plasma-systemtray-compact/backups/<timestamp>"

sudo install -m 0755 "$backup/org.kde.plasma.systemtray.so.previous" \
    /usr/lib/qt6/plugins/plasma/applets/org.kde.plasma.systemtray.so

systemctl --user restart plasma-plasmashell.service
```

## What is changed

Only QML files inside KDE's `org.kde.plasma.systemtray` applet:

| File | Change |
| --- | --- |
| `qml/AbstractItem.qml` | Icon-only entries, per-icon hover frame, tooltip text for the grid. |
| `qml/HiddenItemsView.qml` | Four-column grid, row-height driven layout, no view-wide highlight. |
| `qml/ExpandedRepresentation.qml` | Fixed compact popup size, slim header, live battery/profile footer. |
| `qml/StatusNotifierItem.qml` | Tooltip text for status notifier entries. |
| `qml/BackgroundAppItem.qml` | Tooltip text for background applications. |
| `qml/PlasmoidItem.qml` | Tooltip text for plasmoid entries. |

No C++ code, no database, no new package, no panel replacement.

## Requirements

* Arch Linux (or another distribution with the same package names)
* KDE Plasma 6.8.4
* `curl`, `git`, `cmake`, `ninja`, `base-devel`

## Notes

* The popup size is intentionally not user-resizable. If you want a different width, change `compactWidth` in `qml/ExpandedRepresentation.qml` and rebuild.
* The patch is kept per Plasma release. When Plasma updates, remove the old applet with the uninstall command, then install the version matching the new Plasma release.

## License

GPL-3.0-or-later, the same license as KDE Plasma.
