-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq
  local check = h.check
  local no_errors = h.no_errors

  -- ===== codediff.lua =====
  local codediff = require("briefing.context.codediff")

  -- ---------------------------------------------------------------------------
  -- Helpers
  -- ---------------------------------------------------------------------------

  local function create_test_buffer(lines, filename, filetype)
    local bufnr = vim.api.nvim_create_buf(false, true)
    if filename then
      vim.api.nvim_buf_set_name(bufnr, filename)
    end
    if filetype then
      vim.bo[bufnr].filetype = filetype
    end
    if lines then
      vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
    end
    return bufnr
  end

  local function create_test_window(bufnr)
    return vim.api.nvim_open_win(bufnr, false, {
      relative = "editor",
      width = 10,
      height = 10,
      col = 0,
      row = 0,
      style = "minimal",
    })
  end

  local function cleanup(bufnr, winid)
    if winid and vim.api.nvim_win_is_valid(winid) then
      vim.api.nvim_win_close(winid, true)
    end
    if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end
  end

  -- Mock codediff lifecycle module
  local function mock_codediff_lifecycle(session_data)
    local mock = {
      get_session = function(_tabpage)
        return session_data
      end,
    }
    package.loaded["codediff.ui.lifecycle"] = mock
  end

  local function clear_codediff_mock()
    package.loaded["codediff.ui.lifecycle"] = nil
  end

  -- ---------------------------------------------------------------------------
  -- is_codediff() tests
  -- ---------------------------------------------------------------------------

  -- briefing.context.codediff.is_codediff()
  do
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid

    -- returns false when codediff module is not installed
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        -- Ensure codediff module is not loaded
        package.loaded["codediff.ui.lifecycle"] = nil

        eq(codediff.is_codediff(test_winid), false, "returns false when codediff module is not installed")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns false when there is no codediff session
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle(nil)

        eq(codediff.is_codediff(test_winid), false, "returns false when there is no codediff session")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns true when buffer is the original buffer in session
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "original content" }, "/path/to/original.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle({
          original_bufnr = test_bufnr,
          modified_bufnr = 99999,
        })

        eq(codediff.is_codediff(test_winid), true, "returns true when buffer is the original buffer in session")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns true when buffer is the modified buffer in session
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "modified content" }, "/path/to/modified.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle({
          original_bufnr = 99999,
          modified_bufnr = test_bufnr,
        })

        eq(codediff.is_codediff(test_winid), true, "returns true when buffer is the modified buffer in session")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns false when buffer is not part of codediff session
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle({
          original_bufnr = 99998,
          modified_bufnr = 99999,
        })

        eq(codediff.is_codediff(test_winid), false, "returns false when buffer is not part of codediff session")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- defaults to current window when winid is nil
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_set_current_win(test_winid)

        mock_codediff_lifecycle({
          original_bufnr = test_bufnr,
          modified_bufnr = 99999,
        })

        eq(codediff.is_codediff(), true, "defaults to current window when winid is nil")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- handles invalid window gracefully
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        mock_codediff_lifecycle({
          original_bufnr = 1,
          modified_bufnr = 2,
        })

        no_errors(function()
          codediff.is_codediff(99999)
        end, "handles invalid window gracefully")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- get_context() tests
  -- ---------------------------------------------------------------------------

  -- briefing.context.codediff.get_context()
  do
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid

    -- returns nil when codediff module is not installed
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        package.loaded["codediff.ui.lifecycle"] = nil

        local ctx = codediff.get_context(test_winid)
        eq(ctx, nil, "returns nil when codediff module is not installed")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns nil when there is no session
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle(nil)

        local ctx = codediff.get_context(test_winid)
        eq(ctx, nil, "returns nil when there is no session")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns nil when buffer is not in session
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle({
          original_bufnr = 99998,
          modified_bufnr = 99999,
        })

        local ctx = codediff.get_context(test_winid)
        eq(ctx, nil, "returns nil when buffer is not in session")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns hunk context with modified_path when in original buffer
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "original content" }, "/path/to/original.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle({
          original_bufnr = test_bufnr,
          modified_bufnr = 99999,
          modified_path = "lua/modified.lua",
          original_path = "lua/original.lua",
        })

        local ctx = codediff.get_context(test_winid)
        check(ctx ~= nil, "returns hunk context with modified_path when in original buffer")
        assert(ctx)
        eq(ctx.type, "hunk", "returns hunk context with modified_path when in original buffer")
        eq(ctx.path, "lua/modified.lua", "returns hunk context with modified_path when in original buffer")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns hunk context with modified_path when in modified buffer
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "modified content" }, "/path/to/modified.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle({
          original_bufnr = 99999,
          modified_bufnr = test_bufnr,
          modified_path = "lua/modified.lua",
          original_path = "lua/original.lua",
        })

        local ctx = codediff.get_context(test_winid)
        check(ctx ~= nil, "returns hunk context with modified_path when in modified buffer")
        assert(ctx)
        eq(ctx.type, "hunk", "returns hunk context with modified_path when in modified buffer")
        eq(ctx.path, "lua/modified.lua", "returns hunk context with modified_path when in modified buffer")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- falls back to original_path when modified_path is empty
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle({
          original_bufnr = test_bufnr,
          modified_bufnr = 99999,
          modified_path = "",
          original_path = "lua/original.lua",
        })

        local ctx = codediff.get_context(test_winid)
        check(ctx ~= nil, "falls back to original_path when modified_path is empty")
        assert(ctx)
        eq(ctx.type, "hunk", "falls back to original_path when modified_path is empty")
        eq(ctx.path, "lua/original.lua", "falls back to original_path when modified_path is empty")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- falls back to original_path when modified_path is nil
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle({
          original_bufnr = test_bufnr,
          modified_bufnr = 99999,
          modified_path = nil,
          original_path = "lua/original.lua",
        })

        local ctx = codediff.get_context(test_winid)
        check(ctx ~= nil, "falls back to original_path when modified_path is nil")
        assert(ctx)
        eq(ctx.type, "hunk", "falls back to original_path when modified_path is nil")
        eq(ctx.path, "lua/original.lua", "falls back to original_path when modified_path is nil")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- get_file_info_for_hunk() tests
  -- ---------------------------------------------------------------------------

  -- briefing.context.codediff.get_file_info_for_hunk()
  do
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid

    -- returns nil when codediff module is not installed
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        package.loaded["codediff.ui.lifecycle"] = nil

        local filename, file_line = codediff.get_file_info_for_hunk(test_winid)
        eq(filename, nil, "returns nil when codediff module is not installed")
        eq(file_line, nil, "returns nil when codediff module is not installed")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns nil when there is no session
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle(nil)

        local filename, file_line = codediff.get_file_info_for_hunk(test_winid)
        eq(filename, nil, "returns nil when there is no session")
        eq(file_line, nil, "returns nil when there is no session")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns nil when buffer is not in session
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle({
          original_bufnr = 99998,
          modified_bufnr = 99999,
        })

        local filename, file_line = codediff.get_file_info_for_hunk(test_winid)
        eq(filename, nil, "returns nil when buffer is not in session")
        eq(file_line, nil, "returns nil when buffer is not in session")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns modified_path and cursor line when in session
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({
          "line 1",
          "line 2",
          "line 3",
        }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 2, 0 })

        mock_codediff_lifecycle({
          original_bufnr = 99999,
          modified_bufnr = test_bufnr,
          modified_path = "lua/file.lua",
          original_path = "lua/original.lua",
          stored_diff_result = nil,
        })

        local filename, file_line = codediff.get_file_info_for_hunk(test_winid)
        eq(filename, "lua/file.lua", "returns modified_path and cursor line when in session")
        eq(file_line, 2, "returns modified_path and cursor line when in session")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns file line from hunk when cursor is in a hunk
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({
          "context line",
          "added line",
          "context line",
        }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 2, 0 })

        mock_codediff_lifecycle({
          original_bufnr = 99999,
          modified_bufnr = test_bufnr,
          modified_path = "lua/file.lua",
          original_path = "lua/original.lua",
          stored_diff_result = {
            changes = {
              {
                original = { start_line = 1, end_line = 2 },
                modified = { start_line = 1, end_line = 3 },
              },
            },
          },
        })

        local filename, file_line = codediff.get_file_info_for_hunk(test_winid)
        eq(filename, "lua/file.lua", "returns file line from hunk when cursor is in a hunk")
        eq(file_line, 2, "returns file line from hunk when cursor is in a hunk")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- maps original-side cursor line to the modified file line
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({
          "l1",
          "l2",
          "l3",
          "l4",
          "l5",
          "l6",
          "l7",
          "l8",
          "l9",
          "l10",
          "l11",
          "l12",
        }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 6, 0 })

        mock_codediff_lifecycle({
          original_bufnr = test_bufnr,
          modified_bufnr = 99999,
          modified_path = "lua/file.lua",
          original_path = "lua/original.lua",
          stored_diff_result = {
            changes = {
              {
                original = { start_line = 5, end_line = 7 },
                modified = { start_line = 10, end_line = 12 },
              },
            },
          },
        })

        local filename, file_line = codediff.get_file_info_for_hunk(test_winid)
        eq(filename, "lua/file.lua", "maps original-side cursor to modified line")
        eq(file_line, 11, "maps original-side cursor to modified line")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end

    -- returns nil when both paths are empty
    do
      local test_case = function()
        package.loaded["briefing.context.codediff"] = nil
        codediff = require("briefing.context.codediff")
        clear_codediff_mock()
        test_bufnr = create_test_buffer({ "content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        mock_codediff_lifecycle({
          original_bufnr = test_bufnr,
          modified_bufnr = 99999,
          modified_path = "",
          original_path = "",
        })

        local filename, file_line = codediff.get_file_info_for_hunk(test_winid)
        eq(filename, nil, "returns nil when both paths are empty")
        eq(file_line, nil, "returns nil when both paths are empty")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.codediff"] = nil
        clear_codediff_mock()
      end
      test_case()
    end
  end
end
