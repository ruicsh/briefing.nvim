local config = require("briefing.config")
local dlog = require("briefing.log").dlog

local M = {}

-- Track the window and buffer handles
-- Stored per-tab: vim.t.briefing_bufnr, vim.t.briefing_winid

--- Get or create the briefing buffer for the current tab.
---@return integer bufnr
local function get_or_create_buf()
  local bufnr = vim.t.briefing_bufnr

  if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
    return bufnr
  end

  bufnr = vim.api.nvim_create_buf(false, true)
  vim.bo[bufnr].buftype = "nofile"
  vim.bo[bufnr].filetype = "briefing"
  vim.bo[bufnr].completefunc = "v:lua.require'briefing.picker'.complete_context"
  vim.bo[bufnr].bufhidden = "hide"
  vim.bo[bufnr].swapfile = false

  vim.t.briefing_bufnr = bufnr
  return bufnr
end

--- Resolve a dimension value: 0–1 is treated as a fraction of `total`.
---@param value number
---@param total number
---@return integer
local function resolve_dim(value, total)
  local max_dim = math.max(1, total)
  local result
  if value > 0 and value <= 1 then
    result = math.max(1, math.min(max_dim, math.floor(total * value)))
  else
    result = math.max(1, math.min(max_dim, math.floor(value)))
  end
  ---@cast result integer
  return result
end

--- Build the footer string from the active keymaps config.
---@return string|nil
local function build_footer()
  local footer_cfg = config.options.window.footer or {}
  if footer_cfg.enabled == false then
    return nil
  end

  local display_order = { "send", "reset", "template", "close" }
  local parts = {}
  for _, name in ipairs(display_order) do
    local km = config.options.keymaps[name]
    if km and km ~= false then
      local key = vim.fn.keytrans(vim.keycode(km[1]))
      parts[#parts + 1] = key .. " " .. name
    end
  end

  if #parts == 0 then
    return nil
  end

  return " " .. table.concat(parts, "  ") .. " "
end

--- Build the win_config table from the current window options.
---@param is_positional boolean  whether this is a positional context (selection, git hunk, etc.)
---@return table
local function build_win_config(is_positional)
  local opts = config.options.window
  local position = opts.position or "smart"
  local use_cursor_pos = (position == "cursor") or (position == "smart" and is_positional)
  dlog(
    "build_win_config: position="
      .. position
      .. ", is_positional="
      .. tostring(is_positional)
      .. ", use_cursor_pos="
      .. tostring(use_cursor_pos)
  )

  -- Use smaller dimensions for positional (annotation-style) windows
  local width, height
  if use_cursor_pos then
    width = resolve_dim(opts.width_positional or 60, vim.o.columns)
    height = resolve_dim(opts.height_positional or 0.3, vim.o.lines)
    dlog("build_win_config: using positional dimensions: width=" .. width .. ", height=" .. height)
  else
    width = resolve_dim(opts.width or 100, vim.o.columns)
    height = resolve_dim(opts.height or 0.6, vim.o.lines)
    dlog("build_win_config: using centered dimensions: width=" .. width .. ", height=" .. height)
  end

  local row, col, relative, border
  if use_cursor_pos then
    -- Smart inline positioning with offset to preserve context
    local offset = 3 -- Gap between cursor and window (lines of context to preserve)
    local cursor_row = vim.fn.screenrow()
    local space_below = vim.o.lines - cursor_row
    local space_above = cursor_row - 1

    dlog(
      "build_win_config: cursor_row="
        .. cursor_row
        .. ", space_above="
        .. space_above
        .. ", space_below="
        .. space_below
        .. ", height="
        .. height
        .. ", offset="
        .. offset
    )

    if space_below >= height + offset + 1 then
      -- Enough space below cursor with offset
      relative = "cursor"
      row = offset + 1 -- Position below cursor with gap
      col = 0
      border = opts.border_positional or opts.border
      dlog("build_win_config: positioning BELOW cursor with offset, row=" .. row)
    elseif space_above >= height + offset then
      -- Not enough space below, place above cursor with offset
      relative = "cursor"
      row = -height - offset -- Position above cursor with gap
      col = 0
      border = opts.border_positional or opts.border
      dlog("build_win_config: positioning ABOVE cursor with offset, row=" .. row)
    else
      -- Not enough space either way, fall back to centered (but keep smaller dims)
      relative = "editor"
      row = math.floor((vim.o.lines - height) / 2)
      col = math.floor((vim.o.columns - width) / 2)
      border = opts.border_positional or opts.border
      dlog("build_win_config: FALLBACK to centered due to insufficient space, row=" .. row)
    end
  else
    -- Center in editor
    relative = "editor"
    row = math.floor((vim.o.lines - height) / 2)
    col = math.floor((vim.o.columns - width) / 2)
    border = opts.border
    dlog("build_win_config: CENTERED at row=" .. row)
  end

  local wc = {
    relative = relative,
    width = width,
    height = height,
    col = col,
    row = row,
    style = "minimal",
    border = border,
    title = opts.title,
    title_pos = opts.title_pos or "center",
  }

  local footer_str = build_footer()
  if footer_str then
    local footer_cfg = opts.footer or {}
    wc.footer = footer_str
    wc.footer_pos = footer_cfg.pos or "center"
  end

  return wc
end

--- Built-in action handlers referenced by name in keymap entries.
---@type table<string, fun()>
local actions = {
  send = function()
    require("briefing").send()
  end,
  close = function()
    require("briefing").close()
  end,
  reset = function()
    M.reset()
  end,
  picker = function()
    require("briefing.picker").on_tab()
  end,
  template = function()
    require("briefing.picker").open_templates()
  end,
}

--- Clear the briefing buffer for the current tab (draft discarded).
function M.reset()
  local bufnr = vim.t.briefing_bufnr
  if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, {})
  end
