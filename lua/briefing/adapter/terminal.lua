local M = {}

local dlog = require("briefing.log").dlog
local tmux = require("briefing.adapter.terminal.tmux")

--- Normalise the configured command into termopen argv and a plain name
--- (used to recognise an already-running agent terminal/pane).
---@param command? string|string[]
---@return string|string[]|nil argv, string|nil name
local function command_parts(command)
  if type(command) == "table" then
    local first = command[1]
    if type(first) ~= "string" or first == "" then
      return nil, nil
    end
    return command, first:gsub("/+$", ""):match("([^/]+)$")
  end
  if type(command) == "string" and command ~= "" then
    local first = command:match("^(%S+)")
    return command, first and first:gsub("/+$", ""):match("([^/]+)$") or nil
  end
  return nil, nil
end

--- Bracketed-paste payload so TUIs (opencode, claude, codex) receive the
--- prompt as one paste instead of submitting line-by-line. Any paste-end
--- sequence already inside the resolved text is stripped first.
---@param resolved string
---@param submit boolean
---@return string
local function paste_payload(resolved, submit)
  local safe = resolved:gsub("\027%[201~", "")
  local payload = "\027[200~" .. safe .. "\027[201~"
  if submit then
    payload = payload .. "\r"
  end
  return payload
end

--- Send `payload` to a terminal job. Returns false when the job is gone.
---@param job_id integer
---@param payload string
---@return boolean
local function send_to_job(job_id, payload)
  local ok, sent = pcall(vim.fn.chansend, job_id, payload)
  return ok and type(sent) == "number" and sent > 0
end

