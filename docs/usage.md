# Daily usage

A short guide to the kit's shortcuts, the `workspace` command, where snapshots
and logs live, and how to recover when a restore or a save goes wrong.

## Prefix and shortcuts

The prefix is tmux's default **Ctrl-b**. The kit adds:

| Keys | Action |
|---|---|
| `prefix` + `\|` | Split pane left/right (keeps current directory) |
| `prefix` + `-` | Split pane top/bottom (keeps current directory) |
| `prefix` + `c` | New window (keeps current directory) |
| `prefix` + `r` | Reload `~/.tmux.conf` |
| `prefix` + `[` | Enter copy mode (vi keys: `v` select, `y` copy and exit) |
| Mouse drag / double-click / triple-click | Select and copy (released drag copies; double = word, triple = line) |
| `Shift` + drag | Bypass tmux, use the terminal's native selection (works across panes) |
| `prefix` + `P` | Paste the tmux buffer (bracketed paste; lowercase `p` = previous window) |

Mouse mode is on. Standard tmux keys still work as usual (for example
`prefix + d` detaches, `prefix + z` zooms a pane, `prefix + arrows` moves
between panes). Clipboard details and terminal permissions are in
[terminal-colors-clipboard.md](terminal-colors-clipboard.md).

## `workspace`

`workspace` attaches to your session if it is already running. Otherwise it:

1. waits briefly for boot load to settle (with progress on screen),
2. restores the last snapshot from inside a throwaway bootstrap session, with
   retries and a wait for the pane count to stabilize,
3. attaches, or falls back to a minimal layout if restore failed.

Configuration is optional: copy `config/workspace.env.example` to
`~/.config/tmux-workspace/workspace.env` to change the session name, snapshot
directory, thresholds, etc. Executable `*.sh` files in
`~/.config/tmux-workspace/hooks.d/` run just before attaching.

## What happens on restart

The tmux server does not survive a reboot; the snapshots do. While the server
runs, `tmux-safe-save` runs on client detach and session close (and on the
optional 15-minute timer installed with `./install.sh --autosave`). It refuses
to overwrite a healthy snapshot with a sharply smaller one, rolls back a broken
save, and refreshes a golden copy when the snapshot is healthy. After reboot,
run `workspace` to restore and reattach.

## Backups and logs

| Path (default) | Contents |
|---|---|
| `~/.local/share/tmux/resurrect/<session>_last` | Latest tmux-persist snapshot (`WORKSPACE_STATE_DIR`) |
| `~/.local/share/tmux/resurrect/<session>_last.safe` | Copy of the previous snapshot made by `workspace` before restoring |
| `~/.local/share/tmux/workspace-golden.tgz` | Golden tarball refreshed from healthy snapshots (`WORKSPACE_GOLDEN`) |
| `~/.local/share/tmux/safe-save.log` | Guarded-save log: `OK`, `SKIP`, `ROLLBACK`, `WARN` |
| `${TMPDIR:-/tmp}/workspace-restore.log` | Output of the last restore attempt |
| `~/.config/tmux-workspace/workspace.env` | Per-machine settings |
| `~/.tmux.conf.bak-<timestamp>` | Backup created by `install.sh` when replacing an existing `~/.tmux.conf` |

If you use the tmux-resurrect wrapper in `contrib/resurrect/`, its log is
`~/.local/share/tmux/resurrect-safe-save.log` and its golden copy is
`~/.local/share/tmux/resurrect-golden.txt`.

## How to recover

- **A save was skipped (`SKIP` in `safe-save.log`):** during the restore window
  (first `WORKSPACE_GUARD_SECS` after the server started), the live session has
  fewer panes than the stored snapshot minus `WORKSPACE_TOLERANCE`. Restore the
  session or close panes intentionally; only lower `WORKSPACE_MIN_HEALTHY` /
  `WORKSPACE_TOLERANCE` in `workspace.env` if your normal workspace is smaller.
- **A save was rolled back (`ROLLBACK`):** the new snapshot was empty or had
  dropped too sharply from a healthy previous one. `last` points to the previous
  target again and the broken file was deleted.
- **`workspace` fell back to the minimal layout:** from inside tmux run
  `~/.tmux/plugins/tmux-persist/scripts/restore.sh <session>` so `$TMUX` is set,
  then inspect the restore log and the snapshot directories above.
- **The last snapshot is damaged:** `workspace` keeps `<session>_last.safe`
  before a restore; the golden tarball
  `~/.local/share/tmux/workspace-golden.tgz` is a copy of the last healthy
  snapshot. Put a good copy back in place (keep a backup of the broken one
  first) or extract the tarball with `tar tzf` to inspect it, then restore from
  inside tmux. See [troubleshooting.md](troubleshooting.md) for more.
- **Autosave timer:** macOS
  `launchctl print gui/$(id -u)/local.tmux-workspace.autosave`; Linux
  `systemctl --user list-timers | grep tmux-workspace`.
