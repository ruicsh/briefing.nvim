-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq
  local real_bo = h.real_bo

  -- ===== picker.lua =====
  local picker = require("briefing.picker")

  -- briefing.picker
  do
    -- get_buffer_pattern()
    do
      -- matches #buffer: at end of line
      do
        local test_case = function()
          local line = "Check this #buffer:"
          local col = #line
          local pattern, start_col = picker.get_buffer_pattern(line, col)
          eq(pattern, "buffer", "matches #buffer: at end of line")
          eq(start_col, 12, "matches #buffer: at end of line")
        end
        test_case()
      end

      -- matches #diff:buffer: at end of line
      do
        local test_case = function()
          local line = "Check #diff:buffer:"
          local col = #line
          local pattern, start_col = picker.get_buffer_pattern(line, col)
          eq(pattern, "diff:buffer", "matches #diff:buffer: at end of line")
          eq(start_col, 7, "matches #diff:buffer: at end of line")
        end
        test_case()
      end

      -- returns nil when cursor is not after pattern
      do
        local test_case = function()
          local line = "Check #buffer: all"
          local col = #line
          local pattern = picker.get_buffer_pattern(line, col)
          eq(pattern, nil, "returns nil when cursor is not after pattern")
        end
        test_case()
      end

      -- matches pattern when followed by partial text
      do
        local test_case = function()
          local line = "Check #buffer:fil"
          local col = #line - 3
          local pattern, start_col = picker.get_buffer_pattern(line, col)
          eq(pattern, "buffer", "matches pattern when followed by partial text")
          eq(start_col, 7, "matches pattern when followed by partial text")
        end
        test_case()
      end

      -- returns nil when pattern is in the middle of text
      do
        local test_case = function()
          local line = "Check #buffer: and more"
          local col = #line
          local pattern = picker.get_buffer_pattern(line, col)
          eq(pattern, nil, "returns nil when pattern is in the middle of text")
        end
        test_case()
      end

      -- returns nil when cursor is before pattern
      do
        local test_case = function()
          local line = "Check #buffer:"
          local col = 5
          local pattern = picker.get_buffer_pattern(line, col)
          eq(pattern, nil, "returns nil when cursor is before pattern")
        end
        test_case()
      end
    end

    -- open_picker() with buffer type
    do
      ---@type table|nil
      local captured_lines
      local orig_nvim_buf_get_lines = vim.api.nvim_buf_get_lines
      local orig_nvim_buf_set_lines = vim.api.nvim_buf_set_lines
      local orig_nvim_win_is_valid = vim.api.nvim_win_is_valid
      local orig_nvim_set_current_win = vim.api.nvim_set_current_win
      local orig_schedule = vim.schedule
      local orig_cmd = vim.cmd
      local orig_getcwd = vim.fn.getcwd

      -- replaces #buffer: with #file:<relative_path>
      do
        local test_case = function()
          captured_lines = nil

          vim.api.nvim_buf_get_lines = function(_, start_row, _, _)
            ---@type table|nil
            local captured = captured_lines
            if captured then
              return { captured[start_row + 1] }
            end
            return { "" }
          end

          vim.api.nvim_buf_set_lines = function(_, _, _, _, lines)
            captured_lines = lines
          end

          vim.api.nvim_win_is_valid = function(_)
            return true
          end

          vim.api.nvim_set_current_win = function(_)
            -- no-op for testing
          end

          vim.schedule = function(fn)
            fn()
          end

          vim.cmd = function(_)
            -- no-op for testing
          end

          vim.fn.getcwd = function()
            return "/home/user/project"
          end
          local initial_line = "Check #buffer:"
          captured_lines = { initial_line }

          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { initial_line }
          end

          ---@type fun(picker: table, item: table|nil)|nil
          local confirm_callback = nil
          package.loaded["snacks"] = {
            picker = {
              buffers = function(opts)
                confirm_callback = opts.confirm
              end,
            },
          }

          picker.open_picker({
            type = "buffer",
            pattern = "buffer",
            start_col = 7,
            line_nr = 1,
          })

          local mock_picker = {
            close = function() end,
            selected = function()
              return {}
            end,
          }
          local mock_item = { file = "/home/user/project/lua/test.lua" }

          assert(confirm_callback)(mock_picker, mock_item)

          eq(captured_lines[1], "Check #file:lua/test.lua ", "replaces #buffer: with #file:<relative_path>")
          vim.api.nvim_buf_get_lines = orig_nvim_buf_get_lines
          vim.api.nvim_buf_set_lines = orig_nvim_buf_set_lines
          vim.api.nvim_win_is_valid = orig_nvim_win_is_valid
          vim.api.nvim_set_current_win = orig_nvim_set_current_win
          vim.schedule = orig_schedule
          vim.cmd = orig_cmd
          vim.fn.getcwd = orig_getcwd
        end
        test_case()
      end

      -- replaces #diff:buffer: with #file:<relative_path>
      do
        local test_case = function()
          captured_lines = nil

          vim.api.nvim_buf_get_lines = function(_, start_row, _, _)
            ---@type table|nil
            local captured = captured_lines
            if captured then
              return { captured[start_row + 1] }
            end
            return { "" }
          end

          vim.api.nvim_buf_set_lines = function(_, _, _, _, lines)
            captured_lines = lines
          end

          vim.api.nvim_win_is_valid = function(_)
            return true
          end

          vim.api.nvim_set_current_win = function(_)
            -- no-op for testing
          end

          vim.schedule = function(fn)
            fn()
          end

          vim.cmd = function(_)
            -- no-op for testing
          end

          vim.fn.getcwd = function()
            return "/home/user/project"
          end
          local initial_line = "Check #diff:buffer:"
          captured_lines = { initial_line }

          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { initial_line }
          end

          ---@type fun(picker: table, item: table|nil)|nil
          local confirm_callback = nil
          package.loaded["snacks"] = {
            picker = {
              buffers = function(opts)
                confirm_callback = opts.confirm
              end,
            },
          }

          picker.open_picker({
            type = "buffer",
            pattern = "diff:buffer",
            start_col = 7,
            line_nr = 1,
          })

          local mock_picker = {
            close = function() end,
            selected = function()
              return {}
            end,
          }
          local mock_item = { file = "/home/user/project/src/main.ts" }

          assert(confirm_callback)(mock_picker, mock_item)

          eq(captured_lines[1], "Check #file:src/main.ts ", "replaces #diff:buffer: with #file:<relative_path>")
          vim.api.nvim_buf_get_lines = orig_nvim_buf_get_lines
          vim.api.nvim_buf_set_lines = orig_nvim_buf_set_lines
          vim.api.nvim_win_is_valid = orig_nvim_win_is_valid
          vim.api.nvim_set_current_win = orig_nvim_set_current_win
          vim.schedule = orig_schedule
          vim.cmd = orig_cmd
          vim.fn.getcwd = orig_getcwd
        end
        test_case()
      end

      -- handles multiple selections with spaces
      do
        local test_case = function()
          captured_lines = nil

          vim.api.nvim_buf_get_lines = function(_, start_row, _, _)
            ---@type table|nil
            local captured = captured_lines
            if captured then
              return { captured[start_row + 1] }
            end
            return { "" }
          end

          vim.api.nvim_buf_set_lines = function(_, _, _, _, lines)
            captured_lines = lines
          end

          vim.api.nvim_win_is_valid = function(_)
            return true
          end

          vim.api.nvim_set_current_win = function(_)
            -- no-op for testing
          end

          vim.schedule = function(fn)
            fn()
          end

          vim.cmd = function(_)
            -- no-op for testing
          end

          vim.fn.getcwd = function()
            return "/home/user/project"
          end
          local initial_line = "Check #buffer:"
          captured_lines = { initial_line }

          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { initial_line }
          end

          ---@type fun(picker: table, item: table|nil)|nil
          local confirm_callback = nil
          package.loaded["snacks"] = {
            picker = {
              buffers = function(opts)
                confirm_callback = opts.confirm
              end,
            },
          }

          picker.open_picker({
            type = "buffer",
            pattern = "buffer",
            start_col = 7,
            line_nr = 1,
          })

          local mock_picker = {
            close = function() end,
            selected = function()
              return {
                { file = "/home/user/project/a.lua" },
                { file = "/home/user/project/b.lua" },
              }
            end,
          }
          local mock_item = { file = "/home/user/project/a.lua" }

          assert(confirm_callback)(mock_picker, mock_item)

          eq(captured_lines[1], "Check #file:a.lua #file:b.lua ", "handles multiple selections with spaces")
          vim.api.nvim_buf_get_lines = orig_nvim_buf_get_lines
          vim.api.nvim_buf_set_lines = orig_nvim_buf_set_lines
          vim.api.nvim_win_is_valid = orig_nvim_win_is_valid
          vim.api.nvim_set_current_win = orig_nvim_set_current_win
          vim.schedule = orig_schedule
          vim.cmd = orig_cmd
          vim.fn.getcwd = orig_getcwd
        end
        test_case()
      end

      -- uses absolute path when file is outside cwd
      do
        local test_case = function()
          captured_lines = nil

          vim.api.nvim_buf_get_lines = function(_, start_row, _, _)
            ---@type table|nil
            local captured = captured_lines
            if captured then
              return { captured[start_row + 1] }
            end
            return { "" }
          end

          vim.api.nvim_buf_set_lines = function(_, _, _, _, lines)
            captured_lines = lines
          end

          vim.api.nvim_win_is_valid = function(_)
            return true
          end

          vim.api.nvim_set_current_win = function(_)
            -- no-op for testing
          end

          vim.schedule = function(fn)
            fn()
          end

          vim.cmd = function(_)
            -- no-op for testing
          end

          vim.fn.getcwd = function()
            return "/home/user/project"
          end
          local initial_line = "Check #buffer:"
          captured_lines = { initial_line }

          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { initial_line }
          end

          ---@type fun(picker: table, item: table|nil)|nil
          local confirm_callback = nil
          package.loaded["snacks"] = {
            picker = {
              buffers = function(opts)
                confirm_callback = opts.confirm
              end,
            },
          }

          picker.open_picker({
            type = "buffer",
            pattern = "buffer",
            start_col = 7,
            line_nr = 1,
          })

          local mock_picker = {
            close = function() end,
            selected = function()
              return {}
            end,
          }
          local mock_item = { file = "/other/path/file.lua" }

          assert(confirm_callback)(mock_picker, mock_item)

          eq(captured_lines[1], "Check #file:/other/path/file.lua ", "uses absolute path when file is outside cwd")
          vim.api.nvim_buf_get_lines = orig_nvim_buf_get_lines
          vim.api.nvim_buf_set_lines = orig_nvim_buf_set_lines
          vim.api.nvim_win_is_valid = orig_nvim_win_is_valid
          vim.api.nvim_set_current_win = orig_nvim_set_current_win
          vim.schedule = orig_schedule
          vim.cmd = orig_cmd
          vim.fn.getcwd = orig_getcwd
        end
        test_case()
      end

      -- handles empty file path gracefully
      do
        local test_case = function()
          captured_lines = nil

          vim.api.nvim_buf_get_lines = function(_, start_row, _, _)
            ---@type table|nil
            local captured = captured_lines
            if captured then
              return { captured[start_row + 1] }
            end
            return { "" }
          end

          vim.api.nvim_buf_set_lines = function(_, _, _, _, lines)
            captured_lines = lines
          end

          vim.api.nvim_win_is_valid = function(_)
            return true
          end

          vim.api.nvim_set_current_win = function(_)
            -- no-op for testing
          end

          vim.schedule = function(fn)
            fn()
          end

          vim.cmd = function(_)
            -- no-op for testing
          end

          vim.fn.getcwd = function()
            return "/home/user/project"
          end
          local initial_line = "Check #buffer:"
          captured_lines = { initial_line }

          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { initial_line }
          end

          ---@type fun(picker: table, item: table|nil)|nil
          local confirm_callback = nil
          package.loaded["snacks"] = {
            picker = {
              buffers = function(opts)
                confirm_callback = opts.confirm
              end,
            },
          }

          picker.open_picker({
            type = "buffer",
            pattern = "buffer",
            start_col = 7,
            line_nr = 1,
          })

          local mock_picker = {
            close = function() end,
            selected = function()
              return {}
            end,
          }
          local mock_item = { file = "" }

          assert(confirm_callback)(mock_picker, mock_item)

          eq(captured_lines[1], "Check #file: ", "handles empty file path gracefully")
          vim.api.nvim_buf_get_lines = orig_nvim_buf_get_lines
          vim.api.nvim_buf_set_lines = orig_nvim_buf_set_lines
          vim.api.nvim_win_is_valid = orig_nvim_win_is_valid
          vim.api.nvim_set_current_win = orig_nvim_set_current_win
          vim.schedule = orig_schedule
          vim.cmd = orig_cmd
          vim.fn.getcwd = orig_getcwd
        end
        test_case()
      end

      -- handles nil item gracefully
      do
        local test_case = function()
          captured_lines = nil

          vim.api.nvim_buf_get_lines = function(_, start_row, _, _)
            ---@type table|nil
            local captured = captured_lines
            if captured then
              return { captured[start_row + 1] }
            end
            return { "" }
          end

          vim.api.nvim_buf_set_lines = function(_, _, _, _, lines)
            captured_lines = lines
          end

          vim.api.nvim_win_is_valid = function(_)
            return true
          end

          vim.api.nvim_set_current_win = function(_)
            -- no-op for testing
          end

          vim.schedule = function(fn)
            fn()
          end

          vim.cmd = function(_)
            -- no-op for testing
          end

          vim.fn.getcwd = function()
            return "/home/user/project"
          end
          local initial_line = "Check #buffer:"
          local set_lines_called = false
          captured_lines = nil

          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { initial_line }
          end

          vim.api.nvim_buf_set_lines = function(_, _, _, _, _)
            set_lines_called = true
          end

          ---@type fun(picker: table, item: table|nil)|nil
          local confirm_callback = nil
          package.loaded["snacks"] = {
            picker = {
              buffers = function(opts)
                confirm_callback = opts.confirm
              end,
            },
          }

          picker.open_picker({
            type = "buffer",
            pattern = "buffer",
            start_col = 7,
            line_nr = 1,
          })

          local mock_picker = {
            close = function() end,
            selected = function()
              return {}
            end,
          }

          assert(confirm_callback)(mock_picker, nil)

          eq(set_lines_called, false, "handles nil item gracefully")
          vim.api.nvim_buf_get_lines = orig_nvim_buf_get_lines
          vim.api.nvim_buf_set_lines = orig_nvim_buf_set_lines
          vim.api.nvim_win_is_valid = orig_nvim_win_is_valid
          vim.api.nvim_set_current_win = orig_nvim_set_current_win
          vim.schedule = orig_schedule
          vim.cmd = orig_cmd
          vim.fn.getcwd = orig_getcwd
        end
        test_case()
      end
    end

    -- open_picker() with file type
    do
      ---@type table|nil
      local captured_lines
      local orig_get_current_buf = vim.api.nvim_get_current_buf
      local orig_get_current_win = vim.api.nvim_get_current_win
      local orig_nvim_buf_get_lines = vim.api.nvim_buf_get_lines
      local orig_nvim_buf_set_lines = vim.api.nvim_buf_set_lines
      local orig_nvim_win_is_valid = vim.api.nvim_win_is_valid
      local orig_nvim_set_current_win = vim.api.nvim_set_current_win
      local orig_schedule = vim.schedule
      local orig_cmd = vim.cmd
      local orig_getcwd = vim.fn.getcwd

      -- appends #file:<path> after #file: token
      do
        local test_case = function()
          captured_lines = nil

          vim.api.nvim_get_current_buf = function()
            return 1
          end

          vim.api.nvim_get_current_win = function()
            return 1
          end

          vim.api.nvim_buf_get_lines = function(_, start_row, _, _)
            ---@type table|nil
            local captured = captured_lines
            if captured then
              return { captured[start_row + 1] }
            end
            return { "" }
          end

          vim.api.nvim_buf_set_lines = function(_, _, _, _, lines)
            captured_lines = lines
          end

          vim.api.nvim_win_is_valid = function(_)
            return true
          end

          vim.api.nvim_set_current_win = function(_) end

          vim.schedule = function(fn)
            fn()
          end

          vim.cmd = function(_) end

          vim.fn.getcwd = function()
            return "/home/user/project"
          end
          local initial_line = "Check #file:"
          captured_lines = { initial_line }

          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { initial_line }
          end

          ---@type fun(picker: table, item: table|nil)|nil
          local confirm_callback = nil
          package.loaded["snacks"] = {
            picker = {
              files = function(opts)
                confirm_callback = opts.confirm
              end,
            },
          }

          picker.open_picker({
            type = "file",
            start_col = 7,
            line_nr = 1,
          })

          local mock_picker = {
            close = function() end,
            selected = function()
              return {}
            end,
          }
          local mock_item = { file = "/home/user/project/lua/test.lua" }

          assert(confirm_callback)(mock_picker, mock_item)

          eq(captured_lines[1], "Check #file:lua/test.lua ", "appends #file:<path> after #file: token")
          vim.api.nvim_get_current_buf = orig_get_current_buf
          vim.api.nvim_get_current_win = orig_get_current_win
          vim.api.nvim_buf_get_lines = orig_nvim_buf_get_lines
          vim.api.nvim_buf_set_lines = orig_nvim_buf_set_lines
          vim.api.nvim_win_is_valid = orig_nvim_win_is_valid
          vim.api.nvim_set_current_win = orig_nvim_set_current_win
          vim.schedule = orig_schedule
          vim.cmd = orig_cmd
          vim.fn.getcwd = orig_getcwd
        end
        test_case()
      end

      -- handles multiple file selections
      do
        local test_case = function()
          captured_lines = nil

          vim.api.nvim_get_current_buf = function()
            return 1
          end

          vim.api.nvim_get_current_win = function()
            return 1
          end

          vim.api.nvim_buf_get_lines = function(_, start_row, _, _)
            ---@type table|nil
            local captured = captured_lines
            if captured then
              return { captured[start_row + 1] }
            end
            return { "" }
          end

          vim.api.nvim_buf_set_lines = function(_, _, _, _, lines)
            captured_lines = lines
          end

          vim.api.nvim_win_is_valid = function(_)
            return true
          end

          vim.api.nvim_set_current_win = function(_) end

          vim.schedule = function(fn)
            fn()
          end

          vim.cmd = function(_) end

          vim.fn.getcwd = function()
            return "/home/user/project"
          end
          local initial_line = "Check #file:"
          captured_lines = { initial_line }

          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { initial_line }
          end

          ---@type fun(picker: table, item: table|nil)|nil
          local confirm_callback = nil
          package.loaded["snacks"] = {
            picker = {
              files = function(opts)
                confirm_callback = opts.confirm
              end,
            },
          }

          picker.open_picker({
            type = "file",
            start_col = 7,
            line_nr = 1,
          })

          local mock_picker = {
            close = function() end,
            selected = function()
              return {
                { file = "/home/user/project/a.lua" },
                { file = "/home/user/project/b.lua" },
              }
            end,
          }
          local mock_item = { file = "/home/user/project/a.lua" }

          assert(confirm_callback)(mock_picker, mock_item)

          eq(captured_lines[1], "Check #file:a.lua #file:b.lua ", "handles multiple file selections")
          vim.api.nvim_get_current_buf = orig_get_current_buf
          vim.api.nvim_get_current_win = orig_get_current_win
          vim.api.nvim_buf_get_lines = orig_nvim_buf_get_lines
          vim.api.nvim_buf_set_lines = orig_nvim_buf_set_lines
          vim.api.nvim_win_is_valid = orig_nvim_win_is_valid
          vim.api.nvim_set_current_win = orig_nvim_set_current_win
          vim.schedule = orig_schedule
          vim.cmd = orig_cmd
          vim.fn.getcwd = orig_getcwd
        end
        test_case()
      end

      -- uses absolute path when file is outside cwd
      do
        local test_case = function()
          captured_lines = nil

          vim.api.nvim_get_current_buf = function()
            return 1
          end

          vim.api.nvim_get_current_win = function()
            return 1
          end

          vim.api.nvim_buf_get_lines = function(_, start_row, _, _)
            ---@type table|nil
            local captured = captured_lines
            if captured then
              return { captured[start_row + 1] }
            end
            return { "" }
          end

          vim.api.nvim_buf_set_lines = function(_, _, _, _, lines)
            captured_lines = lines
          end

          vim.api.nvim_win_is_valid = function(_)
            return true
          end

          vim.api.nvim_set_current_win = function(_) end

          vim.schedule = function(fn)
            fn()
          end

          vim.cmd = function(_) end

          vim.fn.getcwd = function()
            return "/home/user/project"
          end
          local initial_line = "Check #file:"
          captured_lines = { initial_line }

          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { initial_line }
          end

          ---@type fun(picker: table, item: table|nil)|nil
          local confirm_callback = nil
          package.loaded["snacks"] = {
            picker = {
              files = function(opts)
                confirm_callback = opts.confirm
              end,
            },
          }

          picker.open_picker({
            type = "file",
            start_col = 7,
            line_nr = 1,
          })

          local mock_picker = {
            close = function() end,
            selected = function()
              return {}
            end,
          }
          local mock_item = { file = "/other/path/file.lua" }

          assert(confirm_callback)(mock_picker, mock_item)

          eq(captured_lines[1], "Check #file:/other/path/file.lua ", "uses absolute path when file is outside cwd")
          vim.api.nvim_get_current_buf = orig_get_current_buf
          vim.api.nvim_get_current_win = orig_get_current_win
          vim.api.nvim_buf_get_lines = orig_nvim_buf_get_lines
          vim.api.nvim_buf_set_lines = orig_nvim_buf_set_lines
          vim.api.nvim_win_is_valid = orig_nvim_win_is_valid
          vim.api.nvim_set_current_win = orig_nvim_set_current_win
          vim.schedule = orig_schedule
          vim.cmd = orig_cmd
          vim.fn.getcwd = orig_getcwd
        end
        test_case()
      end
    end

    -- on_tab()
    do
      ---@type any
      local original_feedkeys
      ---@type any
      local original_get_current_buf
      ---@type any
      local original_get_current_win
      ---@type any
      local original_win_get_cursor
      ---@type any
      local original_buf_get_lines

      -- falls back to normal tab in non-briefing buffers
      do
        local test_case = function()
          original_feedkeys = vim.api.nvim_feedkeys
          original_get_current_buf = vim.api.nvim_get_current_buf
          original_get_current_win = vim.api.nvim_get_current_win
          original_win_get_cursor = vim.api.nvim_win_get_cursor
          original_buf_get_lines = vim.api.nvim_buf_get_lines
          vim.api.nvim_get_current_buf = function()
            return 999
          end
          vim.api.nvim_get_current_win = function()
            return 1
          end
          vim.bo = { [999] = { filetype = "lua" } }
          local feedkeys_called = false
          vim.api.nvim_feedkeys = function(keys, _, _)
            feedkeys_called = true
            eq(keys, vim.keycode("<Tab>"), "falls back to normal tab in non-briefing buffers")
          end

          picker.on_tab()
          eq(feedkeys_called, true, "falls back to normal tab in non-briefing buffers")
          vim.api.nvim_feedkeys = original_feedkeys
          vim.api.nvim_get_current_buf = original_get_current_buf
          vim.api.nvim_get_current_win = original_get_current_win
          vim.api.nvim_win_get_cursor = original_win_get_cursor
          vim.api.nvim_buf_get_lines = original_buf_get_lines
          vim.bo = real_bo
        end
        test_case()
      end

      -- opens buffer picker when cursor is after #buffer:
      do
        local test_case = function()
          original_feedkeys = vim.api.nvim_feedkeys
          original_get_current_buf = vim.api.nvim_get_current_buf
          original_get_current_win = vim.api.nvim_get_current_win
          original_win_get_cursor = vim.api.nvim_win_get_cursor
          original_buf_get_lines = vim.api.nvim_buf_get_lines
          vim.api.nvim_get_current_buf = function()
            return 999
          end
          vim.api.nvim_get_current_win = function()
            return 1
          end
          vim.bo = { [999] = { filetype = "briefing" } }
          vim.api.nvim_win_get_cursor = function()
            return { 1, 14 }
          end
          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { "Check #buffer:" }
          end

          local picker_called = false
          package.loaded["snacks"] = {
            picker = {
              buffers = function(_)
                picker_called = true
              end,
            },
          }

          picker.on_tab()
          eq(picker_called, true, "opens buffer picker when cursor is after #buffer:")
          vim.api.nvim_feedkeys = original_feedkeys
          vim.api.nvim_get_current_buf = original_get_current_buf
          vim.api.nvim_get_current_win = original_get_current_win
          vim.api.nvim_win_get_cursor = original_win_get_cursor
          vim.api.nvim_buf_get_lines = original_buf_get_lines
          vim.bo = real_bo
        end
        test_case()
      end

      -- opens file picker when cursor is after #file:
      do
        local test_case = function()
          original_feedkeys = vim.api.nvim_feedkeys
          original_get_current_buf = vim.api.nvim_get_current_buf
          original_get_current_win = vim.api.nvim_get_current_win
          original_win_get_cursor = vim.api.nvim_win_get_cursor
          original_buf_get_lines = vim.api.nvim_buf_get_lines
          vim.api.nvim_get_current_buf = function()
            return 999
          end
          vim.api.nvim_get_current_win = function()
            return 1
          end
          vim.bo = { [999] = { filetype = "briefing" } }
          vim.api.nvim_win_get_cursor = function()
            return { 1, 12 }
          end
          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { "Check #file:" }
          end

          local picker_called = false
          package.loaded["snacks"] = {
            picker = {
              files = function(_)
                picker_called = true
              end,
            },
          }

          picker.on_tab()
          eq(picker_called, true, "opens file picker when cursor is after #file:")
          vim.api.nvim_feedkeys = original_feedkeys
          vim.api.nvim_get_current_buf = original_get_current_buf
          vim.api.nvim_get_current_win = original_get_current_win
          vim.api.nvim_win_get_cursor = original_win_get_cursor
          vim.api.nvim_buf_get_lines = original_buf_get_lines
          vim.bo = real_bo
        end
        test_case()
      end

      -- falls back to tab when cursor is not after pattern
      do
        local test_case = function()
          original_feedkeys = vim.api.nvim_feedkeys
          original_get_current_buf = vim.api.nvim_get_current_buf
          original_get_current_win = vim.api.nvim_get_current_win
          original_win_get_cursor = vim.api.nvim_win_get_cursor
          original_buf_get_lines = vim.api.nvim_buf_get_lines
          vim.api.nvim_get_current_buf = function()
            return 999
          end
          vim.api.nvim_get_current_win = function()
            return 1
          end
          vim.bo = { [999] = { filetype = "briefing" } }
          vim.api.nvim_win_get_cursor = function()
            return { 1, 5 }
          end
          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { "Hello world" }
          end

          local feedkeys_called = false
          vim.api.nvim_feedkeys = function(_, _, _)
            feedkeys_called = true
          end

          picker.on_tab()
          eq(feedkeys_called, true, "falls back to tab when cursor is not after pattern")
          vim.api.nvim_feedkeys = original_feedkeys
          vim.api.nvim_get_current_buf = original_get_current_buf
          vim.api.nvim_get_current_win = original_get_current_win
          vim.api.nvim_win_get_cursor = original_win_get_cursor
          vim.api.nvim_buf_get_lines = original_buf_get_lines
          vim.bo = real_bo
        end
        test_case()
      end

      -- prioritizes #file: over #buffer:
      do
        local test_case = function()
          original_feedkeys = vim.api.nvim_feedkeys
          original_get_current_buf = vim.api.nvim_get_current_buf
          original_get_current_win = vim.api.nvim_get_current_win
          original_win_get_cursor = vim.api.nvim_win_get_cursor
          original_buf_get_lines = vim.api.nvim_buf_get_lines
          vim.api.nvim_get_current_buf = function()
            return 999
          end
          vim.api.nvim_get_current_win = function()
            return 1
          end
          vim.bo = { [999] = { filetype = "briefing" } }
          vim.api.nvim_win_get_cursor = function()
            return { 1, 12 }
          end
          vim.api.nvim_buf_get_lines = function(_, _, _, _)
            return { "Check #file:" }
          end

          local file_picker_called = false
          local buffer_picker_called = false
          package.loaded["snacks"] = {
            picker = {
              files = function(_)
                file_picker_called = true
              end,
              buffers = function(_)
                buffer_picker_called = true
              end,
            },
          }

          picker.on_tab()
          eq(file_picker_called, true, "prioritizes #file: over #buffer:")
          eq(buffer_picker_called, false, "prioritizes #file: over #buffer:")
          vim.api.nvim_feedkeys = original_feedkeys
          vim.api.nvim_get_current_buf = original_get_current_buf
          vim.api.nvim_get_current_win = original_get_current_win
          vim.api.nvim_win_get_cursor = original_win_get_cursor
          vim.api.nvim_buf_get_lines = original_buf_get_lines
          vim.bo = real_bo
        end
        test_case()
      end
    end

    -- get_file_pattern()
    do
      -- matches #file: at end of line
      do
        local test_case = function()
          local line = "Check this #file:"
          local col = #line
          local matched, start_col = picker.get_file_pattern(line, col)
          eq(matched, true, "matches #file: at end of line")
          eq(start_col, 12, "matches #file: at end of line")
        end
        test_case()
      end

      -- returns false when cursor is not after pattern
      do
        local test_case = function()
          local line = "Check #file: all"
          local col = #line
          local matched = picker.get_file_pattern(line, col)
          eq(matched, false, "returns false when cursor is not after pattern")
        end
        test_case()
      end

      -- matches pattern when followed by partial text
      do
        local test_case = function()
          local line = "Check #file:fil"
          local col = #line - 3
          local matched, start_col = picker.get_file_pattern(line, col)
          eq(matched, true, "matches pattern when followed by partial text")
          eq(start_col, 7, "matches pattern when followed by partial text")
        end
        test_case()
      end

      -- returns false when pattern is in the middle of text
      do
        local test_case = function()
          local line = "Check #file: and more"
          local col = #line
          local matched = picker.get_file_pattern(line, col)
          eq(matched, false, "returns false when pattern is in the middle of text")
        end
        test_case()
      end

      -- returns false when cursor is before pattern
      do
        local test_case = function()
          local line = "Check #file:"
          local col = 5
          local matched = picker.get_file_pattern(line, col)
          eq(matched, false, "returns false when cursor is before pattern")
        end
        test_case()
      end
    end
  end
end
