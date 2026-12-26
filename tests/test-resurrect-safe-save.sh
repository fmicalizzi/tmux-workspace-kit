#!/usr/bin/env bash
# Offline test for contrib/resurrect/tmux-resurrect-safe-save.
# Uses only temp directories and a throwaway tmux server (-L kitprueba).
set -u

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SCRIPT="$REPO/contrib/resurrect/tmux-resurrect-safe-save"
SOCK=kitprueba

TMP="$(mktemp -d)"
trap 'tmux -L "$SOCK" kill-server 2>/dev/null; rm -rf "$TMP"' EXIT

export HOME="$TMP/home"
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_DATA_HOME="$HOME/.local/share"
mkdir -p "$HOME" "$TMP/resurrect"
export RESURRECT_DIR="$TMP/resurrect"
export WORKSPACE_GOLDEN_RESURRECT="$TMP/golden.txt"
export TMUX_CMD="tmux -L $SOCK"
LOG="$XDG_DATA_HOME/tmux/resurrect-safe-save.log"

# Fake save.sh: writes FAKE_PANES "pane<TAB>..." lines to a new snapshot and
# repoints `last` (relative symlink), like tmux-resurrect does.
FAKE_SAVE="$TMP/fake-save.sh"
cat > "$FAKE_SAVE" <<'EOF'
#!/usr/bin/env bash
set -eu
dir="${RESURRECT_DIR:?}"
n="${FAKE_PANES:?}"
name="tmux_resurrect_$(date +%s%N)-$$.txt"
: > "$dir/$name"
i=1
while [ "$i" -le "$n" ]; do
  printf 'pane\t0:0.%s\n' "$i" >> "$dir/$name"
  i=$((i + 1))
done
ln -sfn "$name" "$dir/last"
EOF
chmod +x "$FAKE_SAVE"
export RESURRECT_SAVE="$FAKE_SAVE"

fail=0
ok() { echo "OK: $1"; }
ko() { echo "FALLO: $1"; fail=1; }

# Start a throwaway server once and keep the `live` session alive.
tmux -L "$SOCK" kill-server 2>/dev/null || true
sleep 0.2
tmux -L "$SOCK" new-session -d -s live -x 80 -y 24
# Wrong @resurrect-dir: RESURRECT_DIR must win.
tmux -L "$SOCK" set-option -g @resurrect-dir "$TMP/wrong-dir"

start_session() {
  local want="$1" cur pane
  cur=$(tmux -L "$SOCK" list-panes -a | wc -l | tr -d ' ')
  while [ "$cur" -lt "$want" ]; do
    tmux -L "$SOCK" new-window -t live -d
    cur=$((cur + 1))
  done
  while [ "$cur" -gt "$want" ]; do
    pane=$(tmux -L "$SOCK" list-panes -a -F '#{pane_id}' | tail -n 1)
    tmux -L "$SOCK" kill-pane -t "$pane"
    cur=$((cur - 1))
  done
}

seed_snapshot() {
  local panes="$1" name="tmux_resurrect_seed_$RANDOM.txt" i=1
  : > "$RESURRECT_DIR/$name"
  while [ "$i" -le "$panes" ]; do
    printf 'pane\t0:0.%s\n' "$i" >> "$RESURRECT_DIR/$name"
    i=$((i + 1))
  done
  ln -sfn "$name" "$RESURRECT_DIR/last"
}

count_panes() { grep -c "^pane$(printf '\t')" "$1" 2>/dev/null || true; }

# (a) healthy save -> golden updated
rm -f "$LOG" "$WORKSPACE_GOLDEN_RESURRECT"
start_session 3
FAKE_PANES=8 "$SCRIPT" quiet all
if [ -f "$WORKSPACE_GOLDEN_RESURRECT" ] && [ "$(count_panes "$WORKSPACE_GOLDEN_RESURRECT")" = 8 ] && [ -L "$RESURRECT_DIR/last" ]; then
  ok "(a) healthy save refreshes golden"
else
  ko "(a) healthy save should refresh golden with 8 panes"
fi

# (b) small live session -> SKIP and last untouched
rm -f "$LOG"
start_session 2
seed_snapshot 10
before="$(readlink "$RESURRECT_DIR/last")"
FAKE_PANES=10 "$SCRIPT" quiet all
after="$(readlink "$RESURRECT_DIR/last")"
if [ "$before" = "$after" ] && [ "$(count_panes "$RESURRECT_DIR/$after")" = 10 ] && grep -q ' SKIP' "$LOG" 2>/dev/null; then
  ok "(b) small live session skips save"
