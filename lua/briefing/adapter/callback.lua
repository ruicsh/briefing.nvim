local M = {}

--- Send the resolved prompt via the callback adapter.
--- Calls `adapter.callback(resolved_text)` when configured, or falls
--- back to copying to the system clipboard (`+` register).
---@param raw_text string
---@param tokens briefing.Token[]
---@param prev_winid? integer
function M.send(raw_text, tokens, prev_winid)
  local resolved = require("briefing.adapter.resolve").resolve_text(raw_text, tokens, prev_winid)

  -- Check if resolved text is empty or contains only whitespace
  if resolved:match("^%s*$") then
    vim.notify("Briefing: prompt is empty after resolving tokens", vim.log.levels.WARN)
    return false
  end

  local cfg = require("briefing.config").options
  local cb = cfg.adapter.callback

  if type(cb) == "function" then
    cb(resolved)
  else
    vim.fn.setreg("+", resolved)
    vim.notify("Briefing: prompt copied to clipboard", vim.log.levels.INFO)
  end
  return true
end

return M
