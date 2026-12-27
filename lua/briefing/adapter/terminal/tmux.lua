local M = {}

local dlog = require("briefing.log").dlog

---@param args string[]
---@param stdin? string
---@return table|nil completed, boolean ok
local function run_system(args, stdin)
  local ok, obj = pcall(vim.system, args, { text = true, stdin = stdin })
  if not ok then
    return nil, false
  end
  ---@cast obj briefing.SystemObj
  local completed = obj:wait(10000)
  if not completed or completed.code ~= 0 then
    return completed, false
  end
  return completed, true
end

---@param completed table|nil
---@return string
local function system_error(completed)
  if completed and completed.stderr and completed.stderr ~= "" then
    return vim.trim(completed.stderr)
  end
  return "exit " .. tostring(completed and completed.code or "?")
end

--- Whether the tmux binary is available. Deliberately not gated on
--- `$TMUX`: a server on the default socket is reachable (and its panes
--- listable) also when Neovim itself runs outside tmux.
---@return boolean
function M.available()
  return vim.fn.executable("tmux") == 1
end

---@class briefing.TmuxPane
---@field id string
---@field pid? integer  pane's shell pid (only for own-pane detection)
---@field location? string  "session:windowIndex.windowName", for the picker label
---@field path? string  pane's current working directory
---@field cmd string
---@field title? string

--- Whether a failed system call means no tmux server is running at all,
--- in which case an empty pane list (fall through to spawn) is the right
--- outcome, not an error.
---@param completed table|nil
---@return boolean
local function is_no_tmux_server(completed)
  if not completed or not completed.stderr then
    return false
  end
  local stderr = completed.stderr:lower()
  return stderr:find("no server running", 1, true) ~= nil or stderr:find("failed to connect to server", 1, true) ~= nil
end

--- Parse one tab-separated `list-panes -F` line:
--- id, pid, command, location, path, title (title may itself contain tabs).
---@param line string
---@return briefing.TmuxPane|nil pane
local function parse_pane_line(line)
  local fields = vim.split(line, "\t", { plain = true })
  if #fields < 3 or fields[1] == "" or fields[3] == "" then
    return nil
  end
  local title = nil
  if #fields >= 6 then
    title = table.concat(fields, "\t", 6)
  end
  local pid = tonumber(fields[2])
  ---@cast pid integer?
  ---@type briefing.TmuxPane
  local pane = {
    id = fields[1],
    pid = pid,
    location = fields[4] ~= "" and fields[4] or nil,
    path = fields[5] ~= "" and fields[5] or nil,
    cmd = fields[3],
    title = title,
  }
  return pane
end

---@class briefing.ProcessParents
---@field [integer] integer

--- Map pid → ppid from `ps`. Used only to recognise Neovim's own pane
--- when `$TMUX_PANE` is unset (env-scrubbed launch inside tmux); not
--- for guessing which pane runs an agent.
---@return briefing.ProcessParents parents
local function parent_map()
  ---@type briefing.ProcessParents
  local parents = {}
  local completed, ok = run_system({ "ps", "-axo", "pid=,ppid=" })
  if not ok then
    return parents
  end
  local stdout = completed and completed.stdout or ""
  for line in stdout:gmatch("[^\n]+") do
    local raw_pid, raw_ppid = line:match("^%s*(%d+)%s+(%d+)")
    local pid, ppid = tonumber(raw_pid), tonumber(raw_ppid)
    if pid and ppid then
      ---@cast pid integer
      ---@cast ppid integer
      parents[pid] = ppid
    end
  end
  return parents
end

--- Whether `pane` is Neovim's own pane: named by `$TMUX_PANE`, or an
--- ancestor of this process when that variable is unset.
---@param pane briefing.TmuxPane
---@param parents briefing.ProcessParents
---@return boolean
local function is_own_pane(pane, parents)
  if pane.id == vim.env.TMUX_PANE then
    return true
  end
  if not pane.pid then
    return false
  end
  local current = vim.fn.getpid()
  local visited = {}
  while current and current > 1 and not visited[current] do
    if current == pane.pid then
      return true
    end
    visited[current] = true
    current = parents[current]
  end
  return false
end

