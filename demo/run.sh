#!/usr/bin/env bash
# Start the demo session: one tmux window on an isolated socket with
# Neovim on the left and two fake coding-agent instances on the right —
# the same setup the recording's climax depends on: with several agents
# running, briefing asks which instance should receive the prompt.
#
#   demo/work/bin/tmux (setup.sh) puts every tmux call from here and
#   from Neovim's briefing adapter on the private briefing-demo socket
#   (--cmd PATH prepend in demo/nvim.sh), so the user's own tmux server
#   and panes are never listed or written to.
#
#   demo/work/bin/opencode (setup.sh, from demo/fake-agent.c) is a real
#   executable under the agent's name, so its panes are discovered the
#   same way a live agent's are: pane command, title, process tree.
#
# Pane order is the picker's order: the briefing.nvim instance (top
# right) lists first, the acme-api instance (bottom right) second —
# the tape presses Down once to choose it. Neither pane's directory is
# the buffer's directory (src/), so the directory preference cannot
# settle the choice and the picker appears.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
work="$here/work"
repo="$work/acme-api"

# Fail before touching tmux if setup.sh has not prepared the isolated
# wrapper: without it, `tmux` below is the real binary and kill-server
# would stop the user's own tmux server.
for required in "$work/bin/tmux" "$work/bin/opencode"; do
  if [ ! -x "$required" ]; then
    echo "run demo/setup.sh first (missing $required)" >&2
    exit 1
  fi
done
if [ ! -d "$repo" ]; then
  echo "run demo/setup.sh first (missing $repo)" >&2
  exit 1
fi

export PATH="$work/bin:$PATH"

tmux kill-server 2>/dev/null || true
nvim_pane="$(tmux new-session -d -P -F '#{pane_id}' -s demo -n work -c "$repo" "exec '$here/nvim.sh'")"
tmux split-window -t demo -h -p 36 -c "$root" "exec '$work/bin/opencode' 'briefing.nvim'"
tmux split-window -t demo -v -c "$repo" "exec '$work/bin/opencode' 'acme-api'"

# The tape presses Down once, trusting the picker's candidate order.
# Titles are set by the fake agents at startup, so poll briefly, then
# refuse to record against a different order.
expected_titles="opencode briefing.nvim
opencode acme-api"
agent_titles=""
for _ in $(seq 1 20); do
  agent_titles="$(tmux list-panes -t demo -F '#{pane_id} #{pane_title}' \
    | grep -v "^$nvim_pane " \
    | awk '{ print $2, $3 }')"
  if [ "$agent_titles" = "$expected_titles" ]; then
    break
  fi
  sleep 0.1
done
if [ "$agent_titles" != "$expected_titles" ]; then
  echo "unexpected demo pane order (agent titles: $agent_titles); refusing to record" >&2
  tmux kill-server 2>/dev/null || true
  exit 1
fi

tmux select-pane -t "$nvim_pane"

exec tmux attach-session -t demo
