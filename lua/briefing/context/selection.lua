local M = {}

local dlog = require("briefing.log").dlog
local util = require("briefing.context.util")

--- Convert tabs to spaces using the source buffer's tabstop when known.
---@param str string
---@return string
local function tabs_to_spaces(str)
  local tabstop = vim.t.briefing_selection_tabstop or vim.o.tabstop or 8
  local converted = str:gsub("\t", string.rep(" ", tabstop))
  return converted
end

--- Resolve the `#selection` context variable.
--- Reads the selection captured into tab vars at open() time (never a
--- leftover register), so a normal-mode open resolves to empty.
---@return string
function M.resolve()
  local content = vim.t.briefing_selection
  dlog("selection resolve: captured len=" .. (content and #content or 0))
  if content and content ~= "" then
    content = content:gsub("\n$", "") -- strip trailing newline from yank
    content = tabs_to_spaces(content) -- convert tabs to spaces for consistent rendering
    local lang = vim.t.briefing_selection_lang or vim.t.briefing_prev_filetype or ""
    return util.fenced(lang, content)
  end

  dlog("selection resolve: no captured selection")
  vim.notify("Briefing: #selection — no visual selection available", vim.log.levels.WARN)
  return ""
end

return M
