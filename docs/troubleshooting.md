# Troubleshooting

**`workspace` always lands in the fallback layout** — Read `$TMPDIR/workspace-restore.log`.
Run `~/.tmux/plugins/tmux-persist/scripts/restore.sh <session>` from *inside* tmux. Check
`WORKSPACE_STATE_DIR` matches `@persist-dir`.

**Snapshots stop updating** — `tail ~/.local/share/tmux/safe-save.log`. `SKIP` means the live
session has too few panes versus the snapshot (lower `WORKSPACE_MIN_HEALTHY` or
`WORKSPACE_TOLERANCE`, or restore first). `ROLLBACK` means a save produced a broken snapshot.

**Recover manually** — the golden copy is a tarball; the `*_last.safe` file next to the
snapshots is the one `workspace` copied before the last restore.

**Claude panes restore with `--continue`/bare `claude`** — verify the hook is in
`~/.claude/settings.json`, that `ls ~/.local/state/tmux-assistant-resurrect` shows
`claude-<pid>.json` files, and that `@persist-save-command-strategy 'claude-aware'` is set.

**macOS: a background tool loses file access** — processes started by launchd don't inherit
the terminal's Full Disk Access. Start them from a `hooks.d/*.sh` script so they run under
the tmux server started from your terminal.

**Autosave job not running** — macOS: `launchctl print gui/$(id -u)/local.tmux-workspace.autosave`.
Linux: `systemctl --user list-timers | grep tmux-workspace`.
