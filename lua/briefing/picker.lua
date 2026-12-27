local M = {}

local dlog = require("briefing.log").dlog
local util = require("briefing.context.util")

--- Check if the cursor is positioned after a file token pattern.
---@param line string  current line content
---@param col integer  cursor column (0-indexed)
---@return boolean matched
---@return integer start_col
function M.get_file_pattern(line, col)
  dlog("get_file_pattern: line='" .. line .. "' col=" .. col)
  local start_idx = line:sub(1, col):find("#file:$")
  if start_idx then
    return true, start_idx
  end
  return false, 0
end

--- Check if the cursor is positioned after a buffer token pattern.
---@param line string  current line content
---@param col integer  cursor column (0-indexed)
---@return string|nil pattern
---@return integer start_col
function M.get_buffer_pattern(line, col)
  local text_before = line:sub(1, col)

  -- Pattern: ends with `#diff:buffer:`
  local start_idx = text_before:find("#diff:buffer:$")
  if start_idx then
    return "diff:buffer", start_idx
  end

  -- Pattern: ends with `#buffer:`
  start_idx = text_before:find("#buffer:$")
  if start_idx then
    return "buffer", start_idx
  end

  return nil, 0
end

--- Check if the cursor is positioned within/after a bare `@path` reference.
---@param line string  current line content
---@param col integer  cursor column (0-indexed)
---@return string|nil pattern  "@" when matched
---@return integer start_col  1-based index of `@`, or 0
function M.get_at_pattern(line, col)
  local before = line:sub(1, col)
  local at_pos = 0
  for i = #before, 1, -1 do
    if before:sub(i, i) == "@" then
      at_pos = i
      break
    end
  end
  if at_pos == 0 then
    return nil, 0
  end

  if at_pos > 1 then
    local prev = before:sub(at_pos - 1, at_pos - 1)
    local byte = prev:byte()
    if prev:match("[%w_]") or prev == "#" or prev == "@" or (byte and byte >= 128) then
      return nil, 0
    end
  end

  local tail = before:sub(at_pos + 1)
  if tail:match("^[%w%./_~^%-]*$") == nil then
    return nil, 0
  end

  return "@", at_pos
end

--- Escape spaces in a path for token insertion (`\ ` is decoded on resolve).
---@param path string
---@return string
local function escape_path(path)
  return (path:gsub(" ", "\\ "))
end

