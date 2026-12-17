# Clair Agent Notes

This file is read by AI agents working on the Clair repository.

## Sources of truth

- **Spec**: [`docs/clair-spec.md`](docs/clair-spec.md) — the single spec. Product
  purpose, principles, architecture, editor/review/terminal/workspace contracts,
  invariants, definition of done. Nothing else overrides it.
- **Work**: the owner asks for each change directly or through a GitHub issue.
  Implement it with the `clair-task` skill, which holds the implementation
  guidelines. There is no local task queue: `docs/clair-tasks.md` is a frozen
  record (retired 2026-09-27) — do not edit it or recreate a queue or board.

ccedit (Clair v1) was retired on 2026-09-21. Restore it from the archive tag if
ever needed; do not reintroduce its code paths. `v2` is a migration-era word
with no product meaning — task `B04` removes it from the code, so do not add new
`v2`-named symbols or files.

## Layout

One SwiftPM package at the repo root (`Package.swift`):

- `apps/mac`, `apps/mobile`, `apps/daemon`, `apps/cli` — each program's entry
  point plus its app-only library (`ClairAppKit`, `ClairMobileKit`,
  `ClairDaemonKit`, …). The iOS Xcode wrapper is `apps/mobile/ClairMobile.xcodeproj`.
- `packages/` — libraries shared across apps (editor, terminal, Ghostty,
  workspace, transport, …), plus the git-ignored `packages/Vendor/ghostty`.
- `tests/` — all Swift test targets.

## Dev-environment lifecycle

Clair has several long-running development environments. Starting duplicates
wastes resources, clutters the Dock, and can cause port conflicts. Reuse an
existing environment when one is already running.

- **macOS app**: `make dev` builds and launches the app (Ctrl-C to stop). Each checkout is its
  own instance: the main checkout is `Clair Dev`, every git worktree gets `Clair Dev (<folder>)`
  with its own data dir, sockets and daemon, so worktrees run side by side. A second `make dev`
  in the same checkout exits and leaves the running one (it hot-reloads). To drive a worktree's
  instance with `clair …`, `source scripts/dev-env.sh` inside that worktree first.
- **iOS app**: `make dev-ios` launches it in a Simulator.
- **Swift tests**: `make test` for the fast core/app unit tests,
  `make test-integration` for the slow real-subprocess/PTY/daemon tests.
- **Docs site**: lives in `docs-site`. Use `scripts/dev-server.sh` to start or
  reuse its local dev server (default port `5173`). Do not run `npm run dev`
  directly unless you are certain no server is already listening.

When you start a long-running environment, track it and stop it at the end of
the task unless the user explicitly asks to keep it running. Do not leave orphan
Node, Vite, Wrangler, or app processes behind.

## Verification

Prefer narrow, fast checks (`make test`, a single test filter, unit tests)
during development. Run broader suites (`make foundation`, `make lint`) only
when finishing a slice or before committing. Do not repeatedly launch the full
app or simulator for every small change.

After a local build or test run passes and the servers/apps you started are
stopped, run `make clean` to delete the build output (`.build`). It refuses
while a running process (another session's app, daemon, test, or build) still
uses the output; leave it then. Keep `.cache/ghostty` — it is a fetch cache,
not build output.