else
  ko "(b) small live session should SKIP and leave last intact"
fi

# (c) broken save -> ROLLBACK and broken file removed
c_ok=1
# c1: save produces 0 panes
rm -f "$LOG"
start_session 3
seed_snapshot 4
prev="$(readlink "$RESURRECT_DIR/last")"
before_list="$(ls "$RESURRECT_DIR" | sort)"
FAKE_PANES=0 "$SCRIPT" quiet all
new_last="$(readlink "$RESURRECT_DIR/last")"
after_list="$(ls "$RESURRECT_DIR" | sort)"
{ [ "$new_last" = "$prev" ] && [ "$before_list" = "$after_list" ] && grep -q ' ROLLBACK' "$LOG" 2>/dev/null; } || c_ok=0
# c2: sharp regression from a healthy snapshot
rm -f "$LOG"
start_session 9
seed_snapshot 10
prev="$(readlink "$RESURRECT_DIR/last")"
before_list="$(ls "$RESURRECT_DIR" | sort)"
FAKE_PANES=2 "$SCRIPT" quiet all
new_last="$(readlink "$RESURRECT_DIR/last")"
after_list="$(ls "$RESURRECT_DIR" | sort)"
{ [ "$new_last" = "$prev" ] && [ "$before_list" = "$after_list" ] && grep -q ' ROLLBACK' "$LOG" 2>/dev/null; } || c_ok=0
if [ "$c_ok" = 1 ]; then
  ok "(c) broken save rolls back"
else
  ko "(c) broken save should ROLLBACK and delete the broken file"
fi

# (d) small previous snapshot (3 panes) and small new save (3 panes) -> kept
rm -f "$LOG" "$WORKSPACE_GOLDEN_RESURRECT"
start_session 3
seed_snapshot 3
prev="$(readlink "$RESURRECT_DIR/last")"
FAKE_PANES=3 "$SCRIPT" quiet all
new_last="$(readlink "$RESURRECT_DIR/last")"
if [ "$new_last" != "$prev" ] && [ -f "$RESURRECT_DIR/$new_last" ] \
   && [ "$(count_panes "$RESURRECT_DIR/$new_last")" = 3 ] \
   && ! grep -q ' ROLLBACK' "$LOG" 2>/dev/null \
   && [ ! -e "$WORKSPACE_GOLDEN_RESURRECT" ]; then
  ok "(d) small snapshot is kept (no rollback)"
else
  ko "(d) small 3-pane save should be kept without ROLLBACK"
fi

# (e) outside the restore window, a smaller live session is saved (you closed something)
rm -f "$LOG"
start_session 3
seed_snapshot 12
prev="$(readlink "$RESURRECT_DIR/last")"
WORKSPACE_GUARD_SECS=0 FAKE_PANES=3 "$SCRIPT" quiet all
new_last="$(readlink "$RESURRECT_DIR/last")"
if [ "$new_last" != "$prev" ] && [ "$(count_panes "$RESURRECT_DIR/$new_last")" = 3 ] \
   && ! grep -q -e ' SKIP' -e ' ROLLBACK' "$LOG" 2>/dev/null; then
  ok "(e) shrink outside the restore window is saved"
else
  ko "(e) shrink outside the restore window should be saved without SKIP/ROLLBACK"
fi

# (f) WORKSPACE_ALLOW_SHRINK=1 saves a smaller session even inside the window
rm -f "$LOG"
start_session 3
seed_snapshot 12
prev="$(readlink "$RESURRECT_DIR/last")"
WORKSPACE_ALLOW_SHRINK=1 FAKE_PANES=3 "$SCRIPT" quiet all
new_last="$(readlink "$RESURRECT_DIR/last")"
if [ "$new_last" != "$prev" ] && [ "$(count_panes "$RESURRECT_DIR/$new_last")" = 3 ]; then
  ok "(f) WORKSPACE_ALLOW_SHRINK=1 saves the smaller session"
else
  ko "(f) WORKSPACE_ALLOW_SHRINK=1 should save the smaller session"
fi

# (g) a 0-pane save is rolled back even outside the window
rm -f "$LOG"
start_session 3
seed_snapshot 5
prev="$(readlink "$RESURRECT_DIR/last")"
WORKSPACE_GUARD_SECS=0 FAKE_PANES=0 "$SCRIPT" quiet all
if [ "$(readlink "$RESURRECT_DIR/last")" = "$prev" ] && grep -q ' ROLLBACK' "$LOG" 2>/dev/null; then
  ok "(g) empty save is always rolled back"
else
  ko "(g) empty save should be rolled back even outside the window"
fi

exit "$fail"
