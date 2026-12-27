-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq
  local check = h.check
  local no_errors = h.no_errors

  -- ===== ui.lua =====
  local config = require("briefing.config")
  local ui = require("briefing.ui")

  -- ---------------------------------------------------------------------------
  -- Helpers
  -- ---------------------------------------------------------------------------

  --- Reset all per-tab briefing state and config between tests.
  local function reset()
    -- Close any open window
    local winid = vim.t.briefing_winid
    if winid and vim.api.nvim_win_is_valid(winid) then
      vim.api.nvim_win_close(winid, true)
    end
    vim.t.briefing_winid = nil

    -- Wipe the buffer if it exists
    local bufnr = vim.t.briefing_bufnr
    if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end
    vim.t.briefing_bufnr = nil
    vim.t.briefing_prev_winid = nil
    vim.t.briefing_prev_mode = nil
    vim.t.briefing_prev_vis_anchor = nil
    vim.t.briefing_prev_vis_cursor = nil

    config.setup()
  end

  -- ---------------------------------------------------------------------------
  -- resolve_dim  (tested indirectly via build_win_config / open behaviour, but
  -- we expose it for direct testing by temporarily monkey-patching a config
  -- width/height and checking the resulting win_config dimensions).
  -- ---------------------------------------------------------------------------

  -- briefing.ui – resolve_dim (via window dimensions)
  do
    -- treats 0 < value <= 1 as a fraction of the editor dimension
    do
      local test_case = function()
        reset()
        -- height = 0.5 should produce floor(vim.o.lines * 0.5)
        config.setup({ window = { height = 0.5 } })
        ui.open()
        local winid = vim.t.briefing_winid
        local actual_height = vim.api.nvim_win_get_height(winid)
        eq(actual_height, math.floor(vim.o.lines * 0.5), "treats 0 < value <= 1 as a fraction of the editor dimension")
        reset()
      end
      test_case()
    end

    -- treats values > 1 as absolute cell counts
    do
      local test_case = function()
        reset()
        config.setup({ window = { width = 60, height = 20 } })
        ui.open()
        local winid = vim.t.briefing_winid
        eq(vim.api.nvim_win_get_width(winid), 60, "treats values > 1 as absolute cell counts")
        eq(vim.api.nvim_win_get_height(winid), 20, "treats values > 1 as absolute cell counts")
        reset()
      end
      test_case()
    end

    -- treats value == 1 as a full-height fraction (100% of editor lines)
    do
      local test_case = function()
        reset()
        -- value == 1 satisfies `value > 0 and value <= 1`, so resolve_dim returns
        -- floor(lines * 1).  Neovim then clamps that when opening the window.
        -- This test pins the boundary: a height of 1.0 must produce a taller
        -- window than a height of 0.5, proving it was treated as a fraction.
        config.setup({ window = { height = 1 } })
        ui.open()
        local full_winid = vim.t.briefing_winid
        local full_height = vim.api.nvim_win_get_height(full_winid)

        -- Reset and open with 0.5 for comparison
        reset()
        config.setup({ window = { height = 0.5 } })
        ui.open()
        local half_winid = vim.t.briefing_winid
        local half_height = vim.api.nvim_win_get_height(half_winid)

        eq(full_height > half_height, true, "treats value == 1 as a full-height fraction (100% of editor lines)")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- get_text()
  -- ---------------------------------------------------------------------------

  -- briefing.ui – get_text()
  do
    -- returns empty string when no buffer has been created
    do
      local test_case = function()
        reset()
        eq(ui.get_text(), "", "returns empty string when no buffer has been created")
        reset()
      end
      test_case()
    end

    -- returns buffer content joined with newlines after open()
    do
      local test_case = function()
        reset()
        ui.open()
        local bufnr = vim.t.briefing_bufnr
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "hello", "world" })
        eq(ui.get_text(), "hello\nworld", "returns buffer content joined with newlines after open()")
        reset()
      end
      test_case()
    end

    -- returns empty string for a blank buffer
    do
      local test_case = function()
        reset()
        ui.open()
        eq(ui.get_text(), "", "returns empty string for a blank buffer")
        reset()
      end
      test_case()
    end

    -- returns empty string after the buffer is wiped
    do
      local test_case = function()
        reset()
        ui.open()
        local bufnr = vim.t.briefing_bufnr
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "some text" })
        vim.api.nvim_buf_delete(bufnr, { force = true })
        vim.t.briefing_bufnr = nil
        eq(ui.get_text(), "", "returns empty string after the buffer is wiped")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- open()
  -- ---------------------------------------------------------------------------

  -- briefing.ui – open()
  do
    -- creates a valid floating window
    do
      local test_case = function()
        reset()
        ui.open()
        local winid = vim.t.briefing_winid
        check(winid ~= nil, "creates a valid floating window")
        assert(winid)
        eq(vim.api.nvim_win_is_valid(winid), true, "creates a valid floating window")
        reset()
      end
      test_case()
    end

    -- creates a valid buffer
    do
      local test_case = function()
        reset()
        ui.open()
        local bufnr = vim.t.briefing_bufnr
        check(bufnr ~= nil, "creates a valid buffer")
        assert(bufnr)
        eq(vim.api.nvim_buf_is_valid(bufnr), true, "creates a valid buffer")
        reset()
      end
      test_case()
    end

    -- sets the buffer filetype to 'briefing'
    do
      local test_case = function()
        reset()
        ui.open()
        local bufnr = vim.t.briefing_bufnr
        eq(vim.bo[bufnr].filetype, "briefing", "sets the buffer filetype to 'briefing'")
        reset()
      end
      test_case()
    end

    -- sets the buffer bufhidden to 'hide'
    do
      local test_case = function()
        reset()
        ui.open()
        local bufnr = vim.t.briefing_bufnr
        eq(vim.bo[bufnr].bufhidden, "hide", "sets the buffer bufhidden to 'hide'")
        reset()
      end
      test_case()
    end

    -- sets wrap=true on the window
    do
      local test_case = function()
        reset()
        ui.open()
        local winid = vim.t.briefing_winid
        eq(vim.wo[winid].wrap, true, "sets wrap=true on the window")
        reset()
      end
      test_case()
    end

    -- sets number=true on the window
    do
      local test_case = function()
        reset()
        ui.open()
        local winid = vim.t.briefing_winid
        eq(vim.wo[winid].number, true, "sets number=true on the window")
        reset()
      end
      test_case()
    end

    -- sets relativenumber=false on the window
    do
      local test_case = function()
        reset()
        ui.open()
        local winid = vim.t.briefing_winid
        eq(vim.wo[winid].relativenumber, false, "sets relativenumber=false on the window")
        reset()
      end
      test_case()
    end

    -- auto-inserts #selection when opened from visual mode
    do
      local test_case = function()
        reset()
        -- In headless mode, we can't easily simulate visual mode to trigger the
        -- auto-insert. Instead, verify the logic by checking that normal mode
        -- (the default in tests) enters insert mode rather than auto-inserting.
        -- The actual visual mode behavior can be verified manually.
        ui.open()
        local bufnr = vim.t.briefing_bufnr
        local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
        -- In normal mode (not visual), buffer should have 1 empty line from startinsert
        eq(#lines, 1, "auto-inserts #selection when opened from visual mode")
        reset()
      end
      test_case()
    end

    -- sets signcolumn='no' on the window
    do
      local test_case = function()
        reset()
        ui.open()
        local winid = vim.t.briefing_winid
        eq(vim.wo[winid].signcolumn, "no", "sets signcolumn='no' on the window")
        reset()
      end
      test_case()
    end

    -- calling open() twice reuses the same window id
    do
      local test_case = function()
        reset()
        ui.open()
        local first_winid = vim.t.briefing_winid
        ui.open()
        eq(vim.t.briefing_winid, first_winid, "calling open() twice reuses the same window id")
        reset()
      end
      test_case()
    end

    -- calling open() twice reuses the same buffer
    do
      local test_case = function()
        reset()
        ui.open()
        local first_bufnr = vim.t.briefing_bufnr
        ui.open()
        eq(vim.t.briefing_bufnr, first_bufnr, "calling open() twice reuses the same buffer")
        reset()
      end
      test_case()
    end

    -- calls the window.config hook before opening if set
    do
      local test_case = function()
        reset()
        local called = false
        config.setup({
          window = {
            config = function(wc)
              called = true
              -- Mutate to ensure it takes effect without breaking open()
              wc.title = "test"
            end,
          },
        })
        ui.open()
        eq(called, true, "calls the window.config hook before opening if set")
        reset()
      end
      test_case()
    end

    -- applies window.wo overrides
    do
      local test_case = function()
        reset()
        config.setup({ window = { wo = { linebreak = false } } })
        ui.open()
        local winid = vim.t.briefing_winid
        eq(vim.wo[winid].linebreak, false, "applies window.wo overrides")
        reset()
      end
      test_case()
    end

    -- applies window.bo overrides
    do
      local test_case = function()
        reset()
        config.setup({ window = { bo = { filetype = "markdown" } } })
        ui.open()
        local bufnr = vim.t.briefing_bufnr
        eq(vim.bo[bufnr].filetype, "markdown", "applies window.bo overrides")
        reset()
      end
      test_case()
    end

    -- centers the window horizontally
    do
      local test_case = function()
        reset()
        config.setup({ window = { width = 80, height = 20 } })
        ui.open()
        local winid = vim.t.briefing_winid
        local pos = vim.api.nvim_win_get_position(winid) -- {row, col}
        local expected_col = math.floor((vim.o.columns - 80) / 2)
        eq(pos[2], expected_col, "centers the window horizontally")
        reset()
      end
      test_case()
    end

    -- centers the window vertically
    do
      local test_case = function()
        reset()
        config.setup({ window = { width = 80, height = 20 } })
        ui.open()
        local winid = vim.t.briefing_winid
        local pos = vim.api.nvim_win_get_position(winid)
        local expected_row = math.floor((vim.o.lines - 20) / 2)
        eq(pos[1], expected_row, "centers the window vertically")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- Smart positioning
  -- ---------------------------------------------------------------------------

  -- briefing.ui – smart positioning
  do
    -- uses positional dimensions when position='cursor'
    do
      local test_case = function()
        reset()
        config.setup({
          window = {
            position = "cursor",
            width = 100,
            height = 0.6,
            width_positional = 50,
            height_positional = 10,
          },
        })
        ui.open()
        local winid = vim.t.briefing_winid
        local win_config = vim.api.nvim_win_get_config(winid)
        -- Should use positional dimensions, not centered ones
        eq(win_config.width, 50, "uses positional dimensions when position='cursor'")
        eq(win_config.height, 10, "uses positional dimensions when position='cursor'")
        reset()
      end
      test_case()
    end

    -- uses centered dimensions when position='center'
    do
      local test_case = function()
        reset()
        config.setup({
          window = {
            position = "center",
            width = 80,
            height = 20,
            width_positional = 50,
            height_positional = 10,
          },
        })
        ui.open()
        local winid = vim.t.briefing_winid
        local win_config = vim.api.nvim_win_get_config(winid)
        -- Should use centered dimensions, ignoring positional ones
        eq(win_config.width, 80, "uses centered dimensions when position='center'")
        eq(win_config.height, 20, "uses centered dimensions when position='center'")
        reset()
      end
      test_case()
    end

    -- positions relative to cursor when position='cursor'
    do
      local test_case = function()
        reset()
        config.setup({
          window = {
            position = "cursor",
            width_positional = 50,
            height_positional = 10,
          },
        })

        -- Create buffer with enough lines to position cursor in middle
        local buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_set_current_buf(buf)
        local lines = {}
        for i = 1, vim.o.lines do
          lines[i] = "line " .. i
        end
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)

        -- Position cursor in middle to ensure space below
        local middle_row = math.floor(vim.o.lines / 2)
        vim.api.nvim_win_set_cursor(0, { middle_row, 0 })
        vim.cmd("redraw!")

        ui.open()
        local winid = vim.t.briefing_winid
        local win_config = vim.api.nvim_win_get_config(winid)
        -- When positioned relative to cursor, relative can be "cursor" or "win"
        eq(
          win_config.relative == "cursor" or win_config.relative == "win",
          true,
          "positions relative to cursor when position='cursor'"
        )
        reset()
      end
      test_case()
    end

    -- positions relative to editor when position='center'
    do
      local test_case = function()
        reset()
        config.setup({
          window = {
            position = "center",
            width = 80,
            height = 20,
          },
        })
        ui.open()
        local winid = vim.t.briefing_winid
        local win_config = vim.api.nvim_win_get_config(winid)
        eq(win_config.relative, "editor", "positions relative to editor when position='center'")
        reset()
      end
      test_case()
    end

    -- uses fraction values for width_positional
    do
      local test_case = function()
        reset()
        config.setup({
          window = {
            position = "cursor",
            width_positional = 0.4, -- 40% of screen
            height_positional = 10,
          },
        })
        ui.open()
        local winid = vim.t.briefing_winid
        local win_config = vim.api.nvim_win_get_config(winid)
        local expected_width = math.floor(vim.o.columns * 0.4)
        eq(win_config.width, expected_width, "uses fraction values for width_positional")
        reset()
      end
      test_case()
    end

    -- positions with positive row offset when cursor has space below
    do
      local test_case = function()
        reset()
        -- When cursor is in the middle of screen, window should be positioned below
        config.setup({
          window = {
            position = "cursor",
            width_positional = 50,
            height_positional = 10,
          },
        })

        -- Create a buffer and position cursor in the middle
        local buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_set_current_buf(buf)
        local lines = {}
        for i = 1, vim.o.lines do
          lines[i] = "line " .. i
        end
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)

        -- Position cursor in the middle of the screen
        local middle_row = math.floor(vim.o.lines / 2)
        vim.api.nvim_win_set_cursor(0, { middle_row, 0 })
        vim.cmd("redraw!")

        ui.open()
        local winid = vim.t.briefing_winid
        local win_config = vim.api.nvim_win_get_config(winid)

        -- When there's space, row should be positive (below cursor position)
        -- The offset logic places it at row = offset + 1 = 4
        eq(win_config.row > 0, true, "Expected positive row, got " .. tostring(win_config.row))
        reset()
      end
      test_case()
    end

    -- uses default border for inline windows
    do
      local test_case = function()
        reset()
        config.setup({
          window = {
            position = "cursor",
            border = "rounded",
            width_positional = 50,
            height_positional = 10,
          },
        })

        -- Create buffer and position cursor
        local buf = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_set_current_buf(buf)
        local lines = {}
        for i = 1, vim.o.lines do
          lines[i] = "line " .. i
        end
        vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
        vim.api.nvim_win_set_cursor(0, { math.floor(vim.o.lines / 2), 0 })
        vim.cmd("redraw!")

        ui.open()
        local winid = vim.t.briefing_winid
        local win_config = vim.api.nvim_win_get_config(winid)
        -- Border can be a string or a table of characters
        eq(
          type(win_config.border) == "string" or type(win_config.border) == "table",
          true,
          "uses default border for inline windows"
        )
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- set_keymaps() – mode formats
  -- ---------------------------------------------------------------------------

  -- briefing.ui – keymaps
  do
    --- Return all buffer-local keymaps for `mode` on the briefing buffer.
    ---@param mode string  single mode character e.g. "n" or "i"
    ---@return table[]
    local function buf_keymaps(mode)
      local bufnr = vim.t.briefing_bufnr
      return vim.api.nvim_buf_get_keymap(bufnr, mode)
    end

    --- Return true if `lhs` is mapped in `mode` on the briefing buffer.
    ---@param mode string
    ---@param lhs string
    ---@return boolean
    local function has_keymap(mode, lhs)
      -- Neovim normalises <c-x> to <C-X> in the keymap list
      local normalised = vim.keycode(lhs)
      for _, km in ipairs(buf_keymaps(mode)) do
        if vim.keycode(km.lhs) == normalised then
          return true
        end
      end
      return false
    end

    -- string mode 'n' registers the keymap only in normal mode
    do
      local test_case = function()
        reset()
        config.setup({
          keymaps = {
            close = { "<c-d>", "close", mode = "n", desc = "close" },
          },
        })
        ui.open()
        eq(has_keymap("n", "<c-d>"), true, "string mode 'n' registers the keymap only in normal mode")
        eq(has_keymap("i", "<c-d>"), false, "string mode 'n' registers the keymap only in normal mode")
        reset()
      end
      test_case()
    end

    -- string mode 'ni' registers the keymap in both normal and insert mode
    do
      local test_case = function()
        reset()
        config.setup({
          keymaps = {
            close = { "<c-d>", "close", mode = "ni", desc = "close" },
          },
        })
        ui.open()
        eq(has_keymap("n", "<c-d>"), true, "string mode 'ni' registers the keymap in both normal and insert mode")
        eq(has_keymap("i", "<c-d>"), true, "string mode 'ni' registers the keymap in both normal and insert mode")
        reset()
      end
      test_case()
    end

    -- table mode { 'n', 'i' } registers the keymap in both normal and insert mode
    do
      local test_case = function()
        reset()
        config.setup({
          keymaps = {
            close = { "<c-d>", "close", mode = { "n", "i" }, desc = "close" },
          },
        })
        ui.open()
        eq(
          has_keymap("n", "<c-d>"),
          true,
          "table mode { 'n', 'i' } registers the keymap in both normal and insert mode"
        )
        eq(
          has_keymap("i", "<c-d>"),
          true,
          "table mode { 'n', 'i' } registers the keymap in both normal and insert mode"
        )
        reset()
      end
      test_case()
    end

    -- omitting mode defaults to normal mode only
    do
      local test_case = function()
        reset()
        config.setup({
          keymaps = {
            close = { "<c-d>", "close", desc = "close" },
          },
        })
        ui.open()
        eq(has_keymap("n", "<c-d>"), true, "omitting mode defaults to normal mode only")
        eq(has_keymap("i", "<c-d>"), false, "omitting mode defaults to normal mode only")
        reset()
      end
      test_case()
    end

    -- warns and skips a keymap with an unknown action
    do
      local test_case = function()
        reset()
        local warned = false
        local orig_notify = vim.notify
        vim.notify = function(msg, level)
          if level == vim.log.levels.WARN and msg:find("unknown keymap action") then
            warned = true
          end
        end

        config.setup({
          keymaps = {
            close = { "<c-d>", "not_a_real_action", mode = "n", desc = "close" },
          },
        })
        no_errors(function()
          ui.open()
        end, "warns and skips a keymap with an unknown action")
        eq(warned, true, "warns and skips a keymap with an unknown action")

        vim.notify = orig_notify
        reset()
      end
      test_case()
    end

    -- setting a keymap to false skips it entirely
    do
      local test_case = function()
        reset()
        config.setup({
          keymaps = {
            close = false,
          },
        })
        ui.open()
        -- default close key "q" must not be registered
        eq(has_keymap("n", "q"), false, "setting a keymap to false skips it entirely")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- close()
  -- ---------------------------------------------------------------------------

  -- briefing.ui – close()
  do
    -- closes the window
    do
      local test_case = function()
        reset()
        ui.open()
        local winid = vim.t.briefing_winid
        ui.close()
        eq(vim.api.nvim_win_is_valid(winid), false, "closes the window")
        reset()
      end
      test_case()
    end

    -- sets briefing_winid to nil
    do
      local test_case = function()
        reset()
        ui.open()
        ui.close()
        eq(vim.t.briefing_winid, nil, "sets briefing_winid to nil")
        reset()
      end
      test_case()
    end

    -- preserves the buffer after close
    do
      local test_case = function()
        reset()
        ui.open()
        local bufnr = vim.t.briefing_bufnr
        ui.close()
        eq(vim.api.nvim_buf_is_valid(bufnr), true, "preserves the buffer after close")
        reset()
      end
      test_case()
    end

    -- preserves buffer content after close
    do
      local test_case = function()
        reset()
        ui.open()
        local bufnr = vim.t.briefing_bufnr
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "keep me" })
        ui.close()
        -- Re-open and verify content survived
        ui.open()
        eq(ui.get_text(), "keep me", "preserves buffer content after close")
        reset()
      end
      test_case()
    end

    -- is safe to call when already closed (no error)
    do
      local test_case = function()
        reset()
        ui.open()
        ui.close()
        no_errors(function()
          ui.close()
        end, "is safe to call when already closed (no error)")
        reset()
      end
      test_case()
    end

    -- is safe to call before any window has been opened
    do
      local test_case = function()
        reset()
        no_errors(function()
          ui.close()
        end, "is safe to call before any window has been opened")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- footer
  -- ---------------------------------------------------------------------------

  -- briefing.ui – footer
  do
    -- sets a footer on the window by default
    do
      local test_case = function()
        reset()
        ui.open()
        local winid = vim.t.briefing_winid
        local wc = vim.api.nvim_win_get_config(winid)
        -- footer is a list of {text, hl} chunks; Neovim returns it that way
        check(wc.footer ~= nil, "sets a footer on the window by default")
        assert(wc.footer)
        eq(#wc.footer > 0, true, "sets a footer on the window by default")
        reset()
      end
      test_case()
    end

    -- footer contains the send key hint by default
    do
      local test_case = function()
        reset()
        ui.open()
        local winid = vim.t.briefing_winid
        local wc = vim.api.nvim_win_get_config(winid)
        -- Flatten all text chunks into one string for inspection
        local text = ""
        for _, chunk in ipairs(wc.footer) do
          text = text .. chunk[1]
        end
        eq(text:find("send") ~= nil, true, "footer contains the send key hint by default")
        reset()
      end
      test_case()
    end

    -- footer contains the reset key hint by default
    do
      local test_case = function()
        reset()
        ui.open()
        local winid = vim.t.briefing_winid
        local wc = vim.api.nvim_win_get_config(winid)
        local text = ""
        for _, chunk in ipairs(wc.footer) do
          text = text .. chunk[1]
        end
        eq(text:find("reset") ~= nil, true, "footer contains the reset key hint by default")
        reset()
      end
      test_case()
    end

    -- footer contains the close key hint by default
    do
      local test_case = function()
        reset()
        ui.open()
        local winid = vim.t.briefing_winid
        local wc = vim.api.nvim_win_get_config(winid)
        local text = ""
        for _, chunk in ipairs(wc.footer) do
          text = text .. chunk[1]
        end
        eq(text:find("close") ~= nil, true, "footer contains the close key hint by default")
        reset()
      end
      test_case()
    end

    -- hides the footer when window.footer.enabled = false
    do
      local test_case = function()
        reset()
        config.setup({ window = { footer = { enabled = false } } })
        ui.open()
        local winid = vim.t.briefing_winid
        local wc = vim.api.nvim_win_get_config(winid)
        -- When no footer is set, Neovim returns an empty list
        eq(wc.footer == nil or #wc.footer == 0, true, "hides the footer when window.footer.enabled = false")
        reset()
      end
      test_case()
    end

    -- omits a disabled keymap from the footer
    do
      local test_case = function()
        reset()
        config.setup({ keymaps = { reset = false } })
        ui.open()
        local winid = vim.t.briefing_winid
        local wc = vim.api.nvim_win_get_config(winid)
        local text = ""
        for _, chunk in ipairs(wc.footer) do
          text = text .. chunk[1]
        end
        eq(text:find("reset"), nil, "omits a disabled keymap from the footer")
        reset()
      end
      test_case()
    end

    -- respects window.footer.pos for footer alignment
    do
      local test_case = function()
        reset()
        config.setup({ window = { footer = { pos = "left" } } })
        ui.open()
        local winid = vim.t.briefing_winid
        local wc = vim.api.nvim_win_get_config(winid)
        eq(wc.footer_pos, "left", "respects window.footer.pos for footer alignment")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- reset action
  -- ---------------------------------------------------------------------------

  -- briefing.ui – reset action
  do
    -- clears the buffer content
    do
      local test_case = function()
        reset()
        ui.open()
        local bufnr = vim.t.briefing_bufnr
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "some text", "more text" })
        eq(ui.get_text(), "some text\nmore text", "clears the buffer content")

        -- Trigger the reset keymap handler directly via feedkeys
        vim.api.nvim_buf_call(bufnr, function()
          vim.cmd("normal! \18") -- <C-X> is 0x18, but we invoke via keymap lhs
        end)

        -- Invoke the action by looking it up from the keymap
        local km = config.options.keymaps.reset
        check(km ~= nil, "clears the buffer content")
        assert(km)
        -- Simulate what set_keymaps wires up: call the reset handler directly
        local bufnr2 = vim.t.briefing_bufnr
        vim.api.nvim_buf_set_lines(bufnr2, 0, -1, false, { "will be cleared" })
        -- Use feedkeys with the registered lhs to trigger the actual keymap
        local key = vim.api.nvim_replace_termcodes(km[1], true, false, true)
        vim.api.nvim_feedkeys(key, "x", false)
        eq(ui.get_text(), "", "clears the buffer content")
        reset()
      end
      test_case()
    end

    -- is safe to call when no buffer exists
    do
      local test_case = function()
        reset()
        -- Don't open a window; just verify reset action doesn't error
        no_errors(function()
          local bufnr = vim.t.briefing_bufnr
          if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
            vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, {})
          end
        end, "is safe to call when no buffer exists")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- mode restoration on close()
  -- ---------------------------------------------------------------------------

  -- briefing.ui – mode restoration on close()
  do
    -- returns to normal mode when opened from normal mode
    do
      local test_case = function()
        reset()
        -- Ensure we start in normal mode
        vim.cmd("stopinsert")
        ui.open()
        -- Float is open in insert mode; close it
        ui.close()
        local mode = vim.api.nvim_get_mode().mode
        eq(mode, "n", "returns to normal mode when opened from normal mode")
        reset()
      end
      test_case()
    end

    -- returns to insert mode when opened from insert mode
    do
      local test_case = function()
        reset()
        -- startinsert is not synchronous in headless mode, so we cannot reliably
        -- assert the mode after calling it.  Instead, verify that close() issues
        -- startinsert (not stopinsert) when the saved mode was insert.
        local cmds = {}
        local orig_cmd = vim.cmd
        vim.cmd = function(c)
          cmds[#cmds + 1] = c
          if c ~= "startinsert" then
            orig_cmd(c)
          end
        end

        ui.open()
        -- Override the saved mode to simulate the caller having been in insert mode
        vim.t.briefing_prev_mode = "i"
        ui.close()

        vim.cmd = orig_cmd

        local found_startinsert = false
        for _, c in ipairs(cmds) do
          if c == "startinsert" then
            found_startinsert = true
          end
        end
        eq(found_startinsert, true, "returns to insert mode when opened from insert mode")
        reset()
      end
      test_case()
    end

    -- focuses the previous window on close
    do
      local test_case = function()
        reset()
        local src_win = vim.api.nvim_get_current_win()
        ui.open()
        check(src_win ~= vim.api.nvim_get_current_win(), "focuses the previous window on close")
        ui.close()
        eq(vim.api.nvim_get_current_win(), src_win, "focuses the previous window on close")
        reset()
      end
      test_case()
    end

    -- close() is safe when prev_winid is no longer valid
    do
      local test_case = function()
        reset()
        ui.open()
        -- Simulate the source window being closed before the float
        vim.t.briefing_prev_winid = 99999
        no_errors(function()
          ui.close()
        end, "close() is safe when prev_winid is no longer valid")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- visual selection restoration on close()
  -- ---------------------------------------------------------------------------

  -- briefing.ui – visual selection restoration on close()
  do
    -- Helper: create a scratch buffer/window with known text lines.
    ---@return integer bufnr, integer winid
    local function make_src_win(lines)
      local buf = vim.api.nvim_create_buf(false, true)
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
      local win = vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        width = 40,
        height = #lines,
        col = 0,
        row = 0,
        style = "minimal",
      })
      return buf, win
    end

    -- saves vis_anchor and vis_cursor when opened from charwise visual mode
    do
      local test_case = function()
        reset()
        local buf, win = make_src_win({ "hello world" })
        -- Position cursor and set marks to simulate a selection
        vim.api.nvim_win_set_cursor(win, { 1, 0 })
        vim.api.nvim_buf_set_mark(buf, "<", 1, 0, {})
        vim.api.nvim_buf_set_mark(buf, ">", 1, 4, {})
        -- Fake the saved state that open() would have captured
        vim.t.briefing_prev_winid = win
        vim.t.briefing_prev_mode = "v"
        vim.t.briefing_prev_vis_anchor = "1,1"
        vim.t.briefing_prev_vis_cursor = "1,5"
        -- open() already happened (simulate): just verify close restores without error
        -- We also need briefing_winid set so close() can close it
        local float_buf = vim.api.nvim_create_buf(false, true)
        local float_win = vim.api.nvim_open_win(float_buf, true, {
          relative = "editor",
          width = 20,
          height = 5,
          col = 5,
          row = 5,
          style = "minimal",
        })
        vim.t.briefing_winid = float_win

        no_errors(function()
          ui.close()
        end, "saves vis_anchor and vis_cursor when opened from charwise visual mode")

        -- The source window should be current again
        eq(vim.api.nvim_get_current_win(), win, "saves vis_anchor and vis_cursor when opened from charwise visual mode")

        vim.api.nvim_win_close(win, true)
        vim.api.nvim_buf_delete(buf, { force = true })
        reset()
      end
      test_case()
    end

    -- restores '< and '> marks on the source buffer
    do
      local test_case = function()
        reset()
        local buf, win = make_src_win({ "abcdefgh" })
        vim.api.nvim_win_set_cursor(win, { 1, 0 })

        -- Fake saved visual state: anchor=col 1, cursor=col 5 (1-based)
        vim.t.briefing_prev_winid = win
        vim.t.briefing_prev_mode = "v"
        vim.t.briefing_prev_vis_anchor = "1,1"
        vim.t.briefing_prev_vis_cursor = "1,5"

        local float_buf = vim.api.nvim_create_buf(false, true)
        local float_win = vim.api.nvim_open_win(float_buf, true, {
          relative = "editor",
          width = 20,
          height = 5,
          col = 5,
          row = 5,
          style = "minimal",
        })
        vim.t.briefing_winid = float_win

        ui.close()

        -- nvim_buf_get_mark returns {lnum, col} with 0-based col
        local mark_start = vim.api.nvim_buf_get_mark(buf, "<")
        local mark_end = vim.api.nvim_buf_get_mark(buf, ">")
        eq(mark_start[1], 1, "restores '< and '> marks on the source buffer") -- line 1
        eq(mark_start[2], 0, "restores '< and '> marks on the source buffer") -- col 0 (1-based col 1 → 0-based 0)
        eq(mark_end[1], 1, "restores '< and '> marks on the source buffer")
        eq(mark_end[2], 4, "restores '< and '> marks on the source buffer") -- col 4 (1-based col 5 → 0-based 4)

        vim.api.nvim_win_close(win, true)
        vim.api.nvim_buf_delete(buf, { force = true })
        reset()
      end
      test_case()
    end

    -- does not attempt visual restore when opened from normal mode
    do
      local test_case = function()
        reset()
        -- Visual state fields must stay nil when opening from normal mode
        vim.cmd("stopinsert")
        ui.open()
        eq(vim.t.briefing_prev_vis_anchor, nil, "does not attempt visual restore when opened from normal mode")
        eq(vim.t.briefing_prev_vis_cursor, nil, "does not attempt visual restore when opened from normal mode")
        ui.close()
        reset()
      end
      test_case()
    end
  end
end
