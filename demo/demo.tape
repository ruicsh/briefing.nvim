# Records assets/demo.gif. Run `just demo` from the repository root.
#
# This records the real thing in the author's Neovim config: their theme,
# their keymap (`<localleader>` is `,`, so `,b` opens briefing), and
# briefing loaded from this working tree. It needs that config with
# briefing installed; it is not a portable sandbox. `demo/run.sh` puts
# this working tree first on the runtimepath, so the recording shows the
# local code, and loads `demo/keycast.lua`, which shows the briefing
# keys being pressed in a corner float.
#
# `demo/setup.sh` has rebuilt the throwaway repo (staged retry helper
# in src/db.lua, unstaged status filter in src/api.lua whose built
# query string is never used) and compiled `demo/fake-agent.c` to
# `demo/work/bin/opencode`, plus a `tmux` wrapper on an isolated
# socket. `demo/run.sh` opens a tmux window with Neovim on the left
# and two fake agent instances on the right (briefing.nvim's own repo
# top-right, acme-api bottom-right), so `<C-s>` exercises the real
# terminal adapter end to end: discover both panes, ask which instance
# should receive the prompt, and paste the fully resolved prompt
# (`#diff:unstaged` inlined as a fenced diff, `@src/db.lua` attached as
# a fenced file) into the chosen one.
Output assets/demo.gif
Set Shell bash
Set FontFamily "JetBrainsMono Nerd Font"
Set FontSize 15
Set Columns 168
Set Rows 40
Set TypingSpeed 75ms
Set CursorBlink false
Set Framerate 25
Set PlaybackSpeed 1.6
Set Theme "Catppuccin Mocha"

Hide
Type "bash demo/run.sh"
Enter
Sleep 9s
Show

Sleep 400ms
# Jump to list_orders in the unstaged api.lua: the status parameter is
# new, and the query string it builds is never used.
Type "10G"
Wait+Screen /list_orders/
Sleep 2s

# ,b opens the briefing float (the recording config's mapping).
Type ",b"
Wait+Screen /Briefing/
Sleep 1500ms

# Write the prompt: #diff:unstaged for the current buffer's unstaged
# change (picked via # <Tab> autocomplete), @src/db.lua for the staged
# retry helper.
Type "Why does list_orders still return every order?"
Enter
Type "The status filter never seems to reach the request."
Enter
Enter
Type "Unstaged changes:"
Enter
# <Tab> after #d opens context autocomplete; <C-n> + <C-y> picks #diff.
# (This config maps <Down>/<CR> in insert mode, so pum navigation and
# accept use <C-n>/<C-y> instead.)
Type "#d"
Tab
Sleep 1500ms
Wait+Screen /#diagnostics/
Ctrl+N
Sleep 800ms
Ctrl+Y
# <Tab> after the colon opens suboption autocomplete; <C-n> twice
# (buffer -> staged -> unstaged) + <C-y> picks #diff:unstaged.
Type ":"
Tab
Sleep 1500ms
Wait+Screen /unstaged/
Ctrl+N
Sleep 400ms
Ctrl+N
Sleep 800ms
Ctrl+Y
Sleep 1200ms
Enter
Type "The helper it calls:"
Enter
# <Tab> after @ opens the file picker; filter to src/db and confirm.
Type "@"
Tab
Sleep 2s
Wait+Screen /db\.lua/
Type "src/db"
Sleep 1500ms
Wait+Screen /db\.lua/
Enter
Sleep 2s

# q closes the window; the draft persists. ,b reopens it as left.
Escape
Type "q"
Sleep 1800ms
Type ",b"
Wait+Screen /still return/
Sleep 2s

# <C-s> sends. Two agent instances are running and neither sits in
# this file's directory, so briefing asks which instance should
# receive the prompt instead of guessing.
Ctrl+S
Wait+Screen /Briefing tmux pane/
Sleep 2s

# The briefing.nvim instance lists first; Down chooses the acme-api
# instance for this repo's question.
Down
Sleep 1200ms
Enter
Wait+Screen /still return/
Sleep 3s
