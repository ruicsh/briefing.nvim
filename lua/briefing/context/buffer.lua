local M = {}

local util = require("briefing.context.util")

--- Resolve the `#buffer` context variable.
---@param prev_winid? integer  the window that was active before briefing opened
---@return string
function M.resolve(prev_winid)
  -- Source buffer: window active before briefing opened (never the
  -- briefing buffer itself), falling back to the stored/current buffer.
  local bufnr = util.source_bufnr(prev_winid)

  if not bufnr then
    vim.notify("Briefing: #buffer — no valid buffer found", vim.log.levels.WARN)
    return ""
  end

  local formatted = util.format_buf_content(bufnr)
  if not formatted then
    vim.notify("Briefing: #buffer — could not format buffer content", vim.log.levels.WARN)
    return ""
  end

  return formatted
end

return M
