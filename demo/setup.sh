#!/usr/bin/env bash
# Build the throwaway repository the demo GIF records against.
#
#   demo/work/acme-api   a small Lua service on feature/retries:
#                        src/db.lua staged with a retry loop, and
#                        src/api.lua modified in the working tree —
#                        list_orders gains a status filter it then
#                        never uses, which is the bug the recorded
#                        prompt asks the agent about. The prompt's
#                        `#diff` resolves to that unstaged change and
#                        `@src/db.lua` attaches the staged helper.
#
# It also prepares demo/work/bin, gitignored like the repo:
#
#   opencode   fake-agent.c compiled under the agent's name, so a
#              pane running it is discovered exactly like a live one
#   tmux       wrapper exec'ing the real tmux on an isolated socket
#              (-L briefing-demo), so the demo server never sees —
#              or sends prompts into — the user's real panes
#
# Re-running resets the repo, so the recording always starts from the
# same state. Generated, gitignored.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$here/work/acme-api"

# Stop a previous take's demo server before its socket is wiped below.
tmux -L briefing-demo kill-server 2>/dev/null || true

rm -rf "$repo"
mkdir -p "$repo/src"
cd "$repo"

git init -q -b main
git config user.email "dev@acme.test"
git config user.name "Dev"

cat > src/api.lua <<'EOF'
local db = require("src.db")

local BASE_URL = "https://api.acme.dev/v1"

local function get_user(id)
  local res = db.request("GET", BASE_URL .. "/users/" .. id)
  return res.data
end

local function list_orders(user_id)
  local res = db.request("GET", BASE_URL .. "/orders?user=" .. user_id)
  return res.data
end

return {
  get_user = get_user,
  list_orders = list_orders,
}
EOF

cat > src/db.lua <<'EOF'
local M = {}

local function fetch(method, url)
  local _ = method, url
  return { status = 200, data = {} }
end

function M.request(method, url)
  return fetch(method, url)
end

return M
EOF

git add -A
git commit -qm "feat: add the orders endpoints"

# The round is on this branch: staged retry helper, unstaged api.lua
# whose new status filter never reaches the request (`qs` is built
# and ignored).
git checkout -q -b feature/retries

cat > src/db.lua <<'EOF'
local M = {}

local ATTEMPTS = 3
local BACKOFF_MS = 50

local function fetch(method, url)
  local _ = method, url
  return { status = 200, data = {} }
end

local function sleep(ms)
  vim.uv.sleep(ms)
end

function M.request(method, url)
  local last_err
  for attempt = 1, ATTEMPTS do
    local ok, res = pcall(fetch, method, url)
    if ok then
      return res
    end
    last_err = res
    sleep(BACKOFF_MS * 2 ^ (attempt - 1))
  end
  error(last_err)
end

return M
EOF

git add src/db.lua

cat > src/api.lua <<'EOF'
local db = require("src.db")

local BASE_URL = "https://api.acme.dev/v1"

local function get_user(id)
  local res = db.request("GET", BASE_URL .. "/users/" .. id)
  return res.data
end

local function list_orders(user_id, status)
  local qs = status and ("?user=" .. user_id .. "&status=" .. status) or ("?user=" .. user_id)
  local res = db.request("GET", BASE_URL .. "/orders?user=" .. user_id)
  return res.data
end

local function cancel_order(order_id)
  local res = db.request("DELETE", BASE_URL .. "/orders/" .. order_id)
  if res.status ~= 204 then
    error("cancel failed: " .. res.status)
  end
end

return {
  get_user = get_user,
  list_orders = list_orders,
  cancel_order = cancel_order,
}
EOF

# The fake agent binary and the isolated-socket tmux wrapper.
mkdir -p "$here/work/bin"
cc -O2 -o "$here/work/bin/opencode" "$here/fake-agent.c"

# Resolve the real tmux, skipping this script's own wrapper directory
# in case setup.sh is re-run with demo/work/bin already on PATH.
real_tmux=""
IFS=: read -ra path_dirs <<< "$PATH"
for dir in "${path_dirs[@]}"; do
  if [ "$dir" != "$here/work/bin" ] && [ -x "$dir/tmux" ]; then
    real_tmux="$dir/tmux"
    break
  fi
done
if [ -z "$real_tmux" ]; then
  echo "tmux not found in PATH" >&2
  exit 1
fi
cat > "$here/work/bin/tmux" <<EOF
#!/usr/bin/env bash
exec $real_tmux -L briefing-demo "\$@"
EOF
chmod +x "$here/work/bin/tmux"

echo "demo repo ready: $repo"
