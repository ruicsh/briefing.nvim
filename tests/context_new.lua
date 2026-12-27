-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq

  -- ===== context_new.lua =====
  local config = require("briefing.config")

  -- ---------------------------------------------------------------------------
  -- Helpers
  -- ---------------------------------------------------------------------------

  local function reset()
    config.setup()
    package.loaded["briefing.context"] = nil
    package.loaded["briefing.context.selection"] = nil
    package.loaded["briefing.context.diagnostics"] = nil
    package.loaded["briefing.context.diff"] = nil
    package.loaded["briefing.context.file"] = nil
    package.loaded["briefing.context.quickfix"] = nil
    vim.t.briefing_prev_vis_anchor = nil
    vim.t.briefing_prev_vis_cursor = nil
  end

  -- ---------------------------------------------------------------------------
  -- context/init.lua — resolve() delegation for new tokens
  -- ---------------------------------------------------------------------------

  -- briefing.context.resolve() new tokens
  do
    ---@type any
    local context

    -- delegates #selection to selection.resolve()
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local called = false
        package.loaded["briefing.context.selection"] = {
          resolve = function()
            called = true
            return "sel"
          end,
        }
        local token = { type = "context", name = "selection", suboption = nil, raw = "#selection" }
        local result = context.resolve(token, nil)
        eq(result, "sel", "delegates #selection to selection.resolve()")
        eq(called, true, "delegates #selection to selection.resolve()")
        reset()
      end
      test_case()
    end

    -- delegates #diagnostics to diagnostics.resolve()
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local called_sub = nil
        package.loaded["briefing.context.diagnostics"] = {
          resolve = function(sub)
            called_sub = sub
            return "diags"
          end,
        }
        local token = { type = "context", name = "diagnostics", suboption = "all", raw = "#diagnostics:all" }
        local result = context.resolve(token, nil)
        eq(result, "diags", "delegates #diagnostics to diagnostics.resolve()")
        eq(called_sub, "all", "delegates #diagnostics to diagnostics.resolve()")
        reset()
      end
      test_case()
    end

    -- delegates #diff to diff.resolve()
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local called_sub = nil
        package.loaded["briefing.context.diff"] = {
          resolve = function(sub)
            called_sub = sub
            return "diffout"
          end,
        }
        local token = { type = "context", name = "diff", suboption = "staged", raw = "#diff:staged" }
        local result = context.resolve(token, nil)
        eq(result, "diffout", "delegates #diff to diff.resolve()")
        eq(called_sub, "staged", "delegates #diff to diff.resolve()")
        reset()
      end
      test_case()
    end

    -- delegates #file to file.resolve()
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local called_path = nil
        package.loaded["briefing.context.file"] = {
          resolve = function(path)
            called_path = path
            return "filecontent"
          end,
        }
        local token = { type = "context", name = "file", suboption = "src/foo.lua", raw = "#file:src/foo.lua" }
        local result = context.resolve(token, nil)
        eq(result, "filecontent", "delegates #file to file.resolve()")
        eq(called_path, "src/foo.lua", "delegates #file to file.resolve()")
        reset()
      end
      test_case()
    end

    -- delegates #quickfix to quickfix.resolve()
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local called = false
        package.loaded["briefing.context.quickfix"] = {
          resolve = function()
            called = true
            return "qfout"
          end,
        }
        local token = { type = "context", name = "quickfix", suboption = nil, raw = "#quickfix" }
        local result = context.resolve(token, nil)
        eq(result, "qfout", "delegates #quickfix to quickfix.resolve()")
        eq(called, true, "delegates #quickfix to quickfix.resolve()")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- context/selection.lua
  -- ---------------------------------------------------------------------------

  -- briefing.context.selection.resolve()
  do
    ---@type any
    local selection_resolver
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid

    -- returns empty string and warns when register z is empty
    do
      local test_case = function()
        package.loaded["briefing.context.selection"] = nil
        selection_resolver = require("briefing.context.selection")

        -- Create a scratch buffer with known content
        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.bo[test_bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, {
          "local a = 1",
          "local b = 2",
          "local c = 3",
        })

        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 20,
          height = 3,
          col = 0,
          row = 0,
          style = "minimal",
        })

        vim.t.briefing_prev_vis_anchor = nil
        vim.t.briefing_prev_vis_cursor = nil
        vim.t.briefing_prev_filetype = "lua"
        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        -- Clear captured selection
        vim.t.briefing_selection = nil

        local result = selection_resolver.resolve()

        vim.notify = orig
        eq(result, "", "returns empty string and warns when register z is empty")
        eq(notified_level, vim.log.levels.WARN, "returns empty string and warns when register z is empty")
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        -- Clear captured selection
        vim.t.briefing_selection = nil
        vim.t.briefing_prev_filetype = nil
        package.loaded["briefing.context.selection"] = nil
      end
      test_case()
    end

    -- returns selected content wrapped in a fenced code block
    do
      local test_case = function()
        package.loaded["briefing.context.selection"] = nil
        selection_resolver = require("briefing.context.selection")

        -- Create a scratch buffer with known content
        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.bo[test_bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, {
          "local a = 1",
          "local b = 2",
          "local c = 3",
        })

        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 20,
          height = 3,
          col = 0,
          row = 0,
          style = "minimal",
        })

        vim.t.briefing_prev_vis_anchor = nil
        vim.t.briefing_prev_vis_cursor = nil
        vim.t.briefing_prev_filetype = "lua"
        -- Set captured selection with simulated selection content
        vim.t.briefing_selection = "local a = 1\nlocal b = 2"

        local result = selection_resolver.resolve()
        eq(result:find("```lua") ~= nil, true, "returns selected content wrapped in a fenced code block")
        eq(result:find("local a = 1") ~= nil, true, "returns selected content wrapped in a fenced code block")
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        -- Clear captured selection
        vim.t.briefing_selection = nil
        vim.t.briefing_prev_filetype = nil
        package.loaded["briefing.context.selection"] = nil
      end
      test_case()
    end

    -- includes the filetype in the fenced code block header
    do
      local test_case = function()
        package.loaded["briefing.context.selection"] = nil
        selection_resolver = require("briefing.context.selection")

        -- Create a scratch buffer with known content
        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.bo[test_bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, {
          "local a = 1",
          "local b = 2",
          "local c = 3",
        })

        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 20,
          height = 3,
          col = 0,
          row = 0,
          style = "minimal",
        })

        vim.t.briefing_prev_vis_anchor = nil
        vim.t.briefing_prev_vis_cursor = nil
        vim.t.briefing_prev_filetype = "lua"
        vim.t.briefing_selection = "local a = 1"

        local result = selection_resolver.resolve()
        eq(result:find("```lua") ~= nil, true, "includes the filetype in the fenced code block header")
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        -- Clear captured selection
        vim.t.briefing_selection = nil
        vim.t.briefing_prev_filetype = nil
        package.loaded["briefing.context.selection"] = nil
      end
      test_case()
    end

    -- strips trailing newline from yanked content
    do
      local test_case = function()
        package.loaded["briefing.context.selection"] = nil
        selection_resolver = require("briefing.context.selection")

        -- Create a scratch buffer with known content
        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.bo[test_bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, {
          "local a = 1",
          "local b = 2",
          "local c = 3",
        })

        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 20,
          height = 3,
          col = 0,
          row = 0,
          style = "minimal",
        })

        vim.t.briefing_prev_vis_anchor = nil
        vim.t.briefing_prev_vis_cursor = nil
        vim.t.briefing_prev_filetype = "lua"
        -- Yank adds a trailing newline, verify it's stripped
        vim.t.briefing_selection = "local a = 1\n"

        local result = selection_resolver.resolve()
        -- Should have exactly one newline (between header and content) plus closing fence
        eq(result:find("```lua\nlocal a = 1\n```") ~= nil, true, "strips trailing newline from yanked content")
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        -- Clear captured selection
        vim.t.briefing_selection = nil
        vim.t.briefing_prev_filetype = nil
        package.loaded["briefing.context.selection"] = nil
      end
      test_case()
    end

    -- handles multi-line selection
    do
      local test_case = function()
        package.loaded["briefing.context.selection"] = nil
        selection_resolver = require("briefing.context.selection")

        -- Create a scratch buffer with known content
        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.bo[test_bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, {
          "local a = 1",
          "local b = 2",
          "local c = 3",
        })

        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 20,
          height = 3,
          col = 0,
          row = 0,
          style = "minimal",
        })

        vim.t.briefing_prev_vis_anchor = nil
        vim.t.briefing_prev_vis_cursor = nil
        vim.t.briefing_prev_filetype = "lua"
        vim.t.briefing_selection = "line one\nline two\nline three"

        local result = selection_resolver.resolve()
        eq(result:find("line one") ~= nil, true, "handles multi-line selection")
        eq(result:find("line two") ~= nil, true, "handles multi-line selection")
        eq(result:find("line three") ~= nil, true, "handles multi-line selection")
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        -- Clear captured selection
        vim.t.briefing_selection = nil
        vim.t.briefing_prev_filetype = nil
        package.loaded["briefing.context.selection"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- context/diagnostics.lua
  -- ---------------------------------------------------------------------------

  -- briefing.context.diagnostics.resolve()
  do
    ---@type any
    local diag_resolver
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid

    -- returns empty string and warns when no diagnostics in buffer
    do
      local test_case = function()
        package.loaded["briefing.context.diagnostics"] = nil
        diag_resolver = require("briefing.context.diagnostics")

        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_name(test_bufnr, "/tmp/briefing_diag_test.lua")
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, { "local x = nil" })

        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 20,
          height = 1,
          col = 0,
          row = 0,
          style = "minimal",
        })

        -- Clear any pre-existing diagnostics on this buffer
        vim.diagnostic.reset(nil, test_bufnr)
        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        local result = diag_resolver.resolve(nil, test_winid)

        vim.notify = orig
        eq(result, "", "returns empty string and warns when no diagnostics in buffer")
        eq(notified_level, vim.log.levels.WARN, "returns empty string and warns when no diagnostics in buffer")
        vim.diagnostic.reset(nil, test_bufnr)
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        package.loaded["briefing.context.diagnostics"] = nil
      end
      test_case()
    end

    -- returns formatted diagnostics for the buffer
    do
      local test_case = function()
        package.loaded["briefing.context.diagnostics"] = nil
        diag_resolver = require("briefing.context.diagnostics")

        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_name(test_bufnr, "/tmp/briefing_diag_test.lua")
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, { "local x = nil" })

        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 20,
          height = 1,
          col = 0,
          row = 0,
          style = "minimal",
        })

        -- Clear any pre-existing diagnostics on this buffer
        vim.diagnostic.reset(nil, test_bufnr)
        vim.diagnostic.set(vim.api.nvim_create_namespace("briefing_test"), test_bufnr, {
          {
            lnum = 0,
            col = 0,
            message = "test error",
            severity = vim.diagnostic.severity.ERROR,
          },
        })

        local result = diag_resolver.resolve(nil, test_winid)
        eq(result:find("ERROR") ~= nil, true, "returns formatted diagnostics for the buffer")
        eq(result:find("test error") ~= nil, true, "returns formatted diagnostics for the buffer")
        vim.diagnostic.reset(nil, test_bufnr)
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        package.loaded["briefing.context.diagnostics"] = nil
      end
      test_case()
    end

    -- includes file path header
    do
      local test_case = function()
        package.loaded["briefing.context.diagnostics"] = nil
        diag_resolver = require("briefing.context.diagnostics")

        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_name(test_bufnr, "/tmp/briefing_diag_test.lua")
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, { "local x = nil" })

        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 20,
          height = 1,
          col = 0,
          row = 0,
          style = "minimal",
        })

        -- Clear any pre-existing diagnostics on this buffer
        vim.diagnostic.reset(nil, test_bufnr)
        vim.diagnostic.set(vim.api.nvim_create_namespace("briefing_test2"), test_bufnr, {
          { lnum = 0, col = 0, message = "err", severity = vim.diagnostic.severity.ERROR },
        })

        local result = diag_resolver.resolve("buffer", test_winid)
        eq(result:find("Diagnostics:") ~= nil, true, "includes file path header")
        vim.diagnostic.reset(nil, test_bufnr)
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        package.loaded["briefing.context.diagnostics"] = nil
      end
      test_case()
    end

    -- treats nil suboption the same as 'buffer'
    do
      local test_case = function()
        package.loaded["briefing.context.diagnostics"] = nil
        diag_resolver = require("briefing.context.diagnostics")

        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_name(test_bufnr, "/tmp/briefing_diag_test.lua")
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, { "local x = nil" })

        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 20,
          height = 1,
          col = 0,
          row = 0,
          style = "minimal",
        })

        -- Clear any pre-existing diagnostics on this buffer
        vim.diagnostic.reset(nil, test_bufnr)
        vim.diagnostic.set(vim.api.nvim_create_namespace("briefing_test3"), test_bufnr, {
          { lnum = 0, col = 0, message = "warn msg", severity = vim.diagnostic.severity.WARN },
        })
        local r_nil = diag_resolver.resolve(nil, test_winid)
        local r_buf = diag_resolver.resolve("buffer", test_winid)
        eq(r_buf, r_nil, "treats nil suboption the same as 'buffer'")
        vim.diagnostic.reset(nil, test_bufnr)
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        package.loaded["briefing.context.diagnostics"] = nil
      end
      test_case()
    end

    -- resolve(:all) returns empty string and warns when no diagnostics anywhere
    do
      local test_case = function()
        package.loaded["briefing.context.diagnostics"] = nil
        diag_resolver = require("briefing.context.diagnostics")

        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_name(test_bufnr, "/tmp/briefing_diag_test.lua")
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, { "local x = nil" })

        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 20,
          height = 1,
          col = 0,
          row = 0,
          style = "minimal",
        })

        -- Clear any pre-existing diagnostics on this buffer
        vim.diagnostic.reset(nil, test_bufnr)
        -- Make sure there are no diagnostics at all
        vim.diagnostic.reset()

        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        local result = diag_resolver.resolve("all", test_winid)

        vim.notify = orig
        eq(result, "", "resolve(:all) returns empty string and warns when no diagnostics anywhere")
        eq(
          notified_level,
          vim.log.levels.WARN,
          "resolve(:all) returns empty string and warns when no diagnostics anywhere"
        )
        vim.diagnostic.reset(nil, test_bufnr)
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        package.loaded["briefing.context.diagnostics"] = nil
      end
      test_case()
    end

    -- resolve(:all) returns 'workspace' header
    do
      local test_case = function()
        package.loaded["briefing.context.diagnostics"] = nil
        diag_resolver = require("briefing.context.diagnostics")

        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_name(test_bufnr, "/tmp/briefing_diag_test.lua")
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, { "local x = nil" })

        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 20,
          height = 1,
          col = 0,
          row = 0,
          style = "minimal",
        })

        -- Clear any pre-existing diagnostics on this buffer
        vim.diagnostic.reset(nil, test_bufnr)
        vim.diagnostic.set(vim.api.nvim_create_namespace("briefing_test4"), test_bufnr, {
          { lnum = 0, col = 0, message = "global err", severity = vim.diagnostic.severity.ERROR },
        })

        local result = diag_resolver.resolve("all", test_winid)
        eq(result:find("Diagnostics: workspace") ~= nil, true, "resolve(:all) returns 'workspace' header")
        eq(result:find("global err") ~= nil, true, "resolve(:all) returns 'workspace' header")
        vim.diagnostic.reset(nil, test_bufnr)
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        package.loaded["briefing.context.diagnostics"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- context/diff.lua
  -- ---------------------------------------------------------------------------

  -- briefing.context.diff.resolve()
  do
    ---@type any
    local diff_resolver
    ---@type any
    local orig_system

    local function stub_system(stdout, code, stderr)
      vim.system = function()
        return {
          wait = function()
            return { code = code, stdout = stdout, stderr = stderr or "" }
          end,
        }
      end
    end

    -- resolve(nil) returns buffer diff wrapped in a diff block
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_system = vim.system
        local bufnr = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_name(bufnr, vim.fn.getcwd() .. "/test.lua")
        local winid = vim.api.nvim_open_win(bufnr, false, {
          relative = "editor",
          width = 10,
          height = 10,
          col = 0,
          row = 0,
          style = "minimal",
        })
        stub_system("buffer diff content\n", 0)
        local result = diff_resolver.resolve(nil, winid)
        vim.api.nvim_win_close(winid, true)
        vim.api.nvim_buf_delete(bufnr, { force = true })
        eq(result:find("```diff") ~= nil, true, "resolve(nil) returns buffer diff wrapped in a diff block")
        eq(result:find("buffer diff content") ~= nil, true, "resolve(nil) returns buffer diff wrapped in a diff block")
        vim.system = orig_system
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- resolve('buffer') behaves the same as resolve(nil)
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_system = vim.system
        local bufnr = vim.api.nvim_create_buf(false, true)
        vim.api.nvim_buf_set_name(bufnr, vim.fn.getcwd() .. "/test.lua")
        local winid = vim.api.nvim_open_win(bufnr, false, {
          relative = "editor",
          width = 10,
          height = 10,
          col = 0,
          row = 0,
          style = "minimal",
        })
        stub_system("buffer diff\n", 0)
        local r_nil = diff_resolver.resolve(nil, winid)
        stub_system("buffer diff\n", 0)
        local r_buf = diff_resolver.resolve("buffer", winid)
        vim.api.nvim_win_close(winid, true)
        vim.api.nvim_buf_delete(bufnr, { force = true })
        eq(r_buf, r_nil, "resolve('buffer') behaves the same as resolve(nil)")
        vim.system = orig_system
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- resolve('staged') returns staged diff wrapped in a diff block
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_system = vim.system
        stub_system("staged diff\n", 0)
        local result = diff_resolver.resolve("staged")
        eq(result:find("```diff") ~= nil, true, "resolve('staged') returns staged diff wrapped in a diff block")
        eq(result:find("staged diff") ~= nil, true, "resolve('staged') returns staged diff wrapped in a diff block")
        vim.system = orig_system
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- resolve('abc1234') returns sha diff wrapped in a diff block
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_system = vim.system
        stub_system("commit diff\n", 0)
        local result = diff_resolver.resolve("abc1234")
        eq(result:find("```diff") ~= nil, true, "resolve('abc1234') returns sha diff wrapped in a diff block")
        eq(result:find("commit diff") ~= nil, true, "resolve('abc1234') returns sha diff wrapped in a diff block")
        vim.system = orig_system
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- returns empty string and warns when git exits non-zero
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_system = vim.system
        stub_system(nil, 128, "fatal: not a git repo\n")

        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        local result = diff_resolver.resolve(nil)

        vim.notify = orig
        eq(result, "", "returns empty string and warns when git exits non-zero")
        eq(notified_level, vim.log.levels.WARN, "returns empty string and warns when git exits non-zero")
        vim.system = orig_system
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- returns empty string and warns when there are no changes
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_system = vim.system
        stub_system("", 0)

        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        local result = diff_resolver.resolve(nil)

        vim.notify = orig
        eq(result, "", "returns empty string and warns when there are no changes")
        eq(notified_level, vim.log.levels.WARN, "returns empty string and warns when there are no changes")
        vim.system = orig_system
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- context/file.lua
  -- ---------------------------------------------------------------------------

  -- briefing.context.file.resolve()
  do
    ---@type any
    local file_resolver
    ---@type any
    local tmp_file

    -- returns file content wrapped in a fenced code block
    do
      local test_case = function()
        package.loaded["briefing.context.file"] = nil
        file_resolver = require("briefing.context.file")

        -- Write a temp file with known content
        tmp_file = vim.fn.tempname() .. ".lua"
        vim.fn.writefile({ "local x = 1", "return x" }, tmp_file)
        local result = file_resolver.resolve(tmp_file)
        eq(result:find("local x = 1") ~= nil, true, "returns file content wrapped in a fenced code block")
        eq(result:find("return x") ~= nil, true, "returns file content wrapped in a fenced code block")
        eq(result:find("```") ~= nil, true, "returns file content wrapped in a fenced code block")
        vim.fn.delete(tmp_file)
        package.loaded["briefing.context.file"] = nil
      end
      test_case()
    end

    -- includes File: header with line count
    do
      local test_case = function()
        package.loaded["briefing.context.file"] = nil
        file_resolver = require("briefing.context.file")

        -- Write a temp file with known content
        tmp_file = vim.fn.tempname() .. ".lua"
        vim.fn.writefile({ "local x = 1", "return x" }, tmp_file)
        local result = file_resolver.resolve(tmp_file)
        eq(result:find("lines 1%-2") ~= nil, true, "includes File: header with line count")
        vim.fn.delete(tmp_file)
        package.loaded["briefing.context.file"] = nil
      end
      test_case()
    end

    -- treats Windows drive-letter paths as absolute (no cwd prepended)
    do
      local test_case = function()
        package.loaded["briefing.context.file"] = nil
        file_resolver = require("briefing.context.file")

        local captured
        local orig_readfile = vim.fn.readfile
        vim.fn.readfile = function(path)
          captured = path
          return { "local x = 1", "return x" }
        end
        local result = file_resolver.resolve("C:/Users/runneradmin/AppData/Local/Temp/1.lua")
        local captured_forward = captured
        local backslash_result = file_resolver.resolve("C:\\Users\\runneradmin\\1.lua")
        vim.fn.readfile = orig_readfile

        eq(
          captured_forward,
          "C:/Users/runneradmin/AppData/Local/Temp/1.lua",
          "treats Windows drive-letter paths as absolute"
        )
        eq(captured, "C:\\Users\\runneradmin\\1.lua", "treats Windows backslash paths as absolute")
        eq(result:find("local x = 1") ~= nil, true, "returns content for a Windows drive-letter path")
        eq(backslash_result:find("return x") ~= nil, true, "returns content for a Windows backslash path")
        package.loaded["briefing.context.file"] = nil
      end
      test_case()
    end

    -- treats UNC paths as absolute (no cwd prepended)
    do
      local test_case = function()
        package.loaded["briefing.context.file"] = nil
        file_resolver = require("briefing.context.file")

        local captured
        local orig_readfile = vim.fn.readfile
        vim.fn.readfile = function(path)
          captured = path
          return { "local x = 1", "return x" }
        end
        local result = file_resolver.resolve("\\\\server\\share\\1.lua")
        vim.fn.readfile = orig_readfile

        eq(captured, "\\\\server\\share\\1.lua", "treats UNC paths as absolute")
        eq(result:find("local x = 1") ~= nil, true, "returns content for a UNC path")
        package.loaded["briefing.context.file"] = nil
      end
      test_case()
    end

    -- resolves relative paths against the cwd
    do
      local test_case = function()
        package.loaded["briefing.context.file"] = nil
        file_resolver = require("briefing.context.file")

        local captured
        local orig_readfile = vim.fn.readfile
        vim.fn.readfile = function(path)
          captured = path
          return { "local x = 1", "return x" }
        end
        local result = file_resolver.resolve("lua/example.lua")
        vim.fn.readfile = orig_readfile

        eq(captured, vim.fn.getcwd() .. "/lua/example.lua", "resolves relative paths against the cwd")
        eq(result:find("local x = 1") ~= nil, true, "returns content for a relative path")
        package.loaded["briefing.context.file"] = nil
      end
      test_case()
    end

    -- returns empty string and warns for a non-existent file
    do
      local test_case = function()
        package.loaded["briefing.context.file"] = nil
        file_resolver = require("briefing.context.file")

        -- Write a temp file with known content
        tmp_file = vim.fn.tempname() .. ".lua"
        vim.fn.writefile({ "local x = 1", "return x" }, tmp_file)
        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        local result = file_resolver.resolve("/nonexistent/path/file.lua")

        vim.notify = orig
        eq(result, "", "returns empty string and warns for a non-existent file")
        eq(notified_level, vim.log.levels.WARN, "returns empty string and warns for a non-existent file")
        vim.fn.delete(tmp_file)
        package.loaded["briefing.context.file"] = nil
      end
      test_case()
    end

    -- returns empty string and warns when path is nil
    do
      local test_case = function()
        package.loaded["briefing.context.file"] = nil
        file_resolver = require("briefing.context.file")

        -- Write a temp file with known content
        tmp_file = vim.fn.tempname() .. ".lua"
        vim.fn.writefile({ "local x = 1", "return x" }, tmp_file)
        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        local result = file_resolver.resolve(nil)

        vim.notify = orig
        eq(result, "", "returns empty string and warns when path is nil")
        eq(notified_level, vim.log.levels.WARN, "returns empty string and warns when path is nil")
        vim.fn.delete(tmp_file)
        package.loaded["briefing.context.file"] = nil
      end
      test_case()
    end

    -- returns empty string and warns when path is empty
    do
      local test_case = function()
        package.loaded["briefing.context.file"] = nil
        file_resolver = require("briefing.context.file")

        -- Write a temp file with known content
        tmp_file = vim.fn.tempname() .. ".lua"
        vim.fn.writefile({ "local x = 1", "return x" }, tmp_file)
        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        local result = file_resolver.resolve("")

        vim.notify = orig
        eq(result, "", "returns empty string and warns when path is empty")
        eq(notified_level, vim.log.levels.WARN, "returns empty string and warns when path is empty")
        vim.fn.delete(tmp_file)
        package.loaded["briefing.context.file"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- context/quickfix.lua
  -- ---------------------------------------------------------------------------

  -- briefing.context.quickfix.resolve()
  do
    ---@type any
    local qf_resolver

    -- returns empty string and warns when quickfix list is empty
    do
      local test_case = function()
        package.loaded["briefing.context.quickfix"] = nil
        qf_resolver = require("briefing.context.quickfix")
        -- Clear the quickfix list
        vim.fn.setqflist({})
        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        local result = qf_resolver.resolve()

        vim.notify = orig
        eq(result, "", "returns empty string and warns when quickfix list is empty")
        eq(notified_level, vim.log.levels.WARN, "returns empty string and warns when quickfix list is empty")
        vim.fn.setqflist({})
        package.loaded["briefing.context.quickfix"] = nil
      end
      test_case()
    end

    -- returns formatted quickfix items with item count header
    do
      local test_case = function()
        package.loaded["briefing.context.quickfix"] = nil
        qf_resolver = require("briefing.context.quickfix")
        -- Clear the quickfix list
        vim.fn.setqflist({})
        vim.fn.setqflist({
          { filename = "/tmp/foo.lua", lnum = 10, col = 5, text = "some error", type = "E" },
          { filename = "/tmp/bar.lua", lnum = 20, col = 1, text = "another issue", type = "W" },
        })

        local result = qf_resolver.resolve()
        eq(result:find("Quickfix %(2 items%)") ~= nil, true, "returns formatted quickfix items with item count header")
        eq(result:find("some error") ~= nil, true, "returns formatted quickfix items with item count header")
        eq(result:find("another issue") ~= nil, true, "returns formatted quickfix items with item count header")
        vim.fn.setqflist({})
        package.loaded["briefing.context.quickfix"] = nil
      end
      test_case()
    end

    -- includes line and column in each item
    do
      local test_case = function()
        package.loaded["briefing.context.quickfix"] = nil
        qf_resolver = require("briefing.context.quickfix")
        -- Clear the quickfix list
        vim.fn.setqflist({})
        vim.fn.setqflist({
          { filename = "/tmp/test.lua", lnum = 5, col = 3, text = "err msg", type = "E" },
        })

        local result = qf_resolver.resolve()
        eq(result:find(":5:3:") ~= nil, true, "includes line and column in each item")
        vim.fn.setqflist({})
        package.loaded["briefing.context.quickfix"] = nil
      end
      test_case()
    end

    -- includes item type in output
    do
      local test_case = function()
        package.loaded["briefing.context.quickfix"] = nil
        qf_resolver = require("briefing.context.quickfix")
        -- Clear the quickfix list
        vim.fn.setqflist({})
        vim.fn.setqflist({
          { filename = "/tmp/test.lua", lnum = 1, col = 1, text = "warn", type = "W" },
        })

        local result = qf_resolver.resolve()
        eq(result:find("W:") ~= nil, true, "includes item type in output")
        vim.fn.setqflist({})
        package.loaded["briefing.context.quickfix"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- context/init.lua — preprocess_at_refs()
  -- ---------------------------------------------------------------------------

  -- briefing.context.preprocess_at_refs()
  do
    ---@type any
    local context

    -- converts @path/file.txt to #file:path/file.txt
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "Check @path/file.txt for details"
        local result = context.preprocess_at_refs(text)
        eq(result, "Check #file:path/file.txt for details", "converts @path/file.txt to #file:path/file.txt")
        reset()
      end
      test_case()
    end

    -- converts @./relative/path to #file:./relative/path
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "See @./local/config.lua"
        local result = context.preprocess_at_refs(text)
        eq(result, "See #file:./local/config.lua", "converts @./relative/path to #file:./relative/path")
        reset()
      end
      test_case()
    end

    -- converts @../parent/file to #file:../parent/file
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "Load @../shared/utils.lua"
        local result = context.preprocess_at_refs(text)
        eq(result, "Load #file:../shared/utils.lua", "converts @../parent/file to #file:../parent/file")
        reset()
      end
      test_case()
    end

    -- converts @file.txt to #file:file.txt
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "Edit @file.txt"
        local result = context.preprocess_at_refs(text)
        eq(result, "Edit #file:file.txt", "converts @file.txt to #file:file.txt")
        reset()
      end
      test_case()
    end

    -- does not convert @mention (no / or .)
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "Hey @user check this"
        local result = context.preprocess_at_refs(text)
        eq(result, "Hey @user check this", "does not convert @mention (no / or .)")
        reset()
      end
      test_case()
    end

    -- does not convert @ within a word
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "email@example.com"
        local result = context.preprocess_at_refs(text)
        eq(result, "email@example.com", "does not convert @ within a word")
        reset()
      end
      test_case()
    end

    -- handles multiple @ references
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "Compare @a.lua and @b.lua"
        local result = context.preprocess_at_refs(text)
        eq(result, "Compare #file:a.lua and #file:b.lua", "handles multiple @ references")
        reset()
      end
      test_case()
    end

    -- handles @ at start of line
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "@src/main.ts is the entry"
        local result = context.preprocess_at_refs(text)
        eq(result, "#file:src/main.ts is the entry", "handles @ at start of line")
        reset()
      end
      test_case()
    end

    -- handles @ at end of line
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "See @README.md"
        local result = context.preprocess_at_refs(text)
        eq(result, "See #file:README.md", "handles @ at end of line")
        reset()
      end
      test_case()
    end

    -- does not convert @ followed by non-path characters
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "Error @ (check logs)"
        local result = context.preprocess_at_refs(text)
        eq(result, "Error @ (check logs)", "does not convert @ followed by non-path characters")
        reset()
      end
      test_case()
    end

    -- converts @path-with-dashes/file
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "Open @my-folder/file.txt"
        local result = context.preprocess_at_refs(text)
        eq(result, "Open #file:my-folder/file.txt", "converts @path-with-dashes/file")
        reset()
      end
      test_case()
    end

    -- converts @path_with_underscores/file
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "Load @my_folder/file.lua"
        local result = context.preprocess_at_refs(text)
        eq(result, "Load #file:my_folder/file.lua", "converts @path_with_underscores/file")
        reset()
      end
      test_case()
    end

    -- handles empty string
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = ""
        local result = context.preprocess_at_refs(text)
        eq(result, "", "handles empty string")
        reset()
      end
      test_case()
    end

    -- handles string with no @ references
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local text = "Just plain text"
        local result = context.preprocess_at_refs(text)
        eq(result, "Just plain text", "handles string with no @ references")
        reset()
      end
      test_case()
    end
  end
end
