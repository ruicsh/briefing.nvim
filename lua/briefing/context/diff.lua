local M = {}

local dlog = require("briefing.log").dlog
local util = require("briefing.context.util")

---@class briefing.SystemObj
---@field wait fun(self: briefing.SystemObj, timeout?: integer): table|nil

--- Run a git command and return (stdout, ok).
--- `ok` is false when git is unavailable, times out, or exits non-zero.
---@param args string[]
---@return string stdout
---@return boolean ok
local function git(args)
  if vim.fn.executable(args[1]) ~= 1 then
    return args[1] .. " not found in PATH", false
  end
  local ok, obj = pcall(vim.system, args, { text = true })
  ---@cast obj briefing.SystemObj
  if not ok then
    return tostring(obj), false
  end
  local completed = obj:wait(10000)
  if not completed then
    return "git timed out", false
  end
  -- `git diff --no-index` exits 1 when differences are found; that is success.
  if completed.code == 1 and vim.tbl_contains(args, "--no-index") then
    return (completed.stdout or ""), true
  end
  if completed.code ~= 0 then
    return (completed.stderr or ""), false
  end
  return (completed.stdout or ""), true
end

--- Wrap raw diff output in a fenced diff block.
---@param output string
---@return string
local function wrap_diff(output)
  if output == "" then
    return ""
  end
  return util.fenced("diff", output)
end

--- Get the cursor line number (1-based) from the specified window.
---@param winid? integer Window handle (defaults to current window)
---@return integer
local function get_cursor_line(winid)
  return vim.api.nvim_win_get_cursor(util.win_or_current(winid))[1]
end

--- Get the buffer number from the specified window.
---@param winid? integer Window handle (defaults to current window)
---@return integer
local function get_win_buf(winid)
  return vim.api.nvim_win_get_buf(util.win_or_current(winid))
end

