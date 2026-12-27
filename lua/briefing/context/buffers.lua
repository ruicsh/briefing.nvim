local M = {}

local util = require("briefing.context.util")

local MAX_TOTAL_BYTES = 500000

--- Resolve the `#buffers` context variable.
--- Inlines the content of all listed buffers (non-empty, non-briefing buffers).
---@return string
function M.resolve()
  local all_bufs = vim.api.nvim_list_bufs()
  local outputs = {}
  local total_bytes = 0

  for _, bufnr in ipairs(all_bufs) do
    -- Filter: listed, normal (non-terminal/help/etc.) buffers only
    if not vim.bo[bufnr].buflisted or vim.bo[bufnr].buftype ~= "" then
      goto continue
    end

    -- Skip the briefing buffer itself
    if vim.bo[bufnr].filetype == "briefing" then
      goto continue
    end

    -- Skip buffers with empty names
    local name = vim.api.nvim_buf_get_name(bufnr)
    if name == "" then
      goto continue
    end

    local formatted = util.format_buf_content(bufnr)
    if formatted then
      if total_bytes + #formatted > MAX_TOTAL_BYTES and #outputs > 0 then
        table.insert(outputs, "... [truncated by briefing.nvim]")
        break
      end
      table.insert(outputs, formatted)
      total_bytes = total_bytes + #formatted
    end

    ::continue::
  end

  if #outputs == 0 then
    vim.notify("Briefing: #buffers — no listed buffers found", vim.log.levels.WARN)
    return ""
  end

  return table.concat(outputs, "\n\n")
end

return M