--- Replace the typed token at `start_col` with `<prefix><path>` tokens.
---@param bufnr integer  briefing buffer number
---@param winid integer  briefing window handle
---@param line_nr integer  line number (1-indexed)
---@param start_col integer  1-based column where the token starts
---@param pattern string  typed token pattern: "file"|"buffer"|"diff:buffer"|"@"
---@param paths string[]  array of file paths
local function replace_with_paths(bufnr, winid, line_nr, start_col, pattern, paths)
  local prefix = pattern == "@" and "@" or "#file:"
  dlog("replace_with_paths: pattern=" .. pattern .. " paths=" .. #paths)

  local line = vim.api.nvim_buf_get_lines(bufnr, line_nr - 1, line_nr, false)[1]
  if not line then
    return
  end

  -- Build replacement: space-separated tokens with escaped relative paths.
  -- Buffer/diff-buffer pickers also insert #file: tokens (disk content).
  local replacements = {}
  for _, path in ipairs(paths) do
    local relative = util.relative_path(path)
    if relative == "[No Name]" then
      relative = ""
    end
    table.insert(replacements, prefix .. escape_path(relative))
  end
  local replacement = table.concat(replacements, " ") .. " "

  -- Length of the typed token being replaced.
  local typed_len
  if pattern == "@" then
    local tail = line:sub(start_col + 1):match("^[%w%./_~^%-]*") or ""
    typed_len = 1 + #tail
  else
    typed_len = #("#" .. pattern .. ":")
  end
  local new_line = line:sub(1, start_col - 1) .. replacement .. line:sub(start_col + typed_len)
  local cursor_col = math.min(start_col - 1 + #replacement, #new_line)

  vim.api.nvim_buf_set_lines(bufnr, line_nr - 1, line_nr, false, { new_line })

  vim.schedule(function()
    if vim.api.nvim_win_is_valid(winid) then
      vim.api.nvim_set_current_win(winid)
      pcall(vim.api.nvim_win_set_cursor, winid, { line_nr, cursor_col })
      vim.cmd("startinsert")
    end
  end)
end

--- Options for open_picker().
---@class briefing.PickerOpts
---@field type? "file"|"buffer"
---@field pattern? string
---@field start_col? integer
---@field line_nr? integer

--- Open the snacks picker for file or buffer selection.
---@param opts? briefing.PickerOpts
function M.open_picker(opts)
  local picker_opts = opts or {}
  local picker_type = picker_opts.type or "file"
  local bufnr = vim.api.nvim_get_current_buf()
  local winid = vim.api.nvim_get_current_win()
  local line_nr = picker_opts.line_nr or vim.api.nvim_win_get_cursor(0)[1]
  local start_col = picker_opts.start_col
  local pattern = picker_opts.pattern or "buffer"

  dlog("open_picker: type=" .. picker_type .. " pattern=" .. pattern)

  local ok, snacks = pcall(require, "snacks")
  if not ok or not snacks.picker then
    vim.notify("Briefing: snacks.nvim is required for picker", vim.log.levels.WARN)
    return
  end

  local picker_fn = picker_type == "file" and snacks.picker.files or snacks.picker.buffers

  local picker_ok, err = pcall(picker_fn, {
    hidden = picker_type == "buffer",
    confirm = function(picker, item)
      picker:close()

      if not item or not item.file then
        return
      end

      local selected = picker:selected()
      local items = (#selected > 0) and selected or { item }

      local paths = {}
      for _, sel in ipairs(items) do
        if sel.file then
          table.insert(paths, sel.file)
        end
      end

      if #paths == 0 then
        return
      end

      -- Recalculate start_col if not provided
      if not start_col then
        local line = vim.api.nvim_buf_get_lines(bufnr, line_nr - 1, line_nr, false)[1] or ""
        local _, pattern_col
        if pattern == "@" then
          _, pattern_col = M.get_at_pattern(line, #line)
        elseif picker_type == "file" then
          _, pattern_col = M.get_file_pattern(line, #line)
        else
          _, pattern_col = M.get_buffer_pattern(line, #line)
        end
        start_col = pattern_col
      end

      replace_with_paths(bufnr, winid, line_nr, start_col, pattern, paths)
    end,
    on_close = function(_)
      vim.schedule(function()
        if vim.api.nvim_win_is_valid(winid) then
          vim.api.nvim_set_current_win(winid)
          local typed_prefix_len = pattern == "@" and 1 or (#pattern + 2)
          local col_after = start_col and (start_col - 1 + typed_prefix_len) or 1
          pcall(vim.api.nvim_win_set_cursor, winid, { line_nr, col_after })
          vim.cmd("startinsert")
        end
      end)
    end,
  })

  if not picker_ok then
    dlog("open_picker: ERROR " .. tostring(err))
    vim.notify("Briefing: Failed to open picker: " .. tostring(err), vim.log.levels.ERROR)
  end
end

--- Open a template picker (via vim.ui.select, enhanced by snacks when enabled).
function M.open_templates()
  local config = require("briefing.config")
  local templates = config.options.templates or {}
  if #templates == 0 then
    vim.notify("Briefing: no templates configured", vim.log.levels.WARN)
    return
  end

  vim.ui.select(templates, {
    prompt = "Briefing template: ",
    format_item = function(template)
      if template.description and template.description ~= "" then
        return template.name .. " - " .. template.description
      end
      return template.name
    end,
  }, function(choice)
    if choice then
      require("briefing.ui").apply_template(choice.name)
    end
  end)
end

--- Handle <Tab> keypress in insert mode.
function M.on_tab()
  dlog("on_tab: START")

  local bufnr = vim.api.nvim_get_current_buf()
  if vim.bo[bufnr].filetype ~= "briefing" then
    return vim.api.nvim_feedkeys(vim.keycode("<Tab>"), "n", true)
  end

  local cursor = vim.api.nvim_win_get_cursor(0)
  local line_nr = cursor[1]
  local col = cursor[2]
  local line = vim.api.nvim_buf_get_lines(bufnr, line_nr - 1, line_nr, false)[1] or ""

  -- Check for #file: pattern first
  local is_file, file_start_col = M.get_file_pattern(line, col)
  if is_file then
    return M.open_picker({ type = "file", pattern = "file", start_col = file_start_col, line_nr = line_nr })
  end

  -- Then check for #buffer: pattern
  local pattern, start_col = M.get_buffer_pattern(line, col)
  if pattern then
    return M.open_picker({ type = "buffer", pattern = pattern, start_col = start_col, line_nr = line_nr })
  end

  -- Then check for a bare @path reference
  local at_pattern, at_col = M.get_at_pattern(line, col)
  if at_pattern then
    return M.open_picker({ type = "file", pattern = "@", start_col = at_col, line_nr = line_nr })
  end

  -- Fall back to normal tab behavior
  vim.api.nvim_feedkeys(vim.keycode("<Tab>"), "n", true)
end

return M
