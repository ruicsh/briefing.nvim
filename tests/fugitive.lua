-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq
  local check = h.check

  -- ===== fugitive.lua =====
  local fugitive = require("briefing.context.fugitive")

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

  -- ---------------------------------------------------------------------------
  -- is_git_diff() tests
  -- ---------------------------------------------------------------------------

  -- briefing.context.fugitive.is_git_diff()
  do
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid

    -- returns true for git filetype buffers
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({ "some diff content" }, "/tmp/git-diff-buffer", "git")
        test_winid = create_test_window(test_bufnr)

        eq(fugitive.is_git_diff(test_winid), true, "returns true for git filetype buffers")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns false for non-git filetype buffers
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        eq(fugitive.is_git_diff(test_winid), false, "returns false for non-git filetype buffers")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns false for fugitive filetype buffers
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/repo/.git/index", "fugitive")
        test_winid = create_test_window(test_bufnr)

        eq(fugitive.is_git_diff(test_winid), false, "returns false for fugitive filetype buffers")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- is_fugitive() tests
  -- ---------------------------------------------------------------------------

  -- briefing.context.fugitive.is_fugitive()
  do
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid

    -- returns true for fugitive:// buffers
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({ "some content" }, "fugitive:///path/to/repo//commit123/lua/file.lua")
        test_winid = create_test_window(test_bufnr)

        eq(fugitive.is_fugitive(test_winid), true, "returns true for fugitive:// buffers")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns true for fugitive filetype summary buffers
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/repo/.git/index", "fugitive")
        test_winid = create_test_window(test_bufnr)

        eq(fugitive.is_fugitive(test_winid), true, "returns true for fugitive filetype summary buffers")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns false for regular buffers
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        eq(fugitive.is_fugitive(test_winid), false, "returns false for regular buffers")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns true for fugitive filetype even without index in name
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        -- Any fugitive filetype buffer is considered a fugitive summary buffer
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/repo/.git/config", "fugitive")
        test_winid = create_test_window(test_bufnr)

        eq(fugitive.is_fugitive(test_winid), true, "returns true for fugitive filetype even without index in name")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- get_filename() tests
  -- ---------------------------------------------------------------------------

  -- briefing.context.fugitive.get_filename()
  do
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid
    ---@type any
    local orig_current_win

    -- extracts filename from fugitive:// URL
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        orig_current_win = vim.api.nvim_get_current_win
        test_bufnr = create_test_buffer({ "some content" }, "fugitive:///path/to/repo//commit123/lua/file.lua")
        test_winid = create_test_window(test_bufnr)

        local filename = fugitive.get_filename(test_winid)
        eq(filename, "lua/file.lua", "extracts filename from fugitive:// URL")
        cleanup(test_bufnr, test_winid)
        vim.api.nvim_get_current_win = orig_current_win
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns nil for non-fugitive buffer
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        orig_current_win = vim.api.nvim_get_current_win
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        local filename = fugitive.get_filename(test_winid)
        eq(filename, nil, "returns nil for non-fugitive buffer")
        cleanup(test_bufnr, test_winid)
        vim.api.nvim_get_current_win = orig_current_win
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- get_context() tests
  -- ---------------------------------------------------------------------------

  -- briefing.context.fugitive.get_context()
  do
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid

    -- returns hunk context with path for fugitive:// buffers
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({ "some content" }, "fugitive:///path/to/repo//commit123/lua/file.lua")
        test_winid = create_test_window(test_bufnr)

        local ctx = fugitive.get_context(test_winid)
        check(ctx ~= nil, "returns hunk context with path for fugitive:// buffers")
        assert(ctx)
        eq(ctx.type, "hunk", "returns hunk context with path for fugitive:// buffers")
        eq(ctx.path, "lua/file.lua", "returns hunk context with path for fugitive:// buffers")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns hunk context with path for diff lines in summary buffer
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({
          "Unstaged changes:",
          "M lua/file.lua",
          " +added line",
          " -removed line",
        }, "/path/to/repo/.git/index", "fugitive")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 3, 0 }) -- On the + line

        local ctx = fugitive.get_context(test_winid)
        check(ctx ~= nil, "returns hunk context with path for diff lines in summary buffer")
        assert(ctx)
        eq(ctx.type, "hunk", "returns hunk context with path for diff lines in summary buffer")
        eq(ctx.path, "lua/file.lua", "returns hunk context with path for diff lines in summary buffer")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns hunk context for diff lines without leading space
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({
          "M lua/file.lua",
          "+added line", -- No leading space
        }, "/path/to/repo/.git/index", "fugitive")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 2, 0 }) -- On the + line

        local ctx = fugitive.get_context(test_winid)
        check(ctx ~= nil, "returns hunk context for diff lines without leading space")
        assert(ctx)
        eq(ctx.type, "hunk", "returns hunk context for diff lines without leading space")
        eq(ctx.path, "lua/file.lua", "returns hunk context for diff lines without leading space")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns hunk context for removed lines without leading space
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({
          "M lua/file.lua",
          "-removed line", -- No leading space
        }, "/path/to/repo/.git/index", "fugitive")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 2, 0 }) -- On the - line

        local ctx = fugitive.get_context(test_winid)
        check(ctx ~= nil, "returns hunk context for removed lines without leading space")
        assert(ctx)
        eq(ctx.type, "hunk", "returns hunk context for removed lines without leading space")
        eq(ctx.path, "lua/file.lua", "returns hunk context for removed lines without leading space")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns hunk context for fugitive:// summary buffer with no-space diff lines
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({
          "M lua/file.lua",
          "+added line", -- No leading space
        }, "fugitive:///path/to/repo/.git//", "fugitive")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 2, 0 }) -- On the + line

        local ctx = fugitive.get_context(test_winid)
        check(ctx ~= nil, "returns hunk context for fugitive:// summary buffer with no-space diff lines")
        assert(ctx)
        eq(ctx.type, "hunk", "returns hunk context for fugitive:// summary buffer with no-space diff lines")
        eq(ctx.path, "lua/file.lua", "returns hunk context for fugitive:// summary buffer with no-space diff lines")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns file context for filename lines in summary buffer
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        -- Mock expand('<cfile>') to return the filename
        local orig_expand = vim.fn.expand
        vim.fn.expand = function(what)
          if what == "<cfile>" then
            return "lua/file.lua"
          end
          return orig_expand(what)
        end

        test_bufnr = create_test_buffer({
          "Unstaged changes:",
          "M lua/file.lua",
        }, "/path/to/repo/.git/index", "fugitive")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 2, 0 }) -- On the filename line

        local ctx = fugitive.get_context(test_winid)

        vim.fn.expand = orig_expand -- Restore

        check(ctx ~= nil, "returns file context for filename lines in summary buffer")
        assert(ctx)
        eq(ctx.type, "file", "returns file context for filename lines in summary buffer")
        eq(ctx.path, "lua/file.lua", "returns file context for filename lines in summary buffer")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns nil for regular buffers
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({ "some content" }, "/path/to/file.lua", "lua")
        test_winid = create_test_window(test_bufnr)

        local ctx = fugitive.get_context(test_winid)
        eq(ctx, nil, "returns nil for regular buffers")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- get_context() tests for git diff buffers (filetype=git)
  -- ---------------------------------------------------------------------------

  -- briefing.context.fugitive.get_context() git diff buffers
  do
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid

    -- returns hunk context when cursor is on a diff line in git buffer
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({
          "diff --git a/lua/file.lua b/lua/file.lua",
          "index abc123..def456 100644",
          "--- a/lua/file.lua",
          "+++ b/lua/file.lua",
          "@@ -1,3 +1,3 @@",
          " context line",
          "-removed line",
          "+added line",
          " context line",
        }, "/tmp/git-diff", "git")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 8, 0 }) -- On "+added line"

        local ctx = fugitive.get_context(test_winid)
        check(ctx ~= nil, "returns hunk context when cursor is on a diff line in git buffer")
        assert(ctx)
        eq(ctx.type, "hunk", "returns hunk context when cursor is on a diff line in git buffer")
        eq(ctx.path, "lua/file.lua", "returns hunk context when cursor is on a diff line in git buffer")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns hunk context when cursor is on a removed line
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({
          "diff --git a/lua/file.lua b/lua/file.lua",
          "--- a/lua/file.lua",
          "+++ b/lua/file.lua",
          "@@ -1,3 +1,3 @@",
          " context line",
          "-removed line",
          "+added line",
        }, "/tmp/git-diff", "git")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 6, 0 }) -- On "-removed line"

        local ctx = fugitive.get_context(test_winid)
        check(ctx ~= nil, "returns hunk context when cursor is on a removed line")
        assert(ctx)
        eq(ctx.type, "hunk", "returns hunk context when cursor is on a removed line")
        eq(ctx.path, "lua/file.lua", "returns hunk context when cursor is on a removed line")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns diff context when cursor is not on a hunk line
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({
          "diff --git a/lua/file.lua b/lua/file.lua",
          "--- a/lua/file.lua",
          "+++ b/lua/file.lua",
          "@@ -1,3 +1,3 @@",
          " context line",
        }, "/tmp/git-diff", "git")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 1, 0 }) -- On "diff --git" line

        local ctx = fugitive.get_context(test_winid)
        check(ctx ~= nil, "returns diff context when cursor is not on a hunk line")
        assert(ctx)
        eq(ctx.type, "diff", "returns diff context when cursor is not on a hunk line")
        eq(ctx.path, "lua/file.lua", "returns diff context when cursor is not on a hunk line")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns hunk context without path when filename cannot be determined
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({
          "@@ -1,3 +1,3 @@",
          " context line",
          "+added line",
        }, "/tmp/git-diff", "git")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 3, 0 }) -- On "+added line"

        local ctx = fugitive.get_context(test_winid)
        check(ctx ~= nil, "returns hunk context without path when filename cannot be determined")
        assert(ctx)
        eq(ctx.type, "hunk", "returns hunk context without path when filename cannot be determined")
        eq(ctx.path, nil, "returns hunk context without path when filename cannot be determined")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end

    -- returns diff context without path when filename cannot be determined
    do
      local test_case = function()
        package.loaded["briefing.context.fugitive"] = nil
        fugitive = require("briefing.context.fugitive")
        test_bufnr = create_test_buffer({
          "@@ -1,3 +1,3 @@",
          " context line",
        }, "/tmp/git-diff", "git")
        test_winid = create_test_window(test_bufnr)
        vim.api.nvim_win_set_cursor(test_winid, { 1, 0 }) -- On header line

        local ctx = fugitive.get_context(test_winid)
        check(ctx ~= nil, "returns diff context without path when filename cannot be determined")
        assert(ctx)
        eq(ctx.type, "diff", "returns diff context without path when filename cannot be determined")
        eq(ctx.path, nil, "returns diff context without path when filename cannot be determined")
        cleanup(test_bufnr, test_winid)
        package.loaded["briefing.context.fugitive"] = nil
      end
      test_case()
    end
  end
end
