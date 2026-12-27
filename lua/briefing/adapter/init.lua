local M = {}

--- Return the configured adapter module.
--- Resolves adapter.name: "terminal" (default), "callback", "sidekick",
--- or a custom adapter table.
--- Unknown names notify and fall back to the callback adapter.
---@return table  adapter module with a send() function
function M.get()
  local cfg = require("briefing.config").options
  local adapter_cfg = type(cfg.adapter) == "table" and cfg.adapter or {}
  local name = adapter_cfg.name

  if type(name) == "table" then
    if type(name.send) == "function" then
      return name
    end
    vim.notify("Briefing: custom adapter table has no send() function; falling back to callback", vim.log.levels.ERROR)
    return require("briefing.adapter.callback")
  end

  if name == "terminal" then
    return require("briefing.adapter.terminal")
  end

  if name == "sidekick" then
    return require("briefing.adapter.sidekick")
  end

  if name == "callback" then
    return require("briefing.adapter.callback")
  end

  if name ~= nil then
    vim.notify(
      ('Briefing: unknown adapter %q (expected "terminal", "callback", "sidekick", or a custom adapter table); falling back to callback'):format(
        tostring(name)
      ),
      vim.log.levels.ERROR
    )
  end
  return require("briefing.adapter.callback")
end

--- Resolve all tokens in `raw_text` and send via the configured adapter.
--- This is the single entry-point called by briefing.send().
---@param raw_text string   the prompt as typed by the user
---@param tokens briefing.Token[]  parsed tokens from context.parse()
---@param prev_winid? integer  window handle active before briefing opened
---@return boolean ok  false when the adapter reported failure, or handed off asynchronously and closes the window itself on completion (window stays open for now)
function M.send(raw_text, tokens, prev_winid)
  return M.get().send(raw_text, tokens, prev_winid) ~= false
end

return M
