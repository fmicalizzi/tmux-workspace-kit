#!/usr/bin/env bash
# Shim for tmux-persist's save_command_strategies/ directory. install.sh links it
# there; the real logic lives in ~/.local/bin so plugin updates don't erase it.
exec "$HOME/.local/bin/tmux-persist-claude-strategy" "$@"
