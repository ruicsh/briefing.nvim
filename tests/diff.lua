-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq

  -- ===== diff.lua =====
  local diff_resolver = require("briefing.context.diff")

  -- ---------------------------------------------------------------------------
  -- Helpers
  -- ---------------------------------------------------------------------------

  local function create_test_buffer(lines, filename)
    local bufnr = vim.api.nvim_create_buf(false, true)
    if filename then
      vim.api.nvim_buf_set_name(bufnr, filename)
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

  -- ---------------------------------------------------------------------------
  -- Mock git command helper
  -- ---------------------------------------------------------------------------

  local orig_system
  local mock_git_output = nil
  local mock_git_code = 0

  local function setup_mock_git()
    orig_system = vim.system
    vim.system = function(_args, _opts)
      return {
        wait = function()
          return {
            code = mock_git_code,
            stdout = mock_git_output or "",
            stderr = "",
          }
        end,
      }
    end
  end

  local function teardown_mock_git()
    vim.system = orig_system
    mock_git_output = nil
    mock_git_code = 0
  end

  -- ---------------------------------------------------------------------------
  -- #diff:hunk tests
  -- ---------------------------------------------------------------------------

  -- briefing.context.diff.resolve() #diff:hunk
  do
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid
    ---@type any
    local orig_notify
    ---@type table[]
    local notifications

    -- returns empty string for buffer with no filename
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        test_bufnr = create_test_buffer({ "line1", "line2", "line3" }, "/tmp/briefing_diff_test.lua")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_set_current_win(test_winid)
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        local unnamed_buf = create_test_buffer({ "line1" })
        local unnamed_win = create_test_window(unnamed_buf)
        vim.api.nvim_set_current_win(unnamed_win)

        local result = diff_resolver.resolve("hunk", unnamed_win)

        cleanup(unnamed_buf, unnamed_win)

        eq(result, "", "returns empty string for buffer with no filename")
        eq(#notifications, 1, "returns empty string for buffer with no filename")
        local notifications_1 = assert(notifications[1])
        eq(
          notifications_1.msg:find("buffer has no filename") ~= nil,
          true,
          "returns empty string for buffer with no filename"
        )
        eq(notifications_1.level, vim.log.levels.WARN, "returns empty string for buffer with no filename")
        cleanup(test_bufnr, test_winid)
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- returns empty string and warns when git diff fails
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        test_bufnr = create_test_buffer({ "line1", "line2", "line3" }, "/tmp/briefing_diff_test.lua")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_set_current_win(test_winid)
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        mock_git_code = 128
        mock_git_output = "fatal: not a git repo"

        local result = diff_resolver.resolve("hunk", test_winid)

        eq(result, "", "returns empty string and warns when git diff fails")
        eq(#notifications > 0, true, "returns empty string and warns when git diff fails")
        eq(
          notifications[#notifications].msg:find("git diff failed") ~= nil,
          true,
          "returns empty string and warns when git diff fails"
        )
        cleanup(test_bufnr, test_winid)
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- returns empty string when no changes found
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        test_bufnr = create_test_buffer({ "line1", "line2", "line3" }, "/tmp/briefing_diff_test.lua")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_set_current_win(test_winid)
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        mock_git_output = ""

        local result = diff_resolver.resolve("hunk", test_winid)

        eq(result, "", "returns empty string when no changes found")
        eq(#notifications, 1, "returns empty string when no changes found")
        local notifications_1 = assert(notifications[1])
        eq(notifications_1.msg:find("no changes found") ~= nil, true, "returns empty string when no changes found")
        cleanup(test_bufnr, test_winid)
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- returns wrapped diff when cursor is in a hunk
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        test_bufnr = create_test_buffer({ "line1", "line2", "line3" }, "/tmp/briefing_diff_test.lua")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_set_current_win(test_winid)
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        mock_git_output = [[diff --git a/file.lua b/file.lua
--- a/file.lua
+++ b/file.lua
@@ -1,3 +1,3 @@
 line1
-line2
+line2_modified
 line3
]]
        vim.api.nvim_win_set_cursor(test_winid, { 2, 0 }) -- Cursor on line 2

        local result = diff_resolver.resolve("hunk", test_winid)

        eq(result:find("```diff") ~= nil, true, "returns wrapped diff when cursor is in a hunk")
        eq(result:find("line2_modified") ~= nil, true, "returns wrapped diff when cursor is in a hunk")
        cleanup(test_bufnr, test_winid)
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- warns when cursor is not in any hunk
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        test_bufnr = create_test_buffer({ "line1", "line2", "line3" }, "/tmp/briefing_diff_test.lua")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_set_current_win(test_winid)
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        local large_bufnr =
          create_test_buffer({ "line1", "line2", "line3", "line4", "line5" }, "/tmp/briefing_diff_test2.lua")
        local large_winid = create_test_window(large_bufnr)
        vim.api.nvim_set_current_win(large_winid)

        mock_git_output = [[diff --git a/file.lua b/file.lua
--- a/file.lua
+++ b/file.lua
@@ -1,3 +1,3 @@
 line1
-line2
+line2_modified
 line3
]]
        vim.api.nvim_win_set_cursor(large_winid, { 5, 0 }) -- Cursor on line 5 (outside hunk 1-3)

        local result = diff_resolver.resolve("hunk", large_winid)

        cleanup(large_bufnr, large_winid)

        eq(result, "", "warns when cursor is not in any hunk")
        eq(#notifications > 0, true, "warns when cursor is not in any hunk")
        eq(
          notifications[#notifications].msg:find("cursor not in any hunk") ~= nil,
          true,
          "warns when cursor is not in any hunk"
        )
        cleanup(test_bufnr, test_winid)
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- #diff:<filename> tests
  -- ---------------------------------------------------------------------------

  -- briefing.context.diff.resolve() #diff:<filename>
  do
    ---@type any
    local orig_notify
    ---@type table[]
    local notifications

    -- returns file diff for tracked file
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        mock_git_output = [[diff --git a/lua/file.lua b/lua/file.lua
--- a/lua/file.lua
+++ b/lua/file.lua
@@ -1,3 +1,3 @@
 line1
-line2
+line2_modified
 line3
]]

        local result = diff_resolver.resolve("lua/file.lua")

        eq(result:find("```diff") ~= nil, true, "returns file diff for tracked file")
        eq(result:find("line2_modified") ~= nil, true, "returns file diff for tracked file")
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- handles untracked files
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        -- First call returns empty (untracked, no diff in index)
        local call_count = 0
        vim.system = function(_args, _opts)
          call_count = call_count + 1
          if call_count == 1 then
            -- unstaged diff - empty for untracked
            return {
              wait = function()
                return { code = 0, stdout = "", stderr = "" }
              end,
            }
          elseif call_count == 2 then
            -- staged diff - also empty
            return {
              wait = function()
                return { code = 0, stdout = "", stderr = "" }
              end,
            }
          else
            -- --no-index diff - full file as new
            return {
              wait = function()
                return {
                  code = 0,
                  stdout = [[diff --git /dev/null b/.gitignore
new file mode 100644
index 0000000..f1367a7
--- /dev/null
+++ b/.gitignore
@@ -0,0 +1,3 @@
+.spec/
+.nvim-dev/
+
]],
                  stderr = "",
                }
              end,
            }
          end
        end

        local result = diff_resolver.resolve(".gitignore")

        eq(result:find("```diff") ~= nil, true, "handles untracked files")
        eq(result:find("new file mode") ~= nil or result:find("%+") ~= nil, true, "handles untracked files")
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- returns empty string when git diff fails
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        mock_git_code = 128
        mock_git_output = "fatal: not a git repo"

        local result = diff_resolver.resolve("lua/file.lua")

        eq(result, "", "returns empty string when git diff fails")
        eq(#notifications > 0, true, "returns empty string when git diff fails")
        eq(
          notifications[#notifications].msg:find("git diff failed") ~= nil,
          true,
          "returns empty string when git diff fails"
        )
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- #diff:unstaged tests
  -- ---------------------------------------------------------------------------

  -- briefing.context.diff.resolve() #diff:unstaged
  do
    ---@type any
    local orig_notify
    ---@type table[]
    local notifications

    -- returns all unstaged changes
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        mock_git_output = [[diff --git a/file1.lua b/file1.lua
--- a/file1.lua
+++ b/file1.lua
@@ -1 +1 @@
-old
+new

diff --git a/file2.lua b/file2.lua
--- a/file2.lua
+++ b/file2.lua
@@ -1 +1 @@
-old2
+new2
]]

        local result = diff_resolver.resolve("unstaged")

        eq(result:find("```diff") ~= nil, true, "returns all unstaged changes")
        eq(result:find("file1.lua") ~= nil, true, "returns all unstaged changes")
        eq(result:find("file2.lua") ~= nil, true, "returns all unstaged changes")
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- defaults to buffer when suboption is nil
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        local bufnr = create_test_buffer({ "line1", "line2" }, vim.fn.getcwd() .. "/test.lua")
        local winid = create_test_window(bufnr)

        mock_git_output = "diff --git a/test.lua b/test.lua"

        local result = diff_resolver.resolve(nil, winid)

        cleanup(bufnr, winid)
        eq(result:find("```diff") ~= nil, true, "defaults to buffer when suboption is nil")
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- warns when no unstaged changes
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        mock_git_output = ""

        local result = diff_resolver.resolve("unstaged")

        eq(result, "", "warns when no unstaged changes")
        eq(#notifications, 1, "warns when no unstaged changes")
        local notifications_1 = assert(notifications[1])
        eq(notifications_1.msg:find("no unstaged changes") ~= nil, true, "warns when no unstaged changes")
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- #diff:staged tests
  -- ---------------------------------------------------------------------------

  -- briefing.context.diff.resolve() #diff:staged
  do
    ---@type any
    local orig_notify
    ---@type table[]
    local notifications

    -- returns all staged changes
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        mock_git_output = [[diff --git a/file1.lua b/file1.lua
--- a/file1.lua
+++ b/file1.lua
@@ -1 +1 @@
-old
+new
]]

        local result = diff_resolver.resolve("staged")

        eq(result:find("```diff") ~= nil, true, "returns all staged changes")
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- warns when no staged changes
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        mock_git_output = ""

        local result = diff_resolver.resolve("staged")

        eq(result, "", "warns when no staged changes")
        eq(#notifications, 1, "warns when no staged changes")
        local notifications_1 = assert(notifications[1])
        eq(notifications_1.msg:find("no staged changes") ~= nil, true, "warns when no staged changes")
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- #diff:<sha> tests
  -- ---------------------------------------------------------------------------

  -- briefing.context.diff.resolve() #diff:<sha>
  do
    ---@type any
    local orig_notify
    ---@type table[]
    local notifications

    -- returns commit diff for SHA
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        mock_git_output = [[commit abc123
Author: Test User <test@example.com>
Date: Mon Jan 1 00:00:00 2024

  Test commit

diff --git a/file.lua b/file.lua
--- a/file.lua
+++ b/file.lua
@@ -1 +1 @@
-old
+new
]]

        local result = diff_resolver.resolve("abc123")

        eq(result:find("```diff") ~= nil, true, "returns commit diff for SHA")
        eq(result:find("Test commit") ~= nil, true, "returns commit diff for SHA")
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end

    -- warns when git show fails
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        diff_resolver = require("briefing.context.diff")
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        setup_mock_git()
        mock_git_code = 128
        mock_git_output = "fatal: bad object"

        local result = diff_resolver.resolve("invalidsha")

        eq(result, "", "warns when git show fails")
        eq(#notifications > 0, true, "warns when git show fails")
        eq(notifications[#notifications].msg:find("git show failed") ~= nil, true, "warns when git show fails")
        vim.notify = orig_notify
        teardown_mock_git()
        package.loaded["briefing.context.diff"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- Git filetype buffer tests (filetype=git, e.g., from :Git diff HEAD %)
  -- ---------------------------------------------------------------------------

  -- briefing.context.diff.resolve() git filetype buffers
  do
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid
    ---@type any
    local orig_notify
    ---@type table[]
    local notifications

    local function create_git_diff_buffer(lines)
      local bufnr = vim.api.nvim_create_buf(false, true)
      vim.bo[bufnr].filetype = "git"
      if lines then
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
      end
      return bufnr
    end

    -- returns full diff content for #diff in git filetype buffer
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        package.loaded["briefing.context.fugitive"] = nil
        diff_resolver = require("briefing.context.diff")
        test_bufnr = create_git_diff_buffer({
          "diff --git a/lua/file.lua b/lua/file.lua",
          "index abc123..def456 100644",
          "--- a/lua/file.lua",
          "+++ b/lua/file.lua",
          "@@ -1,5 +1,5 @@",
          " line1",
          " line2",
          "-line3_old",
          "+line3_new",
          " line4",
          " line5",
        })
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_set_current_win(test_winid)
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        local result = diff_resolver.resolve(nil, test_winid)

        eq(result:find("```diff") ~= nil, true, "returns full diff content for #diff in git filetype buffer")
        eq(
          result:find("diff --git", 1, true) ~= nil,
          true,
          "returns full diff content for #diff in git filetype buffer"
        )
        eq(result:find("lua/file.lua") ~= nil, true, "returns full diff content for #diff in git filetype buffer")
        eq(
          result:find("-line3_old", 1, true) ~= nil,
          true,
          "returns full diff content for #diff in git filetype buffer"
        )
        eq(
          result:find("+line3_new", 1, true) ~= nil,
          true,
          "returns full diff content for #diff in git filetype buffer"
        )
        cleanup(test_bufnr, test_winid)
        vim.notify = orig_notify
        package.loaded["briefing.context.diff"] = nil
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- extracts single hunk when cursor is in a hunk
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        package.loaded["briefing.context.fugitive"] = nil
        diff_resolver = require("briefing.context.diff")
        test_bufnr = create_git_diff_buffer({
          "diff --git a/lua/file.lua b/lua/file.lua",
          "index abc123..def456 100644",
          "--- a/lua/file.lua",
          "+++ b/lua/file.lua",
          "@@ -1,5 +1,5 @@",
          " line1",
          " line2",
          "-line3_old",
          "+line3_new",
          " line4",
          " line5",
        })
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_set_current_win(test_winid)
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        vim.api.nvim_win_set_cursor(test_winid, { 8, 0 }) -- On "+line3_new"

        local result = diff_resolver.resolve("hunk", test_winid)

        eq(result:find("```diff") ~= nil, true, "extracts single hunk when cursor is in a hunk")
        eq(result:find("line3_new") ~= nil, true, "extracts single hunk when cursor is in a hunk")
        -- Should include headers
        eq(result:find("diff --git", 1, true) ~= nil, true, "extracts single hunk when cursor is in a hunk")
        eq(result:find("--- a/", 1, true) ~= nil, true, "extracts single hunk when cursor is in a hunk")
        eq(result:find("+++ b/", 1, true) ~= nil, true, "extracts single hunk when cursor is in a hunk")
        cleanup(test_bufnr, test_winid)
        vim.notify = orig_notify
        package.loaded["briefing.context.diff"] = nil
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- warns when cursor is before any hunk
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        package.loaded["briefing.context.fugitive"] = nil
        diff_resolver = require("briefing.context.diff")
        test_bufnr = create_git_diff_buffer({
          "diff --git a/lua/file.lua b/lua/file.lua",
          "index abc123..def456 100644",
          "--- a/lua/file.lua",
          "+++ b/lua/file.lua",
          "@@ -1,5 +1,5 @@",
          " line1",
          " line2",
          "-line3_old",
          "+line3_new",
          " line4",
          " line5",
        })
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_set_current_win(test_winid)
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        -- Create a buffer with a hunk
        local bufnr = create_git_diff_buffer({
          "diff --git a/file.lua b/file.lua",
          "--- a/file.lua",
          "+++ b/file.lua",
          "@@ -5,3 +5,3 @@", -- Hunk starts at file line 5
          " line1",
          "-line2",
          "+line2_new",
        })
        local winid = create_test_window(bufnr)
        vim.api.nvim_set_current_win(winid)
        vim.api.nvim_win_set_cursor(winid, { 2, 0 }) -- Line 2, before the hunk header at line 4

        local result = diff_resolver.resolve("hunk", winid)

        cleanup(bufnr, winid)

        eq(result, "", "warns when cursor is before any hunk")
        eq(#notifications > 0, true, "warns when cursor is before any hunk")
        eq(
          notifications[#notifications].msg:find("cursor not in any hunk") ~= nil,
          true,
          "warns when cursor is before any hunk"
        )
        cleanup(test_bufnr, test_winid)
        vim.notify = orig_notify
        package.loaded["briefing.context.diff"] = nil
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- extracts first hunk when cursor is there
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        package.loaded["briefing.context.fugitive"] = nil
        diff_resolver = require("briefing.context.diff")
        test_bufnr = create_git_diff_buffer({
          "diff --git a/lua/file.lua b/lua/file.lua",
          "index abc123..def456 100644",
          "--- a/lua/file.lua",
          "+++ b/lua/file.lua",
          "@@ -1,5 +1,5 @@",
          " line1",
          " line2",
          "-line3_old",
          "+line3_new",
          " line4",
          " line5",
        })
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_set_current_win(test_winid)
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        local bufnr = create_git_diff_buffer({
          "diff --git a/file.lua b/file.lua",
          "--- a/file.lua",
          "+++ b/file.lua",
          "@@ -1,3 +1,3 @@",
          " line1",
          "-line2_old",
          "+line2_new",
          " line3",
        })
        local winid = create_test_window(bufnr)
        vim.api.nvim_set_current_win(winid)
        vim.api.nvim_win_set_cursor(winid, { 7, 0 }) -- In hunk at "+line2_new"

        local result = diff_resolver.resolve("hunk", winid)

        cleanup(bufnr, winid)

        eq(result:find("```diff") ~= nil, true, "extracts first hunk when cursor is there")
        eq(result:find("line2_new") ~= nil, true, "extracts first hunk when cursor is there")
        cleanup(test_bufnr, test_winid)
        vim.notify = orig_notify
        package.loaded["briefing.context.diff"] = nil
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- handles diff with multiple files
    do
      local test_case = function()
        package.loaded["briefing.context.diff"] = nil
        package.loaded["briefing.context.fugitive"] = nil
        diff_resolver = require("briefing.context.diff")
        test_bufnr = create_git_diff_buffer({
          "diff --git a/lua/file.lua b/lua/file.lua",
          "index abc123..def456 100644",
          "--- a/lua/file.lua",
          "+++ b/lua/file.lua",
          "@@ -1,5 +1,5 @@",
          " line1",
          " line2",
          "-line3_old",
          "+line3_new",
          " line4",
          " line5",
        })
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_set_current_win(test_winid)
        orig_notify = vim.notify
        notifications = {}
        vim.notify = function(msg, level)
          table.insert(notifications, { msg = msg, level = level })
        end
        local bufnr = create_git_diff_buffer({
          "diff --git a/file1.lua b/file1.lua",
          "--- a/file1.lua",
          "+++ b/file1.lua",
          "@@ -1,3 +1,3 @@",
          " line1",
          "-line2_old",
          "+line2_new",
          " line3",
          "diff --git a/file2.lua b/file2.lua",
          "--- a/file2.lua",
          "+++ b/file2.lua",
          "@@ -1,3 +1,3 @@",
          " line1",
          "-line2_old",
          "+line2_new",
          " line3",
        })
        local winid = create_test_window(bufnr)
        vim.api.nvim_set_current_win(winid)
        vim.api.nvim_win_set_cursor(winid, { 6, 0 }) -- In first file's hunk

        local result = diff_resolver.resolve("hunk", winid)

        cleanup(bufnr, winid)

        eq(result:find("```diff") ~= nil, true, "handles diff with multiple files")
        eq(result:find("file1.lua") ~= nil, true, "handles diff with multiple files")
        eq(result:find("file2.lua") == nil, true, "handles diff with multiple files")
        cleanup(test_bufnr, test_winid)
        vim.notify = orig_notify
        package.loaded["briefing.context.diff"] = nil
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end
  end
end