--- List every pane on the tmux server except Neovim's own pane, in any
--- window or session (`list-panes -a`). Works when Neovim itself runs
--- outside tmux, against the default server socket. Briefing never
--- guesses which pane runs the agent: the caller lists these panes and
--- the user picks one, recognising it from the label (id, location,
--- path, current command, title) — so node-based and wrapper launches
--- need no special handling. An empty list means no server is running
--- (or only Neovim's own pane exists); the caller falls through.
---@return briefing.TmuxPane[] panes, string|nil err
local function list_panes()
  local format = "#{pane_id}\t#{pane_pid}\t#{pane_current_command}\t#{session_name}:#{window_index}.#{window_name}"
    .. "\t#{pane_current_path}\t#{pane_title}"
  local completed, ok = run_system({ "tmux", "list-panes", "-a", "-F", format })
  if not ok then
    if is_no_tmux_server(completed) then
      return {}
    end
    return {}, "tmux list-panes failed: " .. system_error(completed)
  end

  local stdout = completed and completed.stdout or ""
  ---@type briefing.TmuxPane[]
  local all_panes = {}
  for line in stdout:gmatch("[^\n]+") do
    local pane = parse_pane_line(line)
    if pane then
      all_panes[#all_panes + 1] = pane
    end
  end

  local tmux_pane = vim.env.TMUX_PANE
  local parents = (tmux_pane == nil or tmux_pane == "") and parent_map() or {}
  ---@type briefing.TmuxPane[]
  local panes = {}
  for _, pane in ipairs(all_panes) do
    if not is_own_pane(pane, parents) then
      panes[#panes + 1] = pane
    end
  end
  return panes
end

---@param pane briefing.TmuxPane
---@return string
local function pane_label(pane)
  local parts = { pane.id }
  for _, part in ipairs({ pane.location, pane.path, pane.cmd }) do
    if part and part ~= "" then
      parts[#parts + 1] = part
    end
  end
  if pane.title and pane.title ~= "" and pane.title ~= pane.cmd then
    parts[#parts + 1] = pane.title
  end
  return table.concat(parts, "  ")
end

--- Close the briefing window captured at send() time, if it is still
--- the current tab's briefing window (mirrors the sidekick adapter).
---@param winid integer|nil
local function close_captured_briefing(winid)
  if winid and vim.t.briefing_winid == winid then
    require("briefing.ui").close()
  end
end

---@param winid integer|nil
local function refocus_briefing(winid)
  vim.schedule(function()
    if winid and vim.t.briefing_winid == winid and vim.api.nvim_win_is_valid(winid) then
      vim.api.nvim_set_current_win(winid)
      vim.cmd("startinsert")
    end
  end)
end

--- Paste `resolved` into a tmux pane (bracketed paste when the program in
--- the pane asked for it), then submit when requested.
---@param pane string
---@param resolved string
---@param submit boolean
---@return boolean ok, string|nil err
local function send_to_pane(pane, resolved, submit)
  local buffer = ("briefing-prompt-%d"):format(vim.fn.getpid())
  local completed, ok = run_system({ "tmux", "load-buffer", "-b", buffer, "-" }, resolved)
  if not ok then
    return false, "tmux load-buffer failed: " .. system_error(completed)
  end

  completed, ok = run_system({ "tmux", "paste-buffer", "-b", buffer, "-p", "-t", pane })
  run_system({ "tmux", "delete-buffer", "-b", buffer })
  if not ok then
    return false, "tmux paste-buffer failed: " .. system_error(completed)
  end

  if submit then
    completed, ok = run_system({ "tmux", "send-keys", "-t", pane, "Enter" })
    if not ok then
      return false, "tmux send-keys failed: " .. system_error(completed)
    end
  end
  return true
end

--- List the panes for picking. Async, like the sidekick tool picker —
--- the caller returns false so the briefing window stays open; choosing
--- a pane sends and closes it, cancelling (or a failed send) leaves the
--- draft open and refocuses it.
---@param panes briefing.TmuxPane[]
---@param resolved string
---@param submit boolean
local function pick_pane(panes, resolved, submit)
  local briefing_winid = vim.t.briefing_winid
  vim.ui.select(panes, {
    prompt = "Briefing tmux pane: ",
    format_item = function(pane)
      return pane_label(pane)
    end,
  }, function(choice)
    if not choice then
      refocus_briefing(briefing_winid)
      return
    end
    local ok, err = send_to_pane(choice.id, resolved, submit)
    if not ok then
      vim.notify("Briefing: " .. tostring(err), vim.log.levels.ERROR)
      refocus_briefing(briefing_winid)
      return
    end
    dlog("terminal: sent to tmux pane " .. choice.id)
    close_captured_briefing(briefing_winid)
  end)
end

M.list_panes = list_panes
M.send_to_pane = send_to_pane
M.pick_pane = pick_pane

return M
