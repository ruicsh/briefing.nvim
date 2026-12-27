local M = {}

--- Options for open().
---@class briefing.OpenOpts
---@field template? string  name of a configured template to preload
---@field content? string   literal content to preload (wins over template)

---@param opts? briefing.SetupOpts
function M.setup(opts)
  require("briefing.config").setup(opts)
end

--- Open (or focus) the briefing floating window.
---@param opts? briefing.OpenOpts
function M.open(opts)
  require("briefing.ui").open(opts)
end

--- Close the briefing floating window (content persists).
function M.close()
  require("briefing.ui").close()
end

--- Clear the briefing buffer in the current tab.
function M.reset()
  require("briefing.ui").reset()
end

--- Replace the current tab's briefing buffer with a named template.
---@param name string
---@return boolean ok
function M.apply_template(name)
  return require("briefing.ui").apply_template(name)
end

--- Send the current buffer contents to the configured adapter, then close the window.
--- Context tokens (e.g. `#buffer`) are resolved or translated before sending.
--- The window stays open when sending fails. An adapter that completes
--- asynchronously (sidekick's tool picker) returns false and closes the
--- window itself once its send actually happens.
function M.send()
  local ui = require("briefing.ui")
  local text = ui.get_text()

  -- Check if text is empty or contains only whitespace
  if text:match("^%s*$") then
    vim.notify("Briefing: prompt is empty", vim.log.levels.WARN)
    return
  end

  -- Trim leading and trailing whitespace (including newlines)
  text = text:gsub("^%s+", ""):gsub("%s+$", "")

  -- Capture prev_winid before close() clears it
  local prev_winid = ui.get_prev_winid()

  -- Preprocess @path references to #file:path format
  local context = require("briefing.context")
  text = context.preprocess_at_refs(text)

  local tokens = context.parse(text)
  local ok, result = pcall(require("briefing.adapter").send, text, tokens, prev_winid)
  if not ok then
    vim.notify("Briefing: failed to send prompt: " .. tostring(result), vim.log.levels.ERROR)
    return
  end
  if result == false then
    return
  end
  M.close()
end

return M
