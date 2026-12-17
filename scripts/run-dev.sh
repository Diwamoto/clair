#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
package_path="$repo_root"
bin_dir="$package_path/.build/arm64-apple-macosx/debug"

# Each checkout (main or git worktree) is its own Clair Dev instance: data dir, sockets, daemon.
source "$repo_root/scripts/dev-env.sh" # resolves the checkout from the cwd, which make puts at the repo root
dev_dir="$CLAIR_DATA_DIR"

daemon_pid=""
app_pid=""
owner_file=""

# One `make dev` per checkout: a second one would rebuild and relaunch the same bundle under the first.
# The noclobber write is atomic, so two racing starts cannot both win; a crashed owner's file is stale.
mkdir -p "$dev_dir"
for _ in 1 2; do
    if (set -C; echo $$ >"$dev_dir/dev.pid") 2>/dev/null; then owner_file="$dev_dir/dev.pid"; break; fi
    owner="$(cat "$dev_dir/dev.pid" 2>/dev/null || true)"
    if [[ -n "$owner" ]] && kill -0 "$owner" 2>/dev/null; then
        printf 'dev: %s is already running for this checkout (make dev pid %s); it hot-reloads, so reuse it\n' "$CLAIR_DEV_NAME" "$owner"
        exit 0
    fi
    rm -f "$dev_dir/dev.pid"
done
[[ -n "$owner_file" ]] || { printf 'dev: cannot claim %s/dev.pid\n' "$dev_dir"; exit 1; }

daemon_up() { "$bin_dir/clair" daemon status --directory "$dev_dir" >/dev/null 2>&1; }

# Starts a daemon unless one answers. Two sessions racing is harmless: the daemon's lock admits one.
ensure_daemon() {
    daemon_up && return 0
    [[ -n "$daemon_pid" ]] && kill -0 "$daemon_pid" 2>/dev/null && return 0 # ours, still starting
    printf 'dev: starting ClairDaemon (log: %s)...\n' "$daemon_log"
    # bash 3.2 (macOS) treats an empty array as unbound under `set -u`, hence the ${arr[@]+...} guard.
    "$bin_dir/ClairDaemon" ${daemon_args[@]+"${daemon_args[@]}"} >>"$daemon_log" 2>&1 &
    daemon_pid=$!
}

stop_all() {
    trap - INT TERM
    printf '\ndev: stopping Clair...\n'
    if [[ -n "$app_pid" ]] && kill -0 "$app_pid" 2>/dev/null; then
        kill -TERM "$app_pid" 2>/dev/null || true
        wait "$app_pid" 2>/dev/null || true
    fi
    "$bin_dir/clair" daemon stop --directory "$dev_dir" >/dev/null 2>&1 || true
    [[ -n "$daemon_pid" ]] && wait "$daemon_pid" 2>/dev/null || true
    printf 'dev: stopped\n'
    exit 0
}
trap stop_all INT TERM

printf 'dev: building %s (daemon + macOS app, data: %s)...\n' "$CLAIR_DEV_NAME" "$dev_dir"
swift build --package-path "$package_path" --product ClairDaemon
swift build --package-path "$package_path" --product clair
swift build --package-path "$package_path" --product ClairMacApp

# The GUI's terminals are daemon-owned shells reached through `clair attach`; both live next to the app.
export CLAIR_BIN_DIR="$bin_dir"
daemon_log="$dev_dir/dev-daemon.log"
# Tells the app not to stop the daemon on quit; this script owns its lifecycle.
export CLAIR_DEV_SUPERVISED=1
restart_pid_file="$(mktemp)"
export CLAIR_DEV_RESTART_PID_FILE="$restart_pid_file"
trap 'rm -f "$restart_pid_file" "$owner_file"' EXIT

# N11: same loopback remote port the app would pass (ClairDaemonLauncher.ensureRunning).
daemon_args=(--directory "$dev_dir" --remote-port "$CLAIR_REMOTE_PORT")
[[ -n "${CLAIR_DEV_PROJECT_ROOT:-}" ]] && daemon_args+=(--project-root "$CLAIR_DEV_PROJECT_ROOT")
[[ -n "${CLAIR_DEV_OPENCODE_EXECUTABLE:-}" ]] && daemon_args+=(--opencode-executable "$CLAIR_DEV_OPENCODE_EXECUTABLE")