--- Find a running in-Neovim terminal job to send to. When a command name
--- is configured, only jobs started with it match: the segment after the
--- final colon in the terminal buffer name (`term://…:opencode`, possibly
--- followed by args) must equal the command name, so a working directory
--- that merely contains the name does not match. Otherwise any single
--- terminal job qualifies.
---@param name? string
---@return integer|nil job_id, string|nil err
local function find_job(name)
  local candidates = {}
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.bo[bufnr].buftype == "terminal" then
      local job_id = vim.b[bufnr].terminal_job_id
      if type(job_id) == "number" then
        candidates[#candidates + 1] = { job = job_id, bufname = vim.api.nvim_buf_get_name(bufnr) }
      end
    end
  end

  if name then
    local matched = {}
    for _, candidate in ipairs(candidates) do
      local segment = candidate.bufname:match(":([^:]*)$") or candidate.bufname
      if segment == name or segment:sub(1, #name + 1) == name .. " " then
        matched[#matched + 1] = candidate.job
      end
    end
    if #matched > 1 then
      return nil, ("multiple terminal jobs running %s; close the extras"):format(name)
    end
    return matched[1]
  end

  if #candidates > 1 then
    return nil, "multiple terminal jobs open; set adapter.terminal.command to pick one"
  end
  local only = candidates[1]
  return only and only.job or nil
end

--- Directory the prompt is about: the previous window's file directory,
--- else Neovim's working directory. Used to prefer the agent pane
--- running in the same project when several panes match.
---@param prev_winid? integer
---@return string
local function send_target_dir(prev_winid)
  if prev_winid and vim.api.nvim_win_is_valid(prev_winid) then
    local bufnr = vim.api.nvim_win_get_buf(prev_winid)
    if vim.bo[bufnr].buftype == "" then
      local path = vim.api.nvim_buf_get_name(bufnr)
      local dir = path ~= "" and vim.fn.fnamemodify(path, ":h") or nil
      if dir and dir ~= "" then
        return dir
      end
    end
  end
  return vim.fn.getcwd()
end

--- Open a fresh split holding a new terminal job for `argv`. The split
--- gets its own buffer (`:new`) so `termopen` can never convert the
--- buffer underneath the briefing float into a terminal; on failure the
--- split and its buffer are removed again.
---@param argv string|string[]
---@return integer|nil bufnr, integer|nil winid, integer|nil job
local function open_terminal_split(argv)
  vim.cmd("rightbelow new")
  local bufnr = vim.api.nvim_get_current_buf()
  local winid = vim.api.nvim_get_current_win()

  local ok, job = pcall(vim.fn.termopen, argv)
  ---@cast job integer
  if not ok or type(job) ~= "number" or job <= 0 then
    pcall(vim.api.nvim_win_close, winid, true)
    pcall(vim.api.nvim_buf_delete, bufnr, { force = true })
    return nil, nil, nil
  end
  return bufnr, winid, job
end

--- Spawn the agent in a new split and paste the prompt once its TUI has
--- had `spawn_delay` ms to start. Async: returns false so the briefing
--- window stays open until the deferred send closes it (mirrors the
--- sidekick adapter's captured-window guard).
---@param term_cfg table
---@param argv string|string[]
---@param payload string
---@param prev_winid? integer
---@return boolean
local function spawn(term_cfg, argv, payload, prev_winid)
  local prog = type(argv) == "table" and argv[1] or tostring(argv):match("^(%S+)")
  if not prog or vim.fn.executable(prog) ~= 1 then
    vim.notify("Briefing: command not found in PATH: " .. tostring(prog), vim.log.levels.ERROR)
    return false
  end

  if prev_winid and vim.api.nvim_win_is_valid(prev_winid) then
    vim.api.nvim_set_current_win(prev_winid)
  end

  local _, term_winid, job = open_terminal_split(argv)
  if not job or not term_winid then
    vim.notify("Briefing: failed to start terminal command: " .. tostring(prog), vim.log.levels.ERROR)
    return false
  end

  local briefing_winid = vim.t.briefing_winid
  vim.defer_fn(function()
    if not vim.api.nvim_win_is_valid(term_winid) then
      return
    end
    send_to_job(job, payload)
    if briefing_winid and vim.t.briefing_winid == briefing_winid then
      require("briefing.ui").close()
    end
    if vim.api.nvim_win_is_valid(term_winid) then
      vim.api.nvim_set_current_win(term_winid)
      vim.cmd("startinsert")
    end
  end, term_cfg.spawn_delay or 1000)
  return false
end

--- Send the prompt to a plain terminal: an in-Neovim terminal job first,
--- then a tmux pane running the agent, then a freshly spawned split.
--- Tokens are always resolved inline (no `@ref`
--- translation — there is no opencode-aware receiver on this path).
---@param raw_text string
---@param tokens briefing.Token[]
---@param prev_winid? integer
---@return boolean
function M.send(raw_text, tokens, prev_winid)
  local cfg = require("briefing.config").options
  local term_cfg = cfg.adapter.terminal or {}
  local submit = term_cfg.submit ~= false

  local resolved = require("briefing.adapter.resolve").resolve_text(raw_text, tokens, prev_winid)
  if resolved:match("^%s*$") then
    vim.notify("Briefing: prompt is empty after resolving tokens", vim.log.levels.WARN)
    return false
  end

  local argv, name = command_parts(term_cfg.command)

  -- An explicitly configured tmux pane wins over job discovery.
  if term_cfg.pane then
    if not tmux.available() then
      vim.notify("Briefing: adapter.terminal.pane is set but tmux is unavailable", vim.log.levels.ERROR)
      return false
    end
    local ok, err = tmux.send_to_pane(term_cfg.pane, resolved, submit)
    if not ok then
      vim.notify("Briefing: " .. tostring(err), vim.log.levels.ERROR)
    end
    dlog("terminal: sent to tmux pane " .. term_cfg.pane)
    return ok
  end

  local job, job_err = find_job(name)
  if job_err then
    vim.notify("Briefing: " .. job_err, vim.log.levels.ERROR)
    return false
  end
  if job then
    if send_to_job(job, paste_payload(resolved, submit)) then
      dlog("terminal: sent to job " .. job)
      return true
    end
    -- Stale terminal buffer (process exited): fall through to the tmux
    -- pane / spawn transports instead of dropping the prompt.
    vim.notify(
      ("Briefing: terminal job %d no longer accepts input; trying other transports"):format(job),
      vim.log.levels.WARN
    )
    dlog("terminal: job " .. job .. " gone, falling through")
  end

  if tmux.available() then
    local pane, pane_err, candidates = tmux.find_pane(name, send_target_dir(prev_winid))
    if pane_err then
      vim.notify("Briefing: " .. pane_err, vim.log.levels.ERROR)
      return false
    end
    if candidates then
      tmux.pick_pane(candidates, resolved, submit)
      return false
    end
    if pane then
      local ok, err = tmux.send_to_pane(pane, resolved, submit)
      if not ok then
        vim.notify("Briefing: " .. tostring(err), vim.log.levels.ERROR)
      end
      dlog("terminal: sent to tmux pane " .. pane)
      return ok
    end
  end

  if argv then
    return spawn(term_cfg, argv, paste_payload(resolved, submit), prev_winid)
  end

  vim.notify(
    "Briefing: no terminal job found and adapter.terminal.command is not set; "
      .. "open your agent with :terminal or in a tmux pane first",
    vim.log.levels.ERROR
  )
  return false
end

return M
