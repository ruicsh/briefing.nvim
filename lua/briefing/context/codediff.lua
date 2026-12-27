local M = {}

local dlog = require("briefing.log").dlog
local util = require("briefing.context.util")

--- Look up the codediff session for a window's tabpage.
--- This is an optional dependency — gracefully handles missing codediff.
---@param winid? integer Window handle (defaults to current window)
---@return table|nil session
---@return boolean is_original
---@return boolean is_modified
local function get_session(winid)
  local ok, lifecycle = pcall(require, "codediff.ui.lifecycle")
  if not ok then
    dlog("codediff: lifecycle module not available")
    return nil, false, false
  end

  local win = util.win_or_current(winid)
  local bufnr = vim.api.nvim_win_get_buf(win)
  local tabpage = vim.api.nvim_win_get_tabpage(win)
  local session = lifecycle.get_session(tabpage)
  if not session then
    return nil, false, false
  end

  return session, bufnr == session.original_bufnr, bufnr == session.modified_bufnr
end

--- The path to report for a session: modified side preferred.
---@param session table
---@return string|nil
local function session_path(session)
  local path = session.modified_path
  if not path or path == "" then
    path = session.original_path
  end
  return path
end

--- Check if a window's buffer is part of a codediff session.
---@param winid? integer Window handle (defaults to current window)
---@return boolean
function M.is_codediff(winid)
  local session, is_original, is_modified = get_session(winid)
  if not session then
    return false
  end
  if is_original or is_modified then
    dlog("codediff: detected codediff buffer (original=" .. tostring(is_original) .. ")")
    return true
  end
  return false
end

--- Get the context for auto-insert when opening from a codediff buffer.
---@param winid? integer Window handle (defaults to current window)
---@return table|nil context Context info or nil if not applicable
---   - type: "hunk" — always hunk for codediff
---   - path: string (optional) — the file path
function M.get_context(winid)
  local session, is_original, is_modified = get_session(winid)
  if not session or (not is_original and not is_modified) then
    return nil
  end

  local path = session_path(session)
  dlog("codediff: context is hunk, path=" .. (path or "nil"))
  return { type = "hunk", path = path }
end

--- Get the filename and file line number from a codediff buffer at cursor position.
--- This is used when resolving #diff:hunk from a codediff buffer.
---@param winid? integer Window handle (defaults to current window)
---@return string|nil filename The filename, or nil if not found
---@return integer|nil file_line The file line number, or nil if not found
function M.get_file_info_for_hunk(winid)
  local session, is_original, is_modified = get_session(winid)
  if not session or (not is_original and not is_modified) then
    return nil, nil
  end

  local filename = session_path(session)
  if not filename or filename == "" then
    return nil, nil
  end

  local win = util.win_or_current(winid)
  local cursor_line = vim.api.nvim_win_get_cursor(win)[1]

  -- Calculate file line from the diff result
  local diff_result = session.stored_diff_result
  if not diff_result or not diff_result.changes then
    return filename, cursor_line
  end

  -- Find the hunk containing the cursor line
  for _, mapping in ipairs(diff_result.changes) do
    local range = is_original and mapping.original or mapping.modified
    if range and cursor_line >= range.start_line and cursor_line <= range.end_line then
      local offset = cursor_line - range.start_line
      local file_line
      if is_original and mapping.modified then
        -- Map the original-side line onto the corresponding modified line.
        local span = mapping.modified.end_line - mapping.modified.start_line
        file_line = mapping.modified.start_line + math.min(offset, span)
      else
        file_line = range.start_line + offset
      end
      dlog("codediff: found hunk at buffer line " .. cursor_line .. ", file line " .. file_line)
      ---@cast file_line integer
      return filename, file_line
    end
  end

  -- Cursor not in a hunk - return cursor line as fallback
  dlog("codediff: cursor not in hunk, using cursor line " .. cursor_line)
  return filename, cursor_line
end

return M
