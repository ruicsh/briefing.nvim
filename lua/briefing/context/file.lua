local M = {}

local util = require("briefing.context.util")

local MAX_DIR_BYTES = 500000

--- Decode `\ ` escapes the picker emits for paths containing spaces.
---@param path string
---@return string
function M.unescape_path(path)
  return (path:gsub("\\ ", " "))
end

--- Format one file's lines as a fenced block with header.
---@param display_path string  path shown in the header
---@param lines string[]
---@return string
local function format_file(display_path, lines)
  local line_count = #lines
  local kept = util.truncate_lines(lines)
  local content = table.concat(kept, "\n")
  local ext = display_path:match("%.([^%.]+)$") or ""
  local lang = vim.filetype.match({ filename = display_path }) or ext
  return ("File: %s (lines 1-%d)\n%s"):format(display_path, line_count, util.fenced(lang, content))
end

--- Files under `root` according to git (tracked + untracked, honor
--- .gitignore), or nil when `root` is not in a git worktree.
---@param root string  absolute directory path (no trailing slash)
---@return string[]|nil
local function git_entries(root)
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
  local entries = {}
  for _, entry in ipairs(vim.split(completed.stdout or "", "\0", { plain = true })) do
    if entry ~= "" then
      local abs = root .. "/" .. entry
      if vim.fn.filereadable(abs) == 1 then
        entries[#entries + 1] = abs
      end
    end
  end
  return entries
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

--- Whether the first chunk of a file looks binary (contains a NUL byte).
---@param path string
---@return boolean
local function is_binary(path)
  local fh = io.open(path, "rb")
  if not fh then
    return true
  end
  local chunk = fh:read(8192) or ""
  fh:close()
  return chunk:find("\0", 1, true) ~= nil
end

--- Format every readable file under a directory, recursively. In a git
--- worktree, .gitignore rules decide what is attached; elsewhere hidden
--- paths and binary files are skipped.
---@param dir string  absolute directory path
---@param display_dir string  path shown in headers (as typed, unescaped)
---@return string|nil  nil when no readable files were found
local function format_dir(dir, display_dir)
  local root = dir:gsub("/$", "")
  local disp = display_dir:gsub("/$", "")
  local entries = git_entries(root)
  if not entries then
    entries = {}
    for _, entry in ipairs(vim.fn.globpath(root, "**/*", false, true)) do
      if vim.fn.filereadable(entry) == 1 and not has_hidden_segment(entry, root) then
        entries[#entries + 1] = entry
      end
    end
  end
  table.sort(entries)

  local outputs = {}
  local total_bytes = 0
  for _, entry in ipairs(entries) do
    local size = vim.fn.getfsize(entry)
    if #outputs > 0 and size > 0 and total_bytes + size > MAX_DIR_BYTES then
      outputs[#outputs + 1] = "... [truncated by briefing.nvim]"
      break
    end
    if not is_binary(entry) then
      local ok, lines = pcall(vim.fn.readfile, entry)
      if ok and type(lines) == "table" then
        local relative = entry:sub(#root + 2)
        local formatted = format_file(disp .. "/" .. relative, lines)
        if total_bytes + #formatted > MAX_DIR_BYTES and #outputs > 0 then
          outputs[#outputs + 1] = "... [truncated by briefing.nvim]"
          break
        end
        outputs[#outputs + 1] = formatted
        total_bytes = total_bytes + #formatted
      end
    end
  end
  if #outputs == 0 then
    return nil
  end
  return table.concat(outputs, "\n\n")
end

--- Return the content of a file (or every file under a directory) at `path`,
--- formatted as fenced code blocks.
---@param path? string  absolute or relative path (`\ ` escapes a space)
---@return string
function M.resolve(path)
  if not path or path == "" then
    vim.notify("Briefing: #file — no path specified", vim.log.levels.WARN)
    return ""
  end

  local display_path = M.unescape_path(path)

  -- Resolve relative paths from the cwd
  local abs_path = display_path
  if display_path:sub(1, 1) ~= "/" then
    abs_path = vim.fn.getcwd() .. "/" .. display_path
  end

  if vim.fn.isdirectory(abs_path) == 1 then
    local formatted = format_dir(abs_path, display_path)
    if not formatted then
      vim.notify("Briefing: #file — no readable files under: " .. path, vim.log.levels.WARN)
      return ""
    end
    return formatted
  end

  local ok, lines_or_err = pcall(vim.fn.readfile, abs_path)
  if not ok or type(lines_or_err) ~= "table" then
    vim.notify("Briefing: #file — could not read file: " .. path, vim.log.levels.WARN)
    return ""
  end

  ---@cast lines_or_err string[]
  return format_file(display_path, lines_or_err)
end

return M
