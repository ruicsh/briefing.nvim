local M = {}

local MAX_CONTENT_BYTES = 200000

--- Return `winid` when it is a valid window, else 0 (current window).
---@param winid? integer
---@return integer
function M.win_or_current(winid)
  if winid and winid ~= 0 and vim.api.nvim_win_is_valid(winid) then
    return winid
  end
  return 0
end

--- Whether a buffer is a briefing buffer (by handle or filetype).
---@param bufnr integer
---@return boolean
function M.is_briefing_buf(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return false
  end
  return bufnr == vim.t.briefing_bufnr or vim.bo[bufnr].filetype == "briefing"
end

--- Resolve the source buffer for context tokens: the buffer in `winid`, else
--- the buffer captured when briefing opened, else the current buffer —
--- never the briefing buffer itself. Returns nil when no source remains.
---@param winid? integer
---@return integer|nil
function M.source_bufnr(winid)
  if winid and winid ~= 0 and vim.api.nvim_win_is_valid(winid) then
    local bufnr = vim.api.nvim_win_get_buf(winid)
    if not M.is_briefing_buf(bufnr) then
      return bufnr
    end
  end

  local stored = vim.t.briefing_prev_bufnr
  if stored and vim.api.nvim_buf_is_valid(stored) and not M.is_briefing_buf(stored) then
    return stored
  end

  local current = vim.api.nvim_get_current_buf()
  if not M.is_briefing_buf(current) then
    return current
  end

  return nil
end

--- Wrap content in a fenced code block whose fence is longer than any
--- backtick run inside the content, so embedded fences cannot break out.
---@param lang string
---@param content string
---@return string
function M.fenced(lang, content)
  local longest = 0
  for run in content:gmatch("`+") do
    longest = math.max(longest, #run)
  end
  local fence = string.rep("`", math.max(3, longest + 1))
  return fence .. lang .. "\n" .. content .. "\n" .. fence
end

--- Truncate lines to at most `max_bytes` of joined content.
---@param lines string[]
---@param max_bytes? integer
---@return string[] lines
---@return boolean truncated
function M.truncate_lines(lines, max_bytes)
  local limit = max_bytes or MAX_CONTENT_BYTES
  local out = {}
  local bytes = 0
  for _, line in ipairs(lines) do
    if bytes + #line > limit then
      local room = limit - bytes
      if room > 0 then
        out[#out + 1] = line:sub(1, room)
      end
      out[#out + 1] = "... [truncated by briefing.nvim]"
      return out, true
    end
    out[#out + 1] = line
    bytes = bytes + #line + 1
  end
  return out, false
end

--- Return the filetype of a buffer as a fenced code block language tag.
--- Falls back to an empty string when there is no recognised filetype.
---@param bufnr integer
---@return string
function M.buf_lang(bufnr)
  return vim.bo[bufnr].filetype or ""
end

--- Return a path for the buffer relative to the current working directory,
--- or the absolute path when the buffer is outside the cwd.
---@param name string  absolute path from nvim_buf_get_name()
---@return string
function M.relative_path(name)
  if name == "" then
    return "[No Name]"
  end
  local cwd = vim.fn.getcwd()
  -- Strip trailing slash from cwd if present
  cwd = cwd:gsub("/$", "")
  if name:sub(1, #cwd + 1) == cwd .. "/" then
    return name:sub(#cwd + 2)
  end
  return name
end

--- Parse `git ls-files -z` output into absolute readable paths under `root`.
---@param root string  absolute directory path (no trailing slash)
---@param stdout string  NUL-separated paths relative to `root`
---@return string[]
function M.parse_git_entries(root, stdout)
  local entries = {}
  for _, entry in ipairs(vim.split(stdout, "\0", { plain = true })) do
    if entry ~= "" then
      local abs = root .. "/" .. entry
      if vim.fn.filereadable(abs) == 1 then
        entries[#entries + 1] = abs
      end
    end
  end
  return entries
end

--- Files under `root` according to git (tracked + untracked, honor
--- .gitignore), or nil when `root` is not in a git worktree.
---@param root string  absolute directory path (no trailing slash)
---@return string[]|nil
function M.git_entries(root)
  if vim.fn.executable("git") ~= 1 then
    return nil
  end
  local ok, obj = pcall(vim.system, {
    "git",
    "-C",
    root,
    "ls-files",
    "-z",
    "--cached",
    "--others",
    "--exclude-standard",
    "--",
    ".",
  }, { text = true })
  ---@cast obj briefing.SystemObj
  if not ok then
    return nil
  end
  local completed = obj:wait(10000)
  if not completed or completed.code ~= 0 then
    return nil
  end
  return M.parse_git_entries(root, completed.stdout or "")
end

--- Whether any relative path segment is hidden (dot-prefixed).
---@param path string
---@param root string
---@return boolean
local function has_hidden_segment(path, root)
  local relative = path:sub(#root + 2)
  for segment in relative:gmatch("[^/\\]+") do
    if segment:sub(1, 1) == "." then
      return true
    end
  end
  return false
end

--- Readable files under `root` from glob (hidden paths excluded), sorted.
---@param root string  absolute directory path (no trailing slash)
---@return string[]
function M.glob_files(root)
  local entries = {}
  for _, entry in ipairs(vim.fn.globpath(root, "**/*", false, true)) do
    if vim.fn.filereadable(entry) == 1 and not has_hidden_segment(entry, root) then
      entries[#entries + 1] = entry
    end
  end
  table.sort(entries)
  return entries
end

--- Format a single buffer's content as a fenced code block with header.
---@param bufnr integer
---@return string|nil  nil if buffer is invalid
function M.format_buf_content(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return nil
  end

  local name = vim.api.nvim_buf_get_name(bufnr)
  local path = M.relative_path(name)
  local lang = M.buf_lang(bufnr)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local line_count = #lines
  local kept = M.truncate_lines(lines)
  local content = table.concat(kept, "\n")

  return ("File: %s (lines 1-%d)\n%s"):format(path, line_count, M.fenced(lang, content))
end

return M
