#!/usr/bin/env bash
# Installs the kit. Idempotent. Does NOT touch your Claude settings and does NOT
# start any background job unless asked.
#   ./install.sh                 scripts + tmux.conf + TPM/plugins
#   ./install.sh --yes           do not ask before replacing an existing ~/.tmux.conf
#   ./install.sh --autosave      also install the 15-min autosave job (launchd/systemd)
#   ./install.sh --claude        also link the Claude resume strategy into tmux-persist
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="$HOME/.local/bin"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}/tmux-workspace"
TPM="$HOME/.tmux/plugins/tpm"
AUTOSAVE=0; CLAUDE=0; YES=0
for a in "$@"; do
  case "$a" in --autosave) AUTOSAVE=1;; --claude) CLAUDE=1;; --yes) YES=1;; *) echo "unknown option: $a"; exit 2;; esac
done

command -v tmux >/dev/null || { echo "tmux not found (brew install tmux / apt install tmux)"; exit 1; }
command -v git  >/dev/null || { echo "git not found"; exit 1; }

mkdir -p "$BIN" "$CONF/hooks.d" "$HOME/.local/share/tmux"
for f in workspace tmux-safe-save claude-session-track tmux-persist-claude-strategy; do
  ln -sf "$REPO/bin/$f" "$BIN/$f"
done
[ -f "$CONF/workspace.env" ] || cp "$REPO/config/workspace.env.example" "$CONF/workspace.env"
echo "Scripts linked in $BIN (make sure it is on your PATH)"

# ~/.tmux.conf: back up anything that isn't already our link
SKIP_TMUX_CONF=0
if [ -e "$HOME/.tmux.conf" ] || [ -L "$HOME/.tmux.conf" ]; then
  if [ "$(readlink "$HOME/.tmux.conf" 2>/dev/null)" != "$REPO/tmux.conf" ]; then
    if [ "$YES" = 0 ]; then
      echo "Will back up your existing $HOME/.tmux.conf and replace it with a symlink to $REPO/tmux.conf."
      reply=""
      read -r -p "Replace ~/.tmux.conf? [s/N] " reply || true
      case "$reply" in
        s|S|y|Y) ;;
        *) echo "Keeping existing ~/.tmux.conf"; SKIP_TMUX_CONF=1;;
      esac
    fi
    if [ "$SKIP_TMUX_CONF" = 0 ]; then
      bak="$HOME/.tmux.conf.bak-$(date +%Y%m%d-%H%M%S)"; mv "$HOME/.tmux.conf" "$bak"
      echo "Backed up existing config: $bak"
    fi
  fi
fi
if [ "$SKIP_TMUX_CONF" = 0 ]; then
  ln -sf "$REPO/tmux.conf" "$HOME/.tmux.conf"
fi

[ -d "$TPM" ] || git clone --depth 1 https://github.com/tmux-plugins/tpm "$TPM"
"$TPM/bin/install_plugins"

if [ "$CLAUDE" = 1 ]; then
  d="$HOME/.tmux/plugins/tmux-persist/save_command_strategies"
  if [ -d "$d" ]; then
    ln -sf "$REPO/bin/claude-aware.sh" "$d/claude-aware.sh"
    echo "Linked claude-aware strategy. Uncomment '@persist-save-command-strategy' in tmux.conf"
    echo "and add the hook from config/claude-settings.snippet.json to ~/.claude/settings.json"
  else
    echo "tmux-persist not installed yet; re-run with --claude after prefix + I"
  fi
fi

if [ "$AUTOSAVE" = 1 ]; then
  case "$(uname -s)" in
    Darwin)
      p="$HOME/Library/LaunchAgents/local.tmux-workspace.autosave.plist"
      mkdir -p "$(dirname "$p")"
      sed -e "s|__HOME__|$HOME|g" -e "s|__TMUX_BIN__|$(command -v tmux)|g" \
        "$REPO/contrib/launchd/tmux-persist-save.plist.template" > "$p"
      launchctl bootout "gui/$(id -u)" "$p" 2>/dev/null || true
      launchctl bootstrap "gui/$(id -u)" "$p"
      echo "launchd autosave installed: $p";;
    Linux)
      u="$HOME/.config/systemd/user"; mkdir -p "$u"
      cp "$REPO"/contrib/systemd/tmux-workspace-autosave.* "$u/"
      systemctl --user daemon-reload
      systemctl --user enable --now tmux-workspace-autosave.timer
      echo "systemd user timer installed";;
    *) echo "autosave: unsupported OS, skipping";;
  esac
fi

[ "$SKIP_TMUX_CONF" = 0 ] && tmux info >/dev/null 2>&1 && tmux source-file "$HOME/.tmux.conf" && echo "Reloaded running tmux server."
echo "Done. Start with: workspace"
