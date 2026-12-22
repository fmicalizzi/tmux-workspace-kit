# Guarded saves for tmux-resurrect + tmux-continuum

`tmux-resurrect-safe-save` is a wrapper around tmux-resurrect's `scripts/save.sh`
with the same protections `bin/tmux-safe-save` gives to tmux-persist:

- **Anti-regression:** if the last snapshot (`last` in `@resurrect-dir`) has more
  than `WORKSPACE_MIN_HEALTHY` (8) panes and the live server
  (`tmux list-panes -a | wc -l`) has fewer than snapshot − `WORKSPACE_TOLERANCE`
  (2), the save is skipped and `SKIP` is logged.
- **Post-save validation:** if the new snapshot has at least `MIN_HEALTHY` panes,
  a copy of the real file is written to
  `WORKSPACE_GOLDEN_RESURRECT` (default `~/.local/share/tmux/resurrect-golden.txt`).
  If the new snapshot has 0 panes, or the previous one had more than
  `MIN_HEALTHY` panes and the new one regressed by more than `WORKSPACE_TOLERANCE`,
  `last` is pointed back to the previous target, the broken file is deleted and
  `ROLLBACK` is logged. Legitimately small snapshots (e.g. 3 panes) are kept as
  they are, without refreshing the golden copy.
- Log: `~/.local/share/tmux/resurrect-safe-save.log`.

It reads `~/.config/tmux-workspace/workspace.env` if present. `RESURRECT_DIR`
overrides the tmux option `@resurrect-dir` (which defaults to
`~/.tmux/resurrect`), `RESURRECT_SAVE` overrides the real `save.sh` path, and
`TMUX_CMD` overrides the tmux binary/args (default `tmux`). No user-specific
paths or hostnames are baked in.

## Connecting tmux-continuum

Link the wrapper somewhere on `PATH`:

```bash
ln -sf <repo>/contrib/resurrect/tmux-resurrect-safe-save ~/.local/bin/
```

Then tell tmux-continuum to use it, **after** `run '~/.tmux/plugins/tpm/tpm'`:

```tmux
set -g @resurrect-save-script-path "$HOME/.local/bin/tmux-resurrect-safe-save"
```

Because the wrapper calls the real `save.sh` with your arguments, resurrect's
own hooks such as `@resurrect-hook-post-save-all` still run as usual.
