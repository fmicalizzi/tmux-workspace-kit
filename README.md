# tmux-workspace-kit

A small, generic kit for a **persistent tmux workspace** that survives reboots —
including long-running AI coding agents (Claude Code, Codex, OpenCode, …).

- One command, `workspace`, attaches to your session or restores it from the last snapshot.
- Guarded autosave that can never overwrite a good snapshot with a broken one.
- Optional: each Claude Code pane resumes **its own** conversation, even when several
  panes share a directory.
- Works on macOS and Linux. No company- or machine-specific values.

## Install

```bash
git clone https://github.com/<you>/tmux-workspace-kit.git ~/tmux-workspace-kit
~/tmux-workspace-kit/install.sh              # scripts, tmux.conf, TPM + plugins
~/tmux-workspace-kit/install.sh --yes        # same, without prompting before replacing ~/.tmux.conf
~/tmux-workspace-kit/install.sh --autosave   # + 15-min autosave (launchd / systemd)
~/tmux-workspace-kit/install.sh --claude     # + Claude resume strategy
```

Needs `tmux` ≥ 3.2 (`extended-keys-format` only on ≥ 3.5), `git`, `python3` (only for
the Claude pieces). Existing `~/.tmux.conf` is backed up first (the installer asks
for confirmation unless you pass `--yes`). Make sure `~/.local/bin` is on your `PATH`.

## Use

```bash
workspace          # attach, or restore the last snapshot and attach
```

Configuration is optional: copy `config/workspace.env.example` to
`~/.config/tmux-workspace/workspace.env` (session name, thresholds, …).
Executable `*.sh` files in `~/.config/tmux-workspace/hooks.d/` run before attaching —
handy for starting background sessions.

Machine-specific tmux settings (your own prefix, `pane-base-index`, status bar, shell
path, …) go in `~/.tmux.local.conf`. It is loaded last, so it overrides the kit, and it
survives reinstalls and updates of `tmux.conf`. The file is optional.

## Claude Code resume (optional)

1. `./install.sh --claude`
2. Uncomment `@persist-save-command-strategy 'claude-aware'` in `tmux.conf`.
3. Merge `config/claude-settings.snippet.json` into `~/.claude/settings.json`.

Read [docs/usage.md](docs/usage.md) for daily shortcuts, backups and recovery,
[docs/terminal-colors-clipboard.md](docs/terminal-colors-clipboard.md) for 24-bit
color and clipboard over SSH, [docs/best-practices.md](docs/best-practices.md) for the
reasoning behind each piece, and [docs/troubleshooting.md](docs/troubleshooting.md)
when something misbehaves.

## Layout

| Path | Purpose |
|---|---|
| `tmux.conf` | Basics, bindings, plugins, guarded-save hooks |
| `bin/workspace` | Attach-or-restore entry point |
| `bin/tmux-safe-save` | Guarded save wrapper (anti-regression, rollback, golden copy) |
| `bin/claude-session-track` | Claude `SessionStart` hook (records session id per PID) |
| `bin/tmux-persist-claude-strategy` | Save strategy that emits `claude --resume <id>` |
| `contrib/` | launchd plist template, systemd units |
| `contrib/resurrect/` | Guarded save wrapper for tmux-resurrect + tmux-continuum |

Built on [TPM](https://github.com/tmux-plugins/tpm) and
[tmux-persist](https://github.com/hyoretsu/tmux-persist). MIT licensed.
