# Terminal colors and clipboard (24-bit RGB + OSC 52)

What the kit changes in `tmux.conf` so modern terminals keep true 24-bit colors
and copying works over SSH, plus how to verify and troubleshoot both.

## Why colors degrade to 256 inside tmux

tmux only forwards 24-bit color escape sequences when it believes the **outer**
terminal supports RGB. That support comes from tmux's terminal capabilities:

- Older configs use `terminal-overrides` with `Tc`/`RGB`, but the pattern has to
  match the client's `TERM`. `xterm-ghostty` does not contain `256col`, so
  `set -ga terminal-overrides ",*256col*:Tc"` never applies to Ghostty.
- tmux 3.4's built-in capabilities for `xterm-ghostty` advertise
  `bpaste,ccolour,clipboard,cstyle,focus,title` — **no `RGB`**. tmux then
  down-converts the 24-bit colors emitted by Claude, OpenCode and other TUIs to
  256 colors (visible banding).
- Separately, many TUIs decide whether to emit truecolor by checking
  `COLORTERM`. Inside tmux that variable is often empty, so they fall back to
  256-color palettes even if tmux could pass 24-bit through.

The kit fixes both sides:

```tmux
set -as terminal-features ",xterm-ghostty:RGB,xterm-kitty:RGB,alacritty:RGB,wezterm:RGB,xterm-256color:RGB,tmux-256color:RGB,*256col*:RGB"
set -ga update-environment COLORTERM
set-environment -g COLORTERM truecolor
```

`terminal-features` declares `RGB` for the common terminals without relying on
a `TERM` substring match, and `COLORTERM=truecolor` tells TUIs inside panes that
24-bit color is available. After changing the config, reload with `prefix + r`
and, if a terminal's features were detected at attach time, detach and reattach
(or start a new client) so tmux re-reads them.

## How to verify

Inside tmux:

```bash
tmux display -p '#{client_termname} #{client_termfeatures}'
```

The output should include `RGB` in the feature list (for example
`xterm-ghostty ...RGB...`). To check only the feature:

```bash
tmux display -p '#{client_termfeatures}' | tr ',' '\n' | grep -x RGB
```

Check `COLORTERM` in a pane:

```bash
echo "$COLORTERM"        # expect: truecolor
```

Paint a 24-bit color gradient with background escapes:

```bash
for r in $(seq 0 32 255); do
  for g in $(seq 0 16 255); do
    printf '\e[48;2;%d;%d;128m  ' "$r" "$g"
  done
  echo
done
printf '\e[0m\n'
```

A smooth gradient means tmux is passing RGB through. If you see coarse bands or
washed-out colors, tmux or the terminal is still in 256-color mode.

## Copy and paste via OSC 52

OSC 52 is an escape sequence that asks the terminal emulator to write to (or
read from) its clipboard. `set-clipboard on` in `tmux.conf` makes tmux:

- send OSC 52 to the outer terminal whenever you copy in tmux, and
- allow applications inside panes to set the clipboard through tmux.

That is why copying works both locally and over SSH: the escape sequence travels
back through the SSH connection to your local terminal, so no X11 forwarding or
remote clipboard daemon is needed. tmux also keeps its own paste buffer, so
`paste-buffer` still works even when the outer terminal ignores OSC 52.

Keys configured by the kit:

- **Copy mode:** `prefix + [` enters copy mode (vi keys).
  - `v` starts a selection.
  - `y` copies the selection and leaves copy mode (`copy-selection-and-cancel`).
- **Mouse:** drag to select; releasing copies without jumping to the bottom or
  clearing the selection (`copy-selection-no-clear`). Double-click copies a
  word; triple-click copies a line.
- **Paste:** `prefix + P` (capital; lowercase `p` stays "previous window") runs `paste-buffer -p`. Bracketed paste marks the text
  as pasted, so multi-line pastes do not execute each line in a shell or TUI.

## Terminal configuration

- **Ghostty:** in your Ghostty config allow OSC 52 writes and optionally ask on
  reads:

  ```conf
  clipboard-write = allow
  clipboard-read = ask
  ```

- **iTerm2:** Settings → General → Selection → enable
  "Applications in terminal may access clipboard".

- **Terminal.app:** does not support OSC 52. Use Shift+drag, or use Ghostty,
  iTerm2, kitty or WezTerm.

No extra SSH configuration is required; the sequence is carried over the
existing SSH session.

## Shift+drag

Hold **Shift** while dragging with the mouse. That bypasses tmux's mouse
capture and uses the terminal's native selection instead. It is the easiest way
to copy text that spans multiple tmux panes (tmux selection is limited to one
pane). The copied text goes to the terminal's clipboard, not to tmux's buffer.

## If copied text does not arrive

1. Confirm tmux is configured to use the clipboard:

   ```bash
   tmux show-options -g set-clipboard       # expect: set-clipboard on
   tmux display -p '#{client_termfeatures}' # expect: ...clipboard...
   ```

   If `clipboard` or `RGB` is missing after editing the config, detach and
   reattach the client so tmux detects terminal features again.

2. Check whether tmux itself copied the text:

   ```bash
   tmux list-buffers
   tmux show-buffer
   ```

   If the text is in the tmux buffer but not in your local clipboard, the outer
   terminal rejected or ignored OSC 52. Check the terminal permission above.

3. Test OSC 52 directly (prints nothing if the terminal accepts it):

   ```bash
   printf '\e]52;c;%s\a' "$(printf 'osc52-test' | base64 | tr -d '\n')"
   ```

   Then paste into any local app.

4. Other causes: Terminal.app (no OSC 52), a nested multiplexer or proxy
   stripping the escape sequence, or an old tmux without `terminal-features`.
   As a fallback, use Shift+drag or the terminal's own selection.
