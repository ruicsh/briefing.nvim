#!/usr/bin/env bash
# Start Neovim for the demo session, in the user's own config.
#
# briefing.nvim is prepended to the runtimepath so the recording shows the
# working tree instead of whatever the plugin manager has checked out.
#
# lazy.nvim resets the runtimepath during startup, which drops the early
# prepend. Prepend again on VimEnter, before lazy loads the plugin, so the
# working tree wins in both cases.
#
# demo/work/bin goes first on PATH, so briefing's tmux calls hit the
# isolated-socket wrapper (demo/setup.sh) and only ever see this demo's
# panes. demo/keycast.lua shows the briefing keys being pressed in a
# corner float, so the recording's shortcuts are readable.
#
# Run by demo/run.sh inside the demo tmux session's first pane.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"

# Fail before starting Neovim if setup.sh has not prepared the isolated
# wrapper: without it, briefing's tmux calls would reach the user's real
# tmux server and panes.
for required in "$here/work/bin/tmux" "$here/work/bin/opencode"; do
  if [ ! -x "$required" ]; then
    echo "run demo/setup.sh first (missing $required)" >&2
    exit 1
  fi
done

export PATH="$here/work/bin:$PATH"

exec nvim \
  --cmd "set rtp^=$root" \
  --cmd "lua vim.api.nvim_create_autocmd('VimEnter', { callback = function() vim.opt.rtp:prepend('$root') end })" \
  --cmd "luafile $here/keycast.lua" \
  src/api.lua
