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

    -- open_picker() builtin fallback (no snacks)
    do
      ---@type table
      local captured = {}
      local orig_get_current_buf = vim.api.nvim_get_current_buf
      local orig_get_current_win = vim.api.nvim_get_current_win
      local orig_buf_get_lines = vim.api.nvim_buf_get_lines
      local orig_buf_set_lines = vim.api.nvim_buf_set_lines
      local orig_win_is_valid = vim.api.nvim_win_is_valid
      local orig_set_current_win = vim.api.nvim_set_current_win
      local orig_list_bufs = vim.api.nvim_list_bufs
      local orig_buf_get_name = vim.api.nvim_buf_get_name
      local orig_schedule = vim.schedule
      local orig_cmd = vim.cmd
      local orig_getcwd = vim.fn.getcwd
      local orig_executable = vim.fn.executable
      local orig_filereadable = vim.fn.filereadable
      local orig_globpath = vim.fn.globpath
      local orig_system = vim.system
      local orig_ui_select = vim.ui.select

      local function setup(initial_line)
        captured = {
          items = nil,
          lines = nil,
          set_lines_called = false,
          choose = function()
            return nil
          end,
        }
        vim.api.nvim_get_current_buf = function()
          return 1
        end
        vim.api.nvim_get_current_win = function()
          return 1
        end
        vim.api.nvim_buf_get_lines = function()
          return { initial_line }
        end
        vim.api.nvim_buf_set_lines = function(_, _, _, _, lines)
          captured.lines = lines
          captured.set_lines_called = true
        end
        vim.api.nvim_win_is_valid = function()
          return true
        end
        vim.api.nvim_set_current_win = function() end
        vim.api.nvim_list_bufs = function()
          return { 1, 2, 3, 4, 5, 6, 7 }
        end
        vim.api.nvim_buf_get_name = function(buf)
          if buf == 2 then
            return "/home/user/project/lua/test.lua"
          end
          if buf == 4 then
            return "term:///home/user/project//1:zsh"
          end
          return ""
        end
        vim.bo = {
          [1] = { buflisted = true, buftype = "", filetype = "briefing" },
          [2] = { buflisted = true, buftype = "", filetype = "lua" },
          [3] = { buflisted = true, buftype = "", filetype = "lua" },
          [4] = { buflisted = true, buftype = "terminal", filetype = "terminal" },
          [5] = { buflisted = true, buftype = "help", filetype = "help" },
          [6] = { buflisted = true, buftype = "", filetype = "briefing" },
          [7] = { buflisted = false, buftype = "", filetype = "lua" },
        }
        vim.schedule = function(fn)
          fn()
        end
        vim.cmd = function() end
        vim.fn.getcwd = function()
          return "/home/user/project"
        end
        vim.fn.executable = function(cmd)
          return cmd == "git" and 1 or 0
        end
        vim.fn.filereadable = function()
          return 1
        end
        vim.system = function(_args, _opts, on_exit)
          local completed = { code = 0, stdout = "lua/a.lua\0lua/b.lua\0" }
          if on_exit then
            on_exit(completed)
          end
          return {
            wait = function()
              return completed
            end,
          }
        end
        vim.ui.select = function(items, _opts, on_choice)
          captured.items = items
          local choice = captured.choose
          if type(choice) == "function" then
            choice = choice(items)
          end
          on_choice(choice)
        end
        package.loaded["snacks"] = nil
        package.preload["snacks"] = nil
      end

      local function restore()
        vim.api.nvim_get_current_buf = orig_get_current_buf
        vim.api.nvim_get_current_win = orig_get_current_win
        vim.api.nvim_buf_get_lines = orig_buf_get_lines
        vim.api.nvim_buf_set_lines = orig_buf_set_lines
        vim.api.nvim_win_is_valid = orig_win_is_valid
        vim.api.nvim_set_current_win = orig_set_current_win
        vim.api.nvim_list_bufs = orig_list_bufs
        vim.api.nvim_buf_get_name = orig_buf_get_name
        vim.schedule = orig_schedule
        vim.cmd = orig_cmd
        vim.fn.getcwd = orig_getcwd
        vim.fn.executable = orig_executable
        vim.fn.filereadable = orig_filereadable
        vim.fn.globpath = orig_globpath
        vim.system = orig_system
        vim.ui.select = orig_ui_select
        vim.bo = real_bo
        package.loaded["snacks"] = nil
        package.preload["snacks"] = nil
      end

      -- file fallback lists git files and inserts the chosen one
      do
        setup("Check #file:")
        captured.choose = function(items)
          return items[2]
        end
        picker.open_picker({ type = "file", pattern = "file", start_col = 7, line_nr = 1 })
        eq(captured.items and captured.items[1], "/home/user/project/lua/a.lua", "builtin fallback lists git files")
        eq(captured.lines and captured.lines[1], "Check #file:lua/b.lua ", "builtin fallback inserts chosen file")
        restore()
      end

      -- buffer fallback lists named buffers besides the briefing buffer
      do
        setup("Check #buffer:")
        captured.choose = function(items)
          return items[1]
        end
        picker.open_picker({ type = "buffer", pattern = "buffer", start_col = 7, line_nr = 1 })
        eq(
          captured.items and #captured.items,
          1,
          "builtin fallback lists only listed normal named buffers besides briefing"
        )
        eq(captured.lines and captured.lines[1], "Check #file:lua/test.lua ", "builtin fallback inserts chosen buffer")
        restore()
      end

      -- cancelling the fallback leaves the line untouched
      do
        setup("Check #file:")
        picker.open_picker({ type = "file", pattern = "file", start_col = 7, line_nr = 1 })
        eq(captured.set_lines_called, false, "builtin fallback cancel leaves line untouched")
        restore()
      end

      -- without git, file listing falls back to rg (async)
      do
        setup("Check #file:")
        vim.fn.executable = function(cmd)
          return cmd == "rg" and 1 or 0
        end
        vim.system = function(args, _opts, on_exit)
          eq(args[1], "rg", "builtin fallback without git uses rg")
          if on_exit then
            on_exit({ code = 0, stdout = "lua/rg.lua\n" })
          end
          return {}
        end
        captured.choose = function(items)
          return items[1]
        end
        picker.open_picker({ type = "file", pattern = "file", start_col = 7, line_nr = 1 })
        eq(captured.items and captured.items[1], "/home/user/project/lua/rg.lua", "builtin fallback lists rg files")
        eq(captured.lines and captured.lines[1], "Check #file:lua/rg.lua ", "builtin fallback inserts rg file")
        restore()
      end

      -- without git/rg/fd, file listing falls back to glob (hidden excluded)
      do
        setup("Check #file:")
        vim.fn.executable = function()
          return 0
        end
        vim.fn.globpath = function()
          return {
            "/home/user/project/lua/glob.lua",
            "/home/user/project/.git/config",
            "/home/user/project/.hidden/secret.lua",
            "/home/user/project/lua/.hidden.lua",
          }
        end
        captured.choose = function(items)
          return items[1]
        end
        picker.open_picker({ type = "file", pattern = "file", start_col = 7, line_nr = 1 })
        eq(captured.items and #captured.items, 1, "builtin fallback glob excludes hidden paths")
        eq(captured.lines and captured.lines[1], "Check #file:lua/glob.lua ", "builtin fallback inserts glob file")
        restore()
      end

      -- snacks appearing after a fallback use is picked up on the next open
      do
        setup("Check #file:")
        local snacks_called = false
        package.loaded["snacks"] = {
          picker = {
            files = function(_)
              snacks_called = true
            end,
          },
        }
        picker.open_picker({ type = "file", pattern = "file", start_col = 7, line_nr = 1 })
        eq(snacks_called, true, "picker re-detects snacks on each open")
        restore()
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
