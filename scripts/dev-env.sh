# Sourced, not run: the Clair Dev instance of this checkout. The main checkout is "Clair Dev"; each
# other git worktree gets its own "Clair Dev (<folder>)" data dir, socket and daemon, so several
# worktrees can `make dev` side by side. `source scripts/dev-env.sh` before `clair …` to reach it.
# Dev must never touch Stable's workspace/socket/update state (ADR-0008); `clair` needs the same CLAIR_CHANNEL.
export CLAIR_CHANNEL=dev
clair_dev_root="$(git rev-parse --show-toplevel)" # bash and zsh alike; source it from inside the checkout
if [[ -d "$clair_dev_root/.git" ]]; then # a worktree has a .git file, the main checkout a directory
    export CLAIR_DEV_NAME="Clair Dev"
    export CLAIR_REMOTE_PORT=47612 # N11: same loopback remote port the app would pass
else
    export CLAIR_DEV_NAME="Clair Dev ($(basename "$clair_dev_root"))"
    export CLAIR_REMOTE_PORT=0 # no mobile listener: one port for the main checkout's daemon only
fi
# ponytail: sockets live here and sun_path caps at ~104 bytes; keep worktree folder names short.
export CLAIR_DATA_DIR="$HOME/Library/Application Support/$CLAIR_DEV_NAME"
