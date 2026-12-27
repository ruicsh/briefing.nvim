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

local KNOWN_AGENT_NAMES = {
  aider = true,
  claude = true,
  codex = true,
  gemini = true,
  goose = true,
  opencode = true,
}

local LAUNCHER_NAMES = {
  bunx = true,
  env = true,
  mise = true,
  npx = true,
  pnpm = true,
  uvx = true,
}

local SCRIPT_EXTENSIONS = {
  cjs = true,
  js = true,
  mjs = true,
  py = true,
  sh = true,
  ts = true,
}

---@class briefing.Process
---@field pid integer
---@field ppid integer
---@field comm string
---@field command string

---@class briefing.ProcessMap
---@field [integer] briefing.Process

---@class briefing.ProcessChildren
---@field [integer] integer[]

---@class briefing.TmuxPane
---@field id string
---@field pid? integer
---@field location? string  "session:windowIndex.windowName", for the picker label
---@field path? string  pane's current working directory
---@field cmd string
---@field title? string

---@param path string
---@return string
local function base_name(path)
  local trimmed = path:gsub("/+$", "")
  return trimmed:match("([^/]+)$") or trimmed
end

--- Whether one argv token names the agent: the token itself (a binary or
--- `npx opencode`), a script for it (`node …/opencode.js`), or a package
--- entry point (`…/opencode/cli.js`, `…/claude-code/cli.js`).
---@param token string
---@param name string
---@return boolean
local function token_matches_name(token, name)
  local cleaned = token:gsub("^[\"']", ""):gsub("[\"']$", "")
  local base = base_name(cleaned)
  if base == name then
    return true
  end
  local stem, ext = base:match("^(.+)%.([^.]+)$")
  if stem == name and ext and SCRIPT_EXTENSIONS[ext] then
    return true
  end
  local entry = stem or base
  if entry ~= "cli" and entry ~= "main" and entry ~= "index" then
    return false
  end
  for segment in cleaned:gmatch("[^/]+") do
    if segment == name or segment:sub(1, #name + 1) == name .. "-" then
      return true
    end
  end
  return false
end

--- Whether a process is the configured agent, by comm or any argv token.
---@param proc briefing.Process
---@param name string
---@return boolean
local function process_matches_name(proc, name)
  if base_name(proc.comm) == name then
    return true
  end
  for token in proc.command:gmatch("%S+") do
    if token_matches_name(token, name) then
      return true
    end
  end
  return false
end

--- Whether a process is a recognised coding agent. Strong signals
--- only — comm or argv[0] naming a known agent, or a known launcher
--- (`npx opencode`, `mise exec claude`) naming one in its first
--- arguments — so an unrelated tool mentioning an agent name elsewhere
--- in its arguments (an editor opening a file called `claude`) does
--- not qualify.
---@param proc briefing.Process
---@return boolean
local function process_matches_known_agent(proc)
  if KNOWN_AGENT_NAMES[base_name(proc.comm)] then
    return true
  end
  local tokens = {}
  for token in proc.command:gmatch("%S+") do
    tokens[#tokens + 1] = token
    if #tokens >= 4 then
      break
    end
  end
  local argv0 = tokens[1]
  if not argv0 then
    return false
  end
  for name in pairs(KNOWN_AGENT_NAMES) do
    if token_matches_name(argv0, name) then
      return true
    end
  end
  if not LAUNCHER_NAMES[base_name(argv0)] then
    return false
  end
  for i, token in ipairs(tokens) do
    if i > 1 and token:sub(1, 1) ~= "-" then
      for name in pairs(KNOWN_AGENT_NAMES) do
        if token_matches_name(token, name) then
          return true
        end
      end
    end
  end
  return false
end

--- Snapshot every process (`ps`), indexed by pid and by parent pid.
--- Returns empty tables when `ps` fails; comm/title matching still applies.
---@return briefing.ProcessMap processes, briefing.ProcessChildren children
local function process_snapshot()
  local processes = {}
  local children = {}
  local completed, ok = run_system({ "ps", "-axo", "pid=,ppid=,comm=,command=" })
  if not ok then
    return processes, children
  end
  local stdout = completed and completed.stdout or ""
  for line in stdout:gmatch("[^\n]+") do
    local raw_pid, raw_ppid, comm, command = line:match("^%s*(%d+)%s+(%d+)%s+(%S+)%s+(.*)$")
    if not raw_pid then
      raw_pid, raw_ppid, comm = line:match("^%s*(%d+)%s+(%d+)%s+(%S+)%s*$")
      command = comm
    end
    if raw_pid and comm then
      local pid = tonumber(raw_pid)
      local ppid = tonumber(raw_ppid)
      if pid and ppid then
        processes[pid] = { pid = pid, ppid = ppid, comm = comm, command = command or comm }
        local siblings = children[ppid] or {}
        siblings[#siblings + 1] = pid
        children[ppid] = siblings
      end
    end
  end
  return processes, children
end

--- Whether walking up from this Neovim process reaches `pane_pid`, i.e.
--- the pane is the editor's own pane (its shell is an ancestor, or the
--- pane was started with Neovim as its command).
---@param pane_pid? integer
---@param processes briefing.ProcessMap
---@return boolean
local function is_ancestor_pane(pane_pid, processes)
  if not pane_pid then
    return false
  end
  local pid = vim.fn.getpid()
  local visited = {}
  while pid and pid > 1 and not visited[pid] do
    if pid == pane_pid then
      return true
    end
    visited[pid] = true
    local proc = processes[pid]
    pid = proc and proc.ppid or nil
  end
  return false
end

--- Whether any process in the pane's tree (the pane shell and everything
--- it spawned) is the agent. Catches wrapper and runtime launches
--- (`mise exec …`, `node …/<agent>/cli.js`) that `pane_current_command`
--- reports as the wrapper or runtime instead.
---@param pane_pid integer
---@param processes briefing.ProcessMap
---@param children briefing.ProcessChildren
---@param name? string  nil: match any known agent (strong signals only)
---@return boolean
local function pane_tree_matches(pane_pid, processes, children, name)
  local visited = {}
  local stack = { pane_pid }
  while #stack > 0 do
    local pid = table.remove(stack)
    if pid and not visited[pid] then
      visited[pid] = true
      local proc = processes[pid]
      if proc and name and process_matches_name(proc, name) then
        return true
      end
      if proc and not name and process_matches_known_agent(proc) then
        return true
      end
      for _, child in ipairs(children[pid] or {}) do
        stack[#stack + 1] = child
      end
    end
  end
  return false
end

---@param title? string
---@return boolean
local function title_matches_known_agent(title)
  if not title or title == "" then
    return false
  end
  local lower = title:lower()
  for name in pairs(KNOWN_AGENT_NAMES) do
    if lower == name or lower:sub(1, #name + 1) == name .. " " then
      return true
    end
  end
  return false
end

---@param pane briefing.TmuxPane
---@param processes briefing.ProcessMap
---@param children briefing.ProcessChildren
---@param name? string
---@return boolean
local function pane_matches(pane, processes, children, name)
  if name then
    local title_match = pane.title ~= nil and pane.title ~= "" and pane.title:lower():find(name:lower(), 1, true) ~= nil
    if pane.cmd == name or title_match then
      return true
    end
  elseif KNOWN_AGENT_NAMES[pane.cmd] or title_matches_known_agent(pane.title) then
    return true
  end
  if pane.pid then
    return pane_tree_matches(pane.pid, processes, children, name)
  end
  return false
end

--- Whether a failed system call means no tmux server is running at all,
--- in which case deferred-to-spawn is the right outcome, not an error.
---@param completed table|nil
---@return boolean
local function is_no_tmux_server(completed)
  if not completed or not completed.stderr then
    return false
  end
  local stderr = completed.stderr:lower()
  return stderr:find("no server running", 1, true) ~= nil or stderr:find("failed to connect to server", 1, true) ~= nil
end

--- Parse one tab-separated `list-panes -F` line. Current format:
--- id, pid, location, path, command, title. Older layouts (id,
--- pid/path/command, …) are accepted as well; the numeric second
--- field distinguishes them.
---@param line string
---@return briefing.TmuxPane|nil pane
local function parse_pane_line(line)
  local fields = vim.split(line, "\t", { plain = true })
  local pane
  if #fields >= 6 and tonumber(fields[2]) then
    pane = {
      id = fields[1],
      pid = tonumber(fields[2]),
      location = fields[3],
      path = fields[4],
      cmd = fields[5],
      title = table.concat(fields, "\t", 6),
    }
  elseif #fields >= 5 and tonumber(fields[2]) then
    pane = {
      id = fields[1],
      pid = tonumber(fields[2]),
      path = fields[3],
      cmd = fields[4],
      title = table.concat(fields, "\t", 5),
    }
  elseif #fields >= 4 and tonumber(fields[2]) then
    pane = {
      id = fields[1],
      pid = tonumber(fields[2]),
      cmd = fields[3],
      title = table.concat(fields, "\t", 4),
    }
  elseif #fields >= 3 then
    pane = { id = fields[1], cmd = fields[2], title = table.concat(fields, "\t", 3) }
  elseif #fields == 2 then
    pane = { id = fields[1], cmd = fields[2] }
  end
  if pane and (pane.id == "" or pane.cmd == "") then
    return nil
  end
  ---@cast pane briefing.TmuxPane?
  return pane
end

--- Resolve a directory to its real path so the cwd comparison is not
--- defeated by symlinks (`/tmp` vs `/private/tmp`, a repo opened
--- through a linked directory). Falls back to the raw path.
---@param path? string
---@return string|nil
local function normalize_dir(path)
  if not path or path == "" then
    return nil
  end
  local real = vim.uv.fs_realpath(path)
  return real or path
end

--- Find a tmux pane (outside Neovim’s own pane) running the agent, in any
--- window or session on the tmux server (`list-panes -a`). Works when
--- Neovim itself runs outside tmux, against the default server socket.
--- With `name`, matches the pane’s current command or title, or any
--- process in the pane’s tree. Without `name`, only a pane running a
--- recognised agent qualifies. When several panes match, the one whose
--- working directory is `target_dir` wins if exactly one matches;
--- otherwise the matches are returned as picker candidates.
---@param name? string
---@param target_dir? string
---@return string|nil pane, string|nil err, briefing.TmuxPane[]|nil candidates
local function find_pane(name, target_dir)
  local format = "#{pane_id}\t#{pane_pid}\t#{session_name}:#{window_index}.#{window_name}"
    .. "\t#{pane_current_path}\t#{pane_current_command}\t#{pane_title}"
  local completed, ok = run_system({ "tmux", "list-panes", "-a", "-F", format })
  if not ok then
    if is_no_tmux_server(completed) then
      return nil, nil
    end
    return nil, "tmux list-panes failed: " .. system_error(completed)
  end

  ---@type briefing.TmuxPane[]
  local panes = {}
  local stdout = completed and completed.stdout or ""
  for line in stdout:gmatch("[^\n]+") do
    local pane = parse_pane_line(line)
    if pane then
      panes[#panes + 1] = pane
    end
  end

  local processes, children = process_snapshot()

  ---@type briefing.TmuxPane[]
  local matches = {}
  for _, pane in ipairs(panes) do
    local own_pane = pane.id == vim.env.TMUX_PANE or is_ancestor_pane(pane.pid, processes)
    if not own_pane and pane_matches(pane, processes, children, name) then
      matches[#matches + 1] = pane
    end
  end

  if #matches == 1 then
    return matches[1].id
  end
  if #matches > 1 then
    local wanted_dir = normalize_dir(target_dir)
    if wanted_dir then
      local in_dir = {}
      for _, pane in ipairs(matches) do
        if normalize_dir(pane.path) == wanted_dir then
          in_dir[#in_dir + 1] = pane
        end
      end
      if #in_dir == 1 then
        return in_dir[1].id
      end
    end
    return nil, nil, matches
  end
  return nil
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

--- Several panes run the agent and none sits in the target directory:
--- let the user pick one. Async, like the sidekick tool picker — the
--- caller returns false so the briefing window stays open; choosing a
--- pane sends and closes it, cancelling (or a failed send) leaves the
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

M.find_pane = find_pane
M.send_to_pane = send_to_pane
M.pick_pane = pick_pane

return M