--- Extract a single hunk from git diff output based on line number.
---@param diff_output string
---@param cursor_line integer
---@param coord? "new"|"old"  which side's line numbers `cursor_line` uses (default "new")
---@return string
local function extract_hunk_from_diff(diff_output, cursor_line, coord)
  local lines = vim.split(diff_output, "\n", { plain = true })
  local result = {}
  local headers = {}
  local in_hunk = false
  local in_target = false
  local found = false

  for _, line in ipairs(lines) do
    if line:match("^diff %-%-git") then
      if in_target then
        break
      end
      headers = { line }
      in_hunk = false
    else
      -- Hunk header format: @@ -start,count +start,count @@
      local old_start, old_count, new_start, new_count = line:match("^@@ %-(%d+),?(%d*) %+(%d+),?(%d*) @@")
      if old_start then
        if in_target then
          break
        end
        in_hunk = true
        local start = tonumber(coord == "old" and old_start or new_start) or 0
        local count = tonumber(coord == "old" and old_count or new_count) or 1
        if cursor_line >= start and cursor_line <= start + count - 1 then
          in_target = true
          found = true
          for _, header in ipairs(headers) do
            result[#result + 1] = header
          end
          result[#result + 1] = line
        end
      elseif in_target then
        result[#result + 1] = line
      elseif not in_hunk then
        -- File header block (index, ---/+++ , mode lines) before the hunks.
        headers[#headers + 1] = line
      end
      -- Body lines of a non-target hunk are skipped.
    end
  end

  if not found then
    return ""
  end

  return table.concat(result, "\n")
end

--- Extract a single hunk from git diff buffer content based on cursor position.
--- For git diff buffers, we track buffer line positions, not file line numbers.
---@param source_winid integer Window handle for the source window
---@return string
local function extract_hunk_from_git_diff_buffer(source_winid)
  local bufnr = get_win_buf(source_winid)
  local cursor_line = get_cursor_line(source_winid)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)

  -- Index hunk headers and file (diff --git) boundaries, then pick the
  -- hunk whose buffer-line span contains the cursor.
  local hunk_starts = {}
  local file_starts = {}
  for index, line in ipairs(lines) do
    if line:match("^diff %-%-git") then
      file_starts[#file_starts + 1] = index
    elseif line:match("^@@ %-(%d+),?(%d*) %+(%d+),?(%d*) @@") then
      hunk_starts[#hunk_starts + 1] = index
    end
  end

  for hunk_index, start_line in ipairs(hunk_starts) do
    local boundary = hunk_starts[hunk_index + 1] or (#lines + 1)
    for _, file_start in ipairs(file_starts) do
      if file_start > start_line and file_start < boundary then
        boundary = file_start
      end
    end

    if cursor_line >= start_line and cursor_line < boundary then
      local header_start = 1
      for _, file_start in ipairs(file_starts) do
        if file_start <= start_line then
          header_start = file_start
        end
      end

      -- File headers run from the diff --git line to this file's first hunk.
      local first_hunk = start_line
      for _, hunk_start in ipairs(hunk_starts) do
        if hunk_start >= header_start and hunk_start < first_hunk then
          first_hunk = hunk_start
        end
      end

      local out = {}
      for index = header_start, first_hunk - 1 do
        out[#out + 1] = lines[index]
      end
      for index = start_line, boundary - 1 do
        out[#out + 1] = lines[index]
      end
      return table.concat(out, "\n")
    end
  end

  return ""
end

--- Get hunk from a git diff buffer (filetype "git").
---@param source_winid integer Window handle for the source window
---@return string
local function get_git_filetype_hunk(source_winid)
  local hunk = extract_hunk_from_git_diff_buffer(source_winid)
  if hunk == "" then
    vim.notify("Briefing: #diff:hunk — cursor not in any hunk", vim.log.levels.WARN)
    return ""
  end

  dlog("hunk: git diff buffer hunk extracted")
  return wrap_diff(hunk)
end

--- Get full diff content from a git diff buffer (filetype "git").
---@param source_winid integer Window handle for the source window
---@return string
local function get_git_filetype_diff(source_winid)
  local bufnr = get_win_buf(source_winid)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local diff_content = table.concat(lines, "\n")
  return wrap_diff(diff_content)
end

--- Extract the hunk at `line` from a file's diff, trying unstaged then staged.
---@param filename string
---@param line integer
---@return string
local function git_hunk_for_file(filename, line)
  local saw_output = false
  local any_failure = false
  local last_error = ""
  local arg_sets = {
    { "git", "diff", "-U3", "--", filename },
    { "git", "diff", "--cached", "-U3", "--", filename },
  }

  for _, args in ipairs(arg_sets) do
    local out, ok = git(args)
    if ok and out ~= "" then
      saw_output = true
      local hunk = extract_hunk_from_diff(out, line)
      if hunk ~= "" then
        return wrap_diff(hunk)
      end
    elseif not ok then
      any_failure = true
      last_error = out
    end
  end

  if not saw_output then
    if any_failure then
      vim.notify("Briefing: #diff:hunk — git diff failed: " .. last_error, vim.log.levels.WARN)
    else
      vim.notify("Briefing: #diff:hunk — no changes found in " .. filename, vim.log.levels.WARN)
    end
  else
    vim.notify("Briefing: #diff:hunk — cursor not in any hunk at line " .. line, vim.log.levels.WARN)
  end
  return ""
end

--- Get hunk using git diff for the file at cursor position.
---@param source_winid integer Window handle for the source window
---@return string
local function get_git_hunk(source_winid)
  local bufnr = get_win_buf(source_winid)
  local bufname = vim.api.nvim_buf_get_name(bufnr)
  if bufname == "" then
    vim.notify("Briefing: #diff:hunk — buffer has no filename", vim.log.levels.WARN)
    return ""
  end

  local filename = vim.fn.fnamemodify(bufname, ":.")
  local cursor_line = get_cursor_line(source_winid)

  dlog("hunk: git found hunk at line " .. cursor_line)
  return git_hunk_for_file(filename, cursor_line)
end

--- Try to get hunk from built-in diff mode.
---@param source_winid integer Window handle for the source window
---@return string|nil
local function try_builtin_diff(source_winid)
  local source = util.win_or_current(source_winid)
  if not vim.wo[source].diff then
    dlog("hunk: not in diff mode")
    return nil
  end

  -- Collect this tab's diff windows in screen order. Convention: the
  -- left/top window is the original side, the right/bottom the modified
  -- side — so the diff direction is old→new whichever side the cursor is on.
  local tabpage = vim.api.nvim_win_get_tabpage(source)
  local candidates = {}
  for _, winid in ipairs(vim.api.nvim_tabpage_list_wins(tabpage)) do
    if vim.api.nvim_win_is_valid(winid) and vim.wo[winid].diff then
      local row, col = unpack(vim.api.nvim_win_get_position(winid))
      candidates[#candidates + 1] = { winid = winid, row = row, col = col }
    end
  end
  if #candidates < 2 then
    dlog("hunk: built-in diff - no counterpart window")
    return nil
  end
  table.sort(candidates, function(a, b)
    if a.col ~= b.col then
      return a.col < b.col
    end
    return a.row < b.row
  end)

  local source_index = nil
  for index, entry in ipairs(candidates) do
    if entry.winid == source then
      source_index = index
    end
  end
  if not source_index then
    return nil
  end
  local other_index = source_index < #candidates and source_index + 1 or source_index - 1
  local first, second = candidates[source_index], candidates[other_index]
  if not first or not second then
    return nil
  end
  local old_entry, new_entry = first, second
  if second.col < first.col or (second.col == first.col and second.row < first.row) then
    old_entry, new_entry = second, first
  end

  local cursor_line = get_cursor_line(source)
  local old_lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(old_entry.winid), 0, -1, false)
  local new_lines = vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(new_entry.winid), 0, -1, false)
  local diff_output = vim.diff(
    table.concat(old_lines, "\n") .. "\n",
    table.concat(new_lines, "\n") .. "\n",
    { result_type = "unified", ctxlen = 3 }
  )

  if diff_output and diff_output ~= "" then
    local coord = source == old_entry.winid and "old" or "new"
    local hunk = extract_hunk_from_diff(diff_output, cursor_line, coord)
    if hunk ~= "" then
      dlog("hunk: built-in diff found hunk at line " .. cursor_line)
      return wrap_diff(hunk)
    end
  end

  dlog("hunk: built-in diff - no hunk found")
  return nil
end

--- Get hunk from a fugitive buffer.
---@param source_winid integer Window handle for the source window
---@return string
local function get_fugitive_hunk(source_winid)
  local fugitive = require("briefing.context.fugitive")
  local filename, file_line = fugitive.get_file_info_for_hunk(source_winid)

  if not filename then
    vim.notify("Briefing: #diff:hunk — could not determine filename from fugitive buffer", vim.log.levels.WARN)
    return ""
  end

  if not file_line then
    vim.notify("Briefing: #diff:hunk — could not determine file line from fugitive buffer", vim.log.levels.WARN)
    return ""
  end

  dlog("hunk: fugitive found hunk for " .. filename .. " at line " .. file_line)
  return git_hunk_for_file(filename, file_line)
end

--- Resolve `#diff:buffer` — inline `git diff HEAD <buffer_file>` output.
---@param source_winid integer Window handle for the source window
---@return string
local function resolve_buffer(source_winid)
  local bufnr = get_win_buf(source_winid)
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == "" then
    vim.notify("Briefing: #diff:buffer — buffer has no file path", vim.log.levels.WARN)
    return ""
  end

  local result, ok = git({ "git", "diff", "HEAD", "--", name })
  if not ok then
    vim.notify("Briefing: #diff:buffer — git diff failed: " .. result, vim.log.levels.WARN)
    return ""
  end

  return wrap_diff(result)
end

--- Resolve `#diff` (no suboption) — uses buffer content for git diff buffers.
---@param source_winid integer Window handle for the source window
---@return string
local function resolve_diff(source_winid)
  -- Check if we're in a git diff buffer (filetype "git")
  local fugitive = require("briefing.context.fugitive")
  if fugitive.is_git_diff(source_winid) then
    return get_git_filetype_diff(source_winid)
  end

  -- Otherwise default to buffer-based git diff
  return resolve_buffer(source_winid)
end

--- Get hunk from a codediff buffer.
---@param source_winid integer Window handle for the source window
---@return string
local function get_codediff_hunk(source_winid)
  local codediff = require("briefing.context.codediff")
  local filename, file_line = codediff.get_file_info_for_hunk(source_winid)

  if not filename then
    vim.notify("Briefing: #diff:hunk — could not determine filename from codediff buffer", vim.log.levels.WARN)
    return ""
  end

  if not file_line then
    vim.notify("Briefing: #diff:hunk — could not determine file line from codediff buffer", vim.log.levels.WARN)
    return ""
  end

  dlog("hunk: codediff found hunk for " .. filename .. " at line " .. file_line)
  return git_hunk_for_file(filename, file_line)
end

--- Resolve `#diff:hunk` — hunk at cursor position.
---@param source_winid integer Window handle for the source window
---@return string
local function resolve_hunk(source_winid)
  -- First check if we're in a codediff buffer
  local codediff = require("briefing.context.codediff")
  if codediff.is_codediff(source_winid) then
    return get_codediff_hunk(source_winid)
  end

  -- Then check if we're in a git diff buffer (filetype "git")
  local fugitive = require("briefing.context.fugitive")
  if fugitive.is_git_diff(source_winid) then
    return get_git_filetype_hunk(source_winid)
  end

  -- Check built-in diff mode (vimdiff/diffsplit)
  local result = try_builtin_diff(source_winid)
  if result then
    return result
  end

  -- Check if we're in a fugitive buffer
  if fugitive.is_fugitive(source_winid) then
    return get_fugitive_hunk(source_winid)
  end

  -- Otherwise use git diff
  return get_git_hunk(source_winid)
end

--- Resolve `#diff:<filename>` — diff for a specific file.
---@param filename string  the file path (relative or absolute)
---@return string
local function resolve_file(filename)
  filename = filename:gsub("\\ ", " ")
  local out, ok = git({ "git", "diff", "-U3", "--", filename })
  if not ok then
    vim.notify("Briefing: #diff:" .. filename .. " — git diff failed: " .. out, vim.log.levels.WARN)
    return ""
  end

  -- If empty, try staged
  if out == "" then
    out, ok = git({ "git", "diff", "--cached", "-U3", "--", filename })
    if not ok then
      vim.notify("Briefing: #diff:" .. filename .. " — git diff failed: " .. out, vim.log.levels.WARN)
      return ""
    end
  end

  -- If still empty, file might be untracked - use diff against /dev/null
  if out == "" then
    out, ok = git({ "git", "diff", "--no-index", "/dev/null", "--", filename })
    if not ok then
      vim.notify("Briefing: #diff:" .. filename .. " — no changes found", vim.log.levels.WARN)
      return ""
    end
    -- Normalize the --no-index header block (diff/new-file/index/---/+++):
    -- drop everything between the diff line and the +++ line, synthesize
    -- clean a/ b/ headers for this filename.
    local lines = vim.split(out, "\n", { plain = true })
    local result = {}
    local skipping = false
    for _, line in ipairs(lines) do
      if skipping then
        if line:match("^%+%+%+ ") then
          result[#result + 1] = "+++ b/" .. filename
          skipping = false
        end
      elseif line:match("^diff %-%-git") then
        skipping = true
        result[#result + 1] = "diff --git a/" .. filename .. " b/" .. filename
        result[#result + 1] = "--- /dev/null"
      else
        result[#result + 1] = line
      end
    end
    out = table.concat(result, "\n")
  end

  if out == "" then
    vim.notify("Briefing: #diff:" .. filename .. " — no changes found", vim.log.levels.WARN)
    return ""
  end

  return wrap_diff(out)
end

--- Resolve `#diff:unstaged` — all unstaged changes.
---@return string
local function resolve_unstaged()
  local out, ok = git({ "git", "diff" })
  if not ok then
    vim.notify("Briefing: #diff:unstaged — git diff failed: " .. out, vim.log.levels.WARN)
    return ""
  end
  if out == "" then
    vim.notify("Briefing: #diff:unstaged — no unstaged changes", vim.log.levels.WARN)
    return ""
  end
  return wrap_diff(out)
end

--- Resolve `#diff:staged` — staged changes.
---@return string
local function resolve_staged()
  local out, ok = git({ "git", "diff", "--cached" })
  if not ok then
    vim.notify("Briefing: #diff:staged — git diff --cached failed: " .. out, vim.log.levels.WARN)
    return ""
  end
  if out == "" then
    vim.notify("Briefing: #diff:staged — no staged changes", vim.log.levels.WARN)
    return ""
  end
  return wrap_diff(out)
end

--- Whether a `#diff:` suboption should be treated as a file path rather
--- than a revspec. Existing files win; ranges (`a..b`, `HEAD~1`) are revspecs;
--- otherwise paths (`src/a.lua`, `./a`, bare `a.lua`) are files.
---@param suboption string
---@return boolean
local function is_file_suboption(suboption)
  local unescaped = suboption:gsub("\\ ", " ")
  if vim.fn.filereadable(unescaped) == 1 then
    return true
  end
  if suboption:find("..", 1, true) or suboption:find("~", 1, true) or suboption:find("^", 1, true) then
    return false
  end
  if suboption:find("/", 1, true) or suboption:match("^%.") then
    return true
  end
  return suboption:match("%.%a[%w]*$") ~= nil
end

--- Resolve `#diff:<sha>` — diff for a specific commit.
---@param sha string
---@return string
local function resolve_sha(sha)
  if sha:sub(1, 1) == "-" then
    vim.notify("Briefing: #diff:" .. sha .. " — invalid revision", vim.log.levels.WARN)
    return ""
  end
  local out, ok = git({ "git", "show", sha })
  if not ok then
    vim.notify("Briefing: #diff:" .. sha .. " — git show failed: " .. out, vim.log.levels.WARN)
    return ""
  end
  if out == "" then
    return ""
  end
  return wrap_diff(out)
end

--- Resolve the `#diff` context variable.
--- Suboptions: "buffer" (default), "staged", "hunk", "unstaged", or a commit SHA.
---@param suboption? string  "buffer", "staged", "hunk", "unstaged", a sha, filepath, or nil (defaults to "buffer")
---@param prev_winid? integer  window handle that was active before briefing opened
---@return string
function M.resolve(suboption, prev_winid)
  -- Use prev_winid if valid, otherwise use current window
  local source_winid = prev_winid and vim.api.nvim_win_is_valid(prev_winid) and prev_winid or 0

  if suboption == nil then
    return resolve_diff(source_winid)
  elseif suboption == "buffer" then
    return resolve_buffer(source_winid)
  elseif suboption == "unstaged" then
    return resolve_unstaged()
  elseif suboption == "staged" then
    return resolve_staged()
  elseif suboption == "hunk" then
    return resolve_hunk(source_winid)
  elseif suboption and suboption ~= "" then
    if is_file_suboption(suboption) then
      return resolve_file(suboption)
    end
    return resolve_sha(suboption)
  else
    return resolve_sha(suboption or "")
  end
end

return M
