local M = {}

local dlog = require("briefing.log").dlog

--- Convert a plain string to sidekick.Text[] so sidekick skips its template
--- renderer and sends the content verbatim.
---@param str string
---@return table
local function to_text(str)
  local ok, Text = pcall(require, "sidekick.text")
  if not ok then
    return {}
  end
  return Text.to_text(str)
end

--- Check if a local (non-external) sidekick session is running.
---@param tool string
---@return boolean has_local_session
local function has_local_session(tool)
  local ok_state, State = pcall(require, "sidekick.cli.state")
  if not ok_state then
    return false
  end

  local running = State.get({ name = tool, started = true, external = false })
  dlog("non-external started=" .. #running)
  return #running >= 1
end

--- Pre-create and attach a local terminal session.
---@param tool string
---@return boolean success
local function precreate_session(tool)
  local ok_session, Session = pcall(require, "sidekick.cli.session")
  if not ok_session then
    return false
  end

  dlog("pre-starting new local terminal session")
  local session = Session.new({ tool = tool })
  Session.attach(session)
  return true
end

--- Send `text` to the session in a State.with() callback state on the
--- next tick, mirroring sidekick.cli.send() but on the exact session
--- just attached, so a multi-session pick is not resolved a second
--- time. The scheduled step also re-focuses the terminal: the caller
--- closes the briefing window first, which would otherwise steal
--- focus back to the previous window.
---@param state table  sidekick.cli.State from a State.with() callback
---@param text table   sidekick.Text[]
---@param submit? boolean
---@return boolean queued
local function send_to_state(state, text, submit)
  if not (state and state.session and state.tool and state.tool.format) then
    return false
  end
  vim.schedule(function()
    local msg = state.tool:format(text)
    state.session:send(msg .. "\n")
    if submit then
      state.session:submit()
    end
    local terminal = state.terminal
    if terminal then
      terminal:focus()
    end
  end)
  return true
end

--- Close the briefing window captured at send() time, if it is still
--- the current tab's briefing window. State.with() is async (tool
--- picker, scheduled callbacks), so the briefing window must stay
--- open until its callback fires — an immediate close() steals focus
--- back and cancels the picker before anything is sent. Comparing
--- the captured winid keeps a late callback from closing a briefing
--- window reopened (or opened in another tab) meanwhile; if the
--- picker is cancelled the callback never fires and the window,
--- draft included, simply stays open.
---@param winid integer|nil
local function close_captured_briefing(winid)
  if winid and vim.t.briefing_winid == winid then
    require("briefing.ui").close()
  end
end

--- Translate a single briefing token to its sidekick-ready string.
--- Returns nil when the token should be self-resolved inline instead.
---@param token briefing.Token
---@param prev_winid? integer
---@param tool? string
---@return string|nil
local function translate_token(token, prev_winid, tool)
  if token.name == "buffer" and not token.suboption then
    if tool == "opencode" then
      local winid = nil
      if prev_winid and vim.api.nvim_win_is_valid(prev_winid) then
        winid = prev_winid
      end
      if winid then
        local bufnr = vim.api.nvim_win_get_buf(winid)
        local path = vim.api.nvim_buf_get_name(bufnr)
        if path and path ~= "" then
          return "@" .. vim.fn.fnamemodify(path, ":.")
        end
      end
    end
  end

  -- Translate #buffers to @ references for all listed buffers for opencode
  if token.name == "buffers" and not token.suboption then
    if tool == "opencode" then
      local refs = {}
      for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
        if vim.bo[bufnr].buflisted and vim.bo[bufnr].buftype == "" and vim.bo[bufnr].filetype ~= "briefing" then
          local path = vim.api.nvim_buf_get_name(bufnr)
          if path and path ~= "" then
            table.insert(refs, "@" .. vim.fn.fnamemodify(path, ":."))
          end
        end
      end
      if #refs > 0 then
        return table.concat(refs, " ")
      end
    end
  end

  -- Translate #file:path to @{path} for opencode
  if token.name == "file" and token.suboption then
    if tool == "opencode" then
      return "@" .. require("briefing.context.file").unescape_path(token.suboption)
    end
  end

  return nil
end

--- Translate all recognised tokens and self-resolve any that have no
--- tool-specific equivalent, leaving them inline as resolved text.
---@param raw_text string
---@param tokens briefing.Token[]
---@param prev_winid? integer
---@return string
local function translate(raw_text, tokens, prev_winid)
  local context = require("briefing.context")
  local cfg = require("briefing.config").options
  local tool = cfg.adapter.sidekick and cfg.adapter.sidekick.tool

  dlog("translate: token_count=" .. #tokens .. " raw_text(80)=" .. raw_text:sub(1, 80):gsub("\n", "\\n"))

  local substitute = require("briefing.context.substitute").substitute
  return substitute(raw_text, tokens, function(token)
    local translated = translate_token(token, prev_winid, tool)
    if translated ~= nil then
      return translated
    end
    return context.resolve(token, prev_winid)
  end)
end

--- Send the prompt through sidekick.nvim.
---@param raw_text string
---@param tokens briefing.Token[]
---@param prev_winid? integer
function M.send(raw_text, tokens, prev_winid)
  local ok, sidekick_cli = pcall(require, "sidekick.cli")
  if not ok then
    vim.notify("Briefing: sidekick.nvim is not installed", vim.log.levels.ERROR)
    return false
  end

  local cfg = require("briefing.config").options
  local sidekick_cfg = cfg.adapter.sidekick or {}
  local translated = translate(raw_text, tokens, prev_winid)

  -- Check if translated text is empty or contains only whitespace
  if translated:match("^%s*$") then
    vim.notify("Briefing: prompt is empty after resolving tokens", vim.log.levels.WARN)
    return false
  end

  local text = to_text(translated)
  if #text == 0 then
    vim.notify("Briefing: sidekick.text is unavailable; cannot send prompt", vim.log.levels.ERROR)
    return false
  end
  local tool = sidekick_cfg.tool
  local briefing_winid = vim.t.briefing_winid

  local ok_state, State = pcall(require, "sidekick.cli.state")

  if ok_state and tool then
    if has_local_session(tool) then
      -- A local session is already running. Attach and show it, then
      -- send from the callback.
      dlog("taking State.with() chaining path")
      State.with(function(state)
        if send_to_state(state, text, sidekick_cfg.submit) then
          close_captured_briefing(briefing_winid)
        end
      end, {
        attach = true,
        filter = { name = tool, started = true, external = false },
        show = true,
        focus = false,
      })
      return false
    end

    -- No local session is running. Pre-create one and send directly.
    if precreate_session(tool) then
      sidekick_cli.send({ text = text, name = tool, submit = sidekick_cfg.submit })
      return true
    end
  end

  if ok_state and not tool then
    -- No tool configured. Let the user pick or attach a session, then
    -- send from the callback.
    State.with(function(state)
      if send_to_state(state, text, sidekick_cfg.submit) then
        close_captured_briefing(briefing_winid)
      end
    end, {
      attach = true,
      filter = {},
      show = true,
    })
    return false
  end

  -- Fallback: send directly
  sidekick_cli.send({ text = text, name = tool, submit = sidekick_cfg.submit })
  return true
end

return M