if daemon_up; then
    printf 'dev: reusing the running ClairDaemon (`make dev-daemon-restart` picks up daemon changes)\n'
else
    ensure_daemon
    for _ in $(seq 50); do daemon_up && break; sleep 0.1; done
fi

# A bare executable shows the generic exec icon to anything reading the bundle (AltTab, Finder), so launch
# from a minimal .app wrapper. Bundle.module still resolves through SwiftPM's debug build-path fallback.
app="$package_path/.build/dev-bundle/Clair Dev.app"
icon_src="$package_path/apps/mac/ClairMacApp/AppIconDev.icon"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
[[ -e "$app/Contents/Resources/Assets.car" && -z "$(find "$icon_src" -newer "$app/Contents/Resources/Assets.car")" ]] || "$repo_root/scripts/make-app-icon.sh" "$icon_src" "$app/Contents/Resources"
cat >"$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>ClairMacApp</string>
  <key>CFBundleIdentifier</key><string>com.diwamoto.clair.dev</string>
  <key>CFBundleName</key><string>$CLAIR_DEV_NAME</string>
  <key>CFBundleIconFile</key><string>AppIconDev</string>
  <key>CFBundleIconName</key><string>AppIconDev</string>
  <key>CFBundleDocumentTypes</key>
  <array><dict>
    <key>CFBundleTypeName</key><string>Text</string>
    <key>CFBundleTypeRole</key><string>Editor</string>
    <key>LSHandlerRank</key><string>Alternate</string>
    <key>LSItemContentTypes</key><array><string>public.text</string><string>public.data</string><string>public.folder</string></array>
  </dict></array>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
PLIST
launch_app() {
    cp "$bin_dir/ClairMacApp" "$app/Contents/MacOS/ClairMacApp"
    # Ad-hoc signature: UNUserNotificationCenter ties its authorization/registration to the
    # bundle's code identity. An unsigned bundle has none, so requestAuthorization silently
    # fails and the app never shows up under System Settings > Notifications.
    codesign --force --sign - "$app" >/dev/null 2>&1 || printf 'dev: codesign unavailable, continuing unsigned (macOS notifications will not work)\n'
    # Stay in the background so launches/reloads don't steal focus; CLAIR_NO_ACTIVATE= make dev to opt out.
    CLAIR_NO_ACTIVATE="${CLAIR_NO_ACTIVATE-1}" "$app/Contents/MacOS/ClairMacApp" &
    app_pid=$!
}

printf 'dev: launching Clair macOS app (Ctrl-C to stop everything)...\n'
launch_app

# Hot reload: when Swift sources change, rebuild the app and relaunch it. The daemon keeps
# running (terminals survive); daemon-side changes need `make dev-daemon-restart`.
# ponytail: mtime polling (no fswatch dependency); swap for fswatch if the 1s scan gets slow.
stamp="$(mktemp)"
trap 'rm -f "$stamp" "$restart_pid_file" "$owner_file"' EXIT
watch_dirs=("$repo_root/apps" "$repo_root/packages")

# The app exiting ends the session; the daemon exiting just gets it restarted. (`wait -n` needs
# bash 4.3+; macOS ships bash 3.2, so poll instead.)
tick=0
while true; do
    if ! kill -0 "$app_pid" 2>/dev/null; then
        # An in-app restart hands off the waiting helper's PID before the old app exits.
        next_pid="$(cat "$restart_pid_file")"
        if [[ -n "$next_pid" ]] && kill -0 "$next_pid" 2>/dev/null; then
            app_pid="$next_pid"
            : > "$restart_pid_file"
            continue
        fi
        break
    fi
    sleep 1
    (( ++tick % 3 == 0 )) && ensure_daemon
    if [[ -n "$(find "${watch_dirs[@]}" -name '*.swift' -newer "$stamp" -print -quit)" ]]; then
        touch "$stamp" # before the build, so edits made mid-build trigger another round
        printf 'dev: change detected, rebuilding ClairMacApp...\n'
        if swift build --package-path "$package_path" --product ClairMacApp; then
            kill -TERM "$app_pid" 2>/dev/null || true
            wait "$app_pid" 2>/dev/null || true
            launch_app
            printf 'dev: reloaded\n'
        else
            printf 'dev: build failed; keeping the running app\n'
        fi
    fi
done
stop_all
