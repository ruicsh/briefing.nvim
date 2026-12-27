local M = {}

local util = require("briefing.context.util")

--- Get the absolute path of the source buffer (never a briefing buffer).
---@param prev_winid? integer  the window that was active before briefing opened
---@return string
local function get_absolute_path(prev_winid)
  local bufnr = util.source_bufnr(prev_winid)
  if not bufnr then
    return ""
  end
  return vim.api.nvim_buf_get_name(bufnr)
end

--- Resolve `#filepath` — returns the relative path of the current file.
--- For unnamed buffers, returns empty string (token is skipped).
---@param suboption? string  "absolute" for full path, nil for relative
---@param prev_winid? integer  the window that was active before briefing opened
---@return string
function M.resolve(suboption, prev_winid)
  local absolute = get_absolute_path(prev_winid)

  if absolute == "" then
    return ""
  end

  if suboption == "absolute" then
    return absolute
  end

  return util.relative_path(absolute)
end

return M
