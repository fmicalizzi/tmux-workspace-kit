# Best practices for a persistent tmux workspace

Each item is a failure mode that actually bites, and what this kit does about it.

## 1. Never let autosave overwrite a good snapshot with a bad one
Hooks that call the plugin's `save.sh` directly will happily save whatever is alive.
After a rough boot your session may be a 4-window fallback; the next detach then
replaces your 30-pane snapshot. `tmux-safe-save` skips the save when the live session
has fewer panes than the snapshot (minus a tolerance), validates the result, rolls
back a broken one, and keeps a *golden* copy outside the plugin directory. These
guards only apply in the restore window (the first `WORKSPACE_GUARD_SECS`, 30 min,
after the server starts): later, closing windows is legitimate and must be saved,
or the guard would block every save from then on.
Register it **after** `run tpm` so it replaces the plugin's own hooks.

The same protection is available for tmux-resurrect + tmux-continuum through
`contrib/resurrect/tmux-resurrect-safe-save`, a wrapper around resurrect's `save.sh`
that skips regressive saves, rolls back broken snapshots and keeps a golden copy
(see `contrib/resurrect/README.md` for the one-line continuum option).

## 2. Restore from inside tmux
`restore.sh` finds the server via `$TMUX`. From the first terminal after a reboot
`$TMUX` is empty, every call fails with "no server running" and you silently land in
a fallback layout. `workspace` starts a throwaway bootstrap session and runs the
restore there.

## 3. Don't start 20 agents on a loaded boot
Right after login the load average is high; launching many agents at once makes it
worse. `workspace` waits (with visible progress, so you don't Ctrl-C it) until load
drops below a threshold, then restores with retries and waits for the pane count to
stabilize.

## 4. Make restore explicit
`@persist-auto-restore 'off'` plus `workspace` avoids races between a plugin that
restores on server start and whatever creates your session.

## 5. Save on a schedule, from inside the server
Detach/close hooks alone give snapshots as old as your last detach. A 15-minute timer
helps — but run it through `tmux run-shell` so capture happens in the server's
context. From launchd/systemd directly, `save.sh` can capture zero panes.

## 6. Resume AI agents by exact id, not "the latest in this folder"
`claude --continue` resumes the most recent conversation in the directory; two panes in
the same folder then restore into the same conversation. The `SessionStart` hook records
`session_id` per process, and the save strategy emits `claude --resume <id>`.
(Respect explicit `--resume` flags; fall back to the original command if no record exists.)

## 7. Give restored panes a working SSH agent
macOS/Linux agent sockets change per login, so panes created before that point hold a
dead `SSH_AUTH_SOCK`. Point everything at a stable symlink maintained by your shell rc
(see the commented block in `tmux.conf`).

## 8. Keep machine-specific things out of the repo
Per-machine values live in `~/.config/tmux-workspace/workspace.env`; side jobs go in
`hooks.d/`. Nothing in this repo should contain a username, hostname, token or
absolute home path.