end

--- Replace the current tab's briefing buffer content with a named template.
---@param name string
---@return boolean ok
function M.apply_template(name)
  local entry = config.find_template(name)
  if not entry then
    vim.notify("Briefing: template not found: " .. name, vim.log.levels.WARN)
    return false
  end

  local bufnr = vim.t.briefing_bufnr
  if not bufnr or not vim.api.nvim_buf_is_valid(bufnr) then
    vim.notify("Briefing: no briefing buffer in this tab; open Briefing first", vim.log.levels.WARN)
    return false
  end

  local lines = vim.split(entry.content, "\n", { plain = true })
  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)

  local winid = vim.t.briefing_winid
  if winid and vim.api.nvim_win_is_valid(winid) then
    vim.api.nvim_win_set_cursor(winid, { #lines, #lines[#lines] })
    if vim.api.nvim_get_current_win() == winid then
      vim.cmd("startinsert")
    end
  end
  return true
end

--- Set buffer-local keymaps from the named keymaps config.
---@param bufnr integer
local function set_keymaps(bufnr)
  -- Remove maps installed by a previous open so disabled/changed entries
  -- in the current config do not linger on the buffer.
  local previous = vim.b[bufnr].briefing_managed_keymaps or {}
  for _, entry in ipairs(previous) do
    pcall(vim.keymap.del, entry.mode, entry.lhs, { buffer = bufnr })
  end
  local managed = {}

  for name, km in pairs(config.options.keymaps) do
    if km ~= false then
      local lhs = km[1]
      local action = km[2]
      local handler = type(action) == "function" and action or actions[action]

      if not handler then
        vim.notify(
          ("Briefing: unknown keymap action %q for key %q"):format(tostring(action), name),
          vim.log.levels.WARN
        )
        goto continue
      end

      local modes
      if type(km.mode) == "table" then
        modes = km.mode
      else
        local mode_str = type(km.mode) == "string" and km.mode or "n"
        modes = {}
        for c in string.gmatch(mode_str, ".") do
          modes[#modes + 1] = c
        end
      end

      vim.keymap.set(modes, lhs, handler, {
        buffer = bufnr,
        silent = true,
        nowait = true,
        desc = km.desc or ("Briefing " .. name),
      })
      managed[#managed + 1] = { lhs = lhs, mode = modes }

      ::continue::
    end
  end

  vim.b[bufnr].briefing_managed_keymaps = managed
end

--- Visual mode state captured at open() time for restoration in close().
---@class VisualState
---@field anchor string|nil  "line,col" format
---@field cursor string|nil  "line,col" format

--- Capture visual selection state if currently in visual mode.
--- Yanks the selection, stores it in tab vars for #selection, and restores
--- register z so the user's register is not clobbered. A non-visual open
--- clears any previously captured selection.
---@return VisualState
local function capture_visual_state()
  local mode = vim.api.nvim_get_mode().mode
  ---@type table<string, boolean>
  local visual_modes = { v = true, V = true, ["\22"] = true }

  if not visual_modes[mode] then
    dlog("capture_visual_state: not in visual mode, mode=" .. mode)
    vim.t.briefing_selection = nil
    vim.t.briefing_selection_lang = nil
    vim.t.briefing_selection_tabstop = nil
    return { anchor = nil, cursor = nil }
  end

  dlog("capture_visual_state: in visual mode, mode=" .. mode)

  -- Yank via register z, then restore the user's previous z content/type.
  local saved_z = vim.fn.getreg("z")
  local saved_z_type = vim.fn.getregtype("z")
  vim.cmd('normal! "zy')
  local captured = vim.fn.getreg("z")
  pcall(vim.fn.setreg, "z", saved_z, saved_z_type)

  -- Capture positions for close restoration
  local anchor = vim.fn.getpos("v")
  local cursor = vim.fn.getpos(".")

  -- Capture source details for selection resolution
  local current_buf = vim.api.nvim_get_current_buf()
  local filetype = vim.bo[current_buf].filetype or ""
  vim.t.briefing_prev_filetype = filetype
  vim.t.briefing_selection = captured
  vim.t.briefing_selection_lang = filetype
  vim.t.briefing_selection_tabstop = vim.bo[current_buf].tabstop

  local result = { anchor = nil, cursor = nil }
  if anchor[2] > 0 and cursor[2] > 0 then
    result.anchor = anchor[2] .. "," .. anchor[3]
    result.cursor = cursor[2] .. "," .. cursor[3]
  end

  return result
end

--- Restore visual selection if prev_mode was visual mode.
---@param winid integer  previous window to restore selection in
---@param prev_mode string  mode string from when open() was called
---@param vis_state VisualState  visual state from capture_visual_state()
local function restore_visual_selection(winid, prev_mode, vis_state)
  local visual_modes = { v = true, V = true, ["\22"] = true }
  if not visual_modes[prev_mode] or not vis_state.anchor or not vis_state.cursor then
    return
  end

  local buf = vim.api.nvim_win_get_buf(winid)
  local al, ac = vis_state.anchor:match("^(%d+),(%d+)$")
  local cl, cc = vis_state.cursor:match("^(%d+),(%d+)$")

  local anchor_line, anchor_col = tonumber(al), tonumber(ac)
  local cursor_line, cursor_col = tonumber(cl), tonumber(cc)
  if not anchor_line or not anchor_col or not cursor_line or not cursor_col then
    return
  end

  local buf_len = vim.api.nvim_buf_line_count(buf)
  -- Validate line numbers are within buffer bounds
  if anchor_line >= 1 and anchor_line <= buf_len and cursor_line >= 1 and cursor_line <= buf_len then
    -- Restore the visual selection: place '< and '> then re-enter visual mode
    vim.api.nvim_buf_set_mark(buf, "<", anchor_line, anchor_col - 1, {})
    vim.api.nvim_buf_set_mark(buf, ">", cursor_line, cursor_col - 1, {})
    vim.cmd("normal! `<" .. prev_mode .. "`>")
  end
end

--- Insert lines without destroying an existing draft: replace when the
--- buffer is empty, otherwise append after a blank separator line.
---@param bufnr integer
---@param lines string[]
---@return integer first_line  1-based line number of the first inserted line
local function insert_lines(bufnr, lines)
  local existing = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local empty = true
  for _, line in ipairs(existing) do
    if line:match("^%s*$") == nil then
      empty = false
    end
  end

  if empty then
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
    return 1
  end

  local to_add = { "" }
  for _, line in ipairs(lines) do
    to_add[#to_add + 1] = line
  end
  vim.api.nvim_buf_set_lines(bufnr, #existing, -1, false, to_add)
  return #existing + 2
end

--- Open (or focus) the briefing floating window.
---@param opts? briefing.OpenOpts
function M.open(opts)
  local bufnr = get_or_create_buf()

  local existing_winid = vim.t.briefing_winid
  local has_existing = existing_winid ~= nil and vim.api.nvim_win_is_valid(existing_winid)
  local current_win = vim.api.nvim_get_current_win()
  local invoking_from_briefing = has_existing and current_win == existing_winid

  -- Remember the caller's window/mode/buffer so close() can restore them.
  -- When re-invoking from the briefing window itself, keep the stored state.
  if not invoking_from_briefing then
    vim.t.briefing_prev_winid = current_win
    vim.t.briefing_prev_mode = vim.api.nvim_get_mode().mode
    vim.t.briefing_prev_bufnr = vim.api.nvim_win_get_buf(current_win)
  end

  -- Capture visual selection state if in visual mode
  local vis_state = { anchor = nil, cursor = nil }
  if not invoking_from_briefing then
    vis_state = capture_visual_state()
    vim.t.briefing_prev_vis_anchor = vis_state.anchor
    vim.t.briefing_prev_vis_cursor = vis_state.cursor
  end

  -- Detect positional context (selection, git hunks, etc.)
  local is_positional = vis_state.anchor ~= nil
  dlog("open: is_positional from visual=" .. tostring(is_positional))
  local fugitive_ctx = nil
  local codediff_ctx = nil

  if not is_positional and not invoking_from_briefing then
    local prev_winid = vim.t.briefing_prev_winid
    local fugitive = require("briefing.context.fugitive")
    fugitive_ctx = prev_winid and fugitive.get_context(prev_winid) or nil
    is_positional = fugitive_ctx ~= nil
    dlog("open: is_positional from fugitive=" .. tostring(is_positional))

    -- Check for codediff.nvim if not a fugitive context
    if not is_positional and prev_winid then
      local codediff = require("briefing.context.codediff")
      codediff_ctx = codediff.get_context(prev_winid)
      is_positional = codediff_ctx ~= nil
      dlog("open: is_positional from codediff=" .. tostring(is_positional))
    end
  end
  dlog("open: final is_positional=" .. tostring(is_positional))

  -- Explicit content/template opts win over auto-inserted context tokens.
  ---@type string[]|nil
  local explicit_lines = nil
  if opts and opts.content ~= nil then
    explicit_lines = vim.split(opts.content, "\n", { plain = true })
  elseif opts and opts.template ~= nil then
    local entry = config.find_template(opts.template)
    if entry then
      explicit_lines = vim.split(entry.content, "\n", { plain = true })
    else
      vim.notify("Briefing: template not found: " .. opts.template, vim.log.levels.WARN)
    end
  end

  local winid
  if has_existing then
    winid = existing_winid
    vim.api.nvim_set_current_win(winid)
  else
    -- Build win_config and allow the user callback to mutate it
    local wc = build_win_config(is_positional)
    if config.options.window.config then
      config.options.window.config(wc)
    end

    -- Open the floating window
    winid = vim.api.nvim_open_win(bufnr, true, wc)
    vim.t.briefing_winid = winid

    -- Window-local options tuned for prose writing (defaults)
    vim.wo[winid].wrap = true
    vim.wo[winid].linebreak = true
    vim.wo[winid].number = true
    vim.wo[winid].relativenumber = false
    vim.wo[winid].signcolumn = "no"
    vim.wo[winid].list = false

    -- Apply user window-option overrides
    local wo = config.options.window.wo or {}
    for k, v in pairs(wo) do
      vim.wo[winid][k] = v
    end

    -- Apply user buffer-option overrides
    local bo = config.options.window.bo or {}
    for k, v in pairs(bo) do
      vim.bo[bufnr][k] = v
    end

    set_keymaps(bufnr)
  end

  -- Explicit opts replace the buffer; auto-inserted tokens preserve drafts.
  if explicit_lines then
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, explicit_lines)
    vim.api.nvim_win_set_cursor(winid, { #explicit_lines, #explicit_lines[#explicit_lines] })
    vim.cmd("startinsert")
  elseif vis_state.anchor then
    -- Auto-insert descriptive text and #selection token (append if a draft exists)
    local prev_winid = vim.t.briefing_prev_winid
    local bufname = prev_winid and vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(prev_winid)) or ""
    local lines
    if bufname ~= "" then
      lines = { "on file: #filepath", "", "#selection", "", "" }
    else
      lines = { "#selection", "", "" }
    end
    local first_line = insert_lines(bufnr, lines)
    vim.api.nvim_win_set_cursor(winid, { first_line + #lines - 1, 0 })
    vim.cmd("startinsert")
  elseif fugitive_ctx then
    -- Insert appropriate token based on fugitive context
    local lines = nil
    if fugitive_ctx.type == "hunk" then
      -- On a diff/hunk line - insert #diff:hunk to get just this hunk
      lines = { "#diff:hunk", "", "" }
    elseif fugitive_ctx.type == "file" then
      -- On a filename line - insert #diff:<filename> to get whole file diff
      lines = { "#diff:" .. fugitive_ctx.path, "", "" }
    elseif fugitive_ctx.type == "diff" then
      -- On a git diff buffer but not on a hunk line - insert #diff
      lines = { "#diff", "", "" }
    end
    if lines then
      local first_line = insert_lines(bufnr, lines)
      vim.api.nvim_win_set_cursor(winid, { first_line + #lines - 1, 0 })
    end
    vim.cmd("startinsert")
  elseif codediff_ctx then
    -- Insert #diff:hunk for codediff context
    local lines = { "#diff:hunk", "", "" }
    local first_line = insert_lines(bufnr, lines)
    vim.api.nvim_win_set_cursor(winid, { first_line + #lines - 1, 0 })
    vim.cmd("startinsert")
  else
    vim.cmd("startinsert")
  end
end

--- Close the floating window, keeping the buffer alive.
function M.close()
  local winid = vim.t.briefing_winid
  if winid and vim.api.nvim_win_is_valid(winid) then
    vim.api.nvim_win_close(winid, false)
  end
  vim.t.briefing_winid = nil

  -- Restore the previous window's mode
  local prev_winid = vim.t.briefing_prev_winid
  local prev_mode = vim.t.briefing_prev_mode
  local vis_state = {
    anchor = vim.t.briefing_prev_vis_anchor,
    cursor = vim.t.briefing_prev_vis_cursor,
  }

  vim.t.briefing_prev_winid = nil
  vim.t.briefing_prev_mode = nil
  vim.t.briefing_prev_bufnr = nil
  vim.t.briefing_prev_vis_anchor = nil
  vim.t.briefing_prev_vis_cursor = nil
  vim.t.briefing_prev_filetype = nil

  if prev_winid and vim.api.nvim_win_is_valid(prev_winid) then
    vim.api.nvim_set_current_win(prev_winid)

    restore_visual_selection(prev_winid, prev_mode, vis_state)

    if prev_mode == "i" or prev_mode == "ic" or prev_mode == "ix" then
      vim.cmd("startinsert")
    else
      vim.cmd("stopinsert")
    end
  end
end

--- Return the window handle that was active before the briefing window opened.
---@return integer|nil
function M.get_prev_winid()
  return vim.t.briefing_prev_winid
end

--- Return the current buffer contents as a single string.
---@return string
function M.get_text()
  local bufnr = vim.t.briefing_bufnr
  if not bufnr or not vim.api.nvim_buf_is_valid(bufnr) then
    return ""
  end
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  return table.concat(lines, "\n")
end

return M
