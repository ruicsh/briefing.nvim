-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq

  -- ===== buffers.lua =====
  local config = require("briefing.config")

  -- ---------------------------------------------------------------------------
  -- Helpers
  -- ---------------------------------------------------------------------------

  local function reset()
    config.setup()
    package.loaded["briefing.context"] = nil
    package.loaded["briefing.context.buffers"] = nil
    package.loaded["briefing.context.util"] = nil
  end

  -- ---------------------------------------------------------------------------
  -- context/buffers.lua
  -- ---------------------------------------------------------------------------

  -- briefing.context.buffers.resolve() #buffers
  do
    ---@type any
    local buffers_resolver
    ---@type table
    local test_bufs
    ---@type table
    local test_wins

    -- returns empty string and warns when no listed buffers exist
    do
      local test_case = function()
        package.loaded["briefing.context.buffers"] = nil
        package.loaded["briefing.context.util"] = nil
        buffers_resolver = require("briefing.context.buffers")

        -- Clear any leftover test buffers/windows
        test_bufs = {}
        test_wins = {}
        -- Create an unlisted buffer only
        local bufnr = vim.api.nvim_create_buf(false, true)
        vim.bo[bufnr].buflisted = false
        table.insert(test_bufs, bufnr)

        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        local result = buffers_resolver.resolve()

        vim.notify = orig
        eq(result, "", "returns empty string and warns when no listed buffers exist")
        eq(notified_level, vim.log.levels.WARN, "returns empty string and warns when no listed buffers exist")
        for _, winid in ipairs(test_wins) do
          if vim.api.nvim_win_is_valid(winid) then
            vim.api.nvim_win_close(winid, true)
          end
        end
        for _, cleanup_bufnr in ipairs(test_bufs) do
          if vim.api.nvim_buf_is_valid(cleanup_bufnr) then
            vim.api.nvim_buf_delete(cleanup_bufnr, { force = true })
          end
        end
        reset()
      end
      test_case()
    end

    -- includes content from a single listed buffer
    do
      local test_case = function()
        package.loaded["briefing.context.buffers"] = nil
        package.loaded["briefing.context.util"] = nil
        buffers_resolver = require("briefing.context.buffers")

        -- Clear any leftover test buffers/windows
        test_bufs = {}
        test_wins = {}
        local bufnr = vim.api.nvim_create_buf(true, false)
        vim.bo[bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "local x = 1", "return x" })
        vim.api.nvim_buf_set_name(bufnr, vim.fn.getcwd() .. "/test_buffer.lua")
        table.insert(test_bufs, bufnr)

        local result = buffers_resolver.resolve()

        eq(result:find("test_buffer.lua") ~= nil, true, "includes content from a single listed buffer")
        eq(result:find("local x = 1") ~= nil, true, "includes content from a single listed buffer")
        eq(result:find("return x") ~= nil, true, "includes content from a single listed buffer")
        eq(result:find("```lua") ~= nil, true, "includes content from a single listed buffer")
        for _, winid in ipairs(test_wins) do
          if vim.api.nvim_win_is_valid(winid) then
            vim.api.nvim_win_close(winid, true)
          end
        end
        for _, cleanup_bufnr in ipairs(test_bufs) do
          if vim.api.nvim_buf_is_valid(cleanup_bufnr) then
            vim.api.nvim_buf_delete(cleanup_bufnr, { force = true })
          end
        end
        reset()
      end
      test_case()
    end

    -- includes content from multiple listed buffers
    do
      local test_case = function()
        package.loaded["briefing.context.buffers"] = nil
        package.loaded["briefing.context.util"] = nil
        buffers_resolver = require("briefing.context.buffers")

        -- Clear any leftover test buffers/windows
        test_bufs = {}
        test_wins = {}
        local buf1 = vim.api.nvim_create_buf(true, false)
        vim.bo[buf1].filetype = "lua"
        vim.api.nvim_buf_set_lines(buf1, 0, -1, false, { "-- buffer 1" })
        vim.api.nvim_buf_set_name(buf1, vim.fn.getcwd() .. "/buf1.lua")
        table.insert(test_bufs, buf1)

        local buf2 = vim.api.nvim_create_buf(true, false)
        vim.bo[buf2].filetype = "python"
        vim.api.nvim_buf_set_lines(buf2, 0, -1, false, { "# buffer 2" })
        vim.api.nvim_buf_set_name(buf2, vim.fn.getcwd() .. "/buf2.py")
        table.insert(test_bufs, buf2)

        local result = buffers_resolver.resolve()

        eq(result:find("buf1.lua") ~= nil, true, "includes content from multiple listed buffers")
        eq(result:find("buf2.py") ~= nil, true, "includes content from multiple listed buffers")
        eq(result:find("-- buffer 1") ~= nil, true, "includes content from multiple listed buffers")
        eq(result:find("# buffer 2") ~= nil, true, "includes content from multiple listed buffers")
        for _, winid in ipairs(test_wins) do
          if vim.api.nvim_win_is_valid(winid) then
            vim.api.nvim_win_close(winid, true)
          end
        end
        for _, cleanup_bufnr in ipairs(test_bufs) do
          if vim.api.nvim_buf_is_valid(cleanup_bufnr) then
            vim.api.nvim_buf_delete(cleanup_bufnr, { force = true })
          end
        end
        reset()
      end
      test_case()
    end

    -- excludes unlisted buffers
    do
      local test_case = function()
        package.loaded["briefing.context.buffers"] = nil
        package.loaded["briefing.context.util"] = nil
        buffers_resolver = require("briefing.context.buffers")

        -- Clear any leftover test buffers/windows
        test_bufs = {}
        test_wins = {}
        local listed_buf = vim.api.nvim_create_buf(true, false)
        vim.bo[listed_buf].filetype = "lua"
        vim.api.nvim_buf_set_lines(listed_buf, 0, -1, false, { "-- listed" })
        vim.api.nvim_buf_set_name(listed_buf, vim.fn.getcwd() .. "/listed.lua")
        table.insert(test_bufs, listed_buf)

        local unlisted_buf = vim.api.nvim_create_buf(false, true)
        vim.bo[unlisted_buf].filetype = "python"
        vim.api.nvim_buf_set_lines(unlisted_buf, 0, -1, false, { "# unlisted" })
        vim.api.nvim_buf_set_name(unlisted_buf, vim.fn.getcwd() .. "/unlisted.py")
        table.insert(test_bufs, unlisted_buf)

        local result = buffers_resolver.resolve()

        eq(result:find("listed.lua") ~= nil, true, "excludes unlisted buffers")
        eq(result:find("-- listed") ~= nil, true, "excludes unlisted buffers")
        eq(result:find("unlisted.py") ~= nil, false, "excludes unlisted buffers")
        eq(result:find("# unlisted") ~= nil, false, "excludes unlisted buffers")
        for _, winid in ipairs(test_wins) do
          if vim.api.nvim_win_is_valid(winid) then
            vim.api.nvim_win_close(winid, true)
          end
        end
        for _, cleanup_bufnr in ipairs(test_bufs) do
          if vim.api.nvim_buf_is_valid(cleanup_bufnr) then
            vim.api.nvim_buf_delete(cleanup_bufnr, { force = true })
          end
        end
        reset()
      end
      test_case()
    end

    -- excludes buffers with empty names
    do
      local test_case = function()
        package.loaded["briefing.context.buffers"] = nil
        package.loaded["briefing.context.util"] = nil
        buffers_resolver = require("briefing.context.buffers")

        -- Clear any leftover test buffers/windows
        test_bufs = {}
        test_wins = {}
        local bufnr = vim.api.nvim_create_buf(true, false)
        vim.bo[bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "-- has content" })
        -- Don't set a name, so name is empty
        table.insert(test_bufs, bufnr)

        local result = buffers_resolver.resolve()

        -- Since the buffer has no name, format_buf_content returns nil
        -- and the buffer should not appear in output
        eq(result == "" or result:find("has content") == nil, true, "excludes buffers with empty names")
        for _, winid in ipairs(test_wins) do
          if vim.api.nvim_win_is_valid(winid) then
            vim.api.nvim_win_close(winid, true)
          end
        end
        for _, cleanup_bufnr in ipairs(test_bufs) do
          if vim.api.nvim_buf_is_valid(cleanup_bufnr) then
            vim.api.nvim_buf_delete(cleanup_bufnr, { force = true })
          end
        end
        reset()
      end
      test_case()
    end

    -- excludes the briefing buffer itself
    do
      local test_case = function()
        package.loaded["briefing.context.buffers"] = nil
        package.loaded["briefing.context.util"] = nil
        buffers_resolver = require("briefing.context.buffers")

        -- Clear any leftover test buffers/windows
        test_bufs = {}
        test_wins = {}
        local briefing_buf = vim.api.nvim_create_buf(true, false)
        vim.bo[briefing_buf].filetype = "briefing"
        vim.api.nvim_buf_set_lines(briefing_buf, 0, -1, false, { "-- briefing content" })
        vim.api.nvim_buf_set_name(briefing_buf, vim.fn.getcwd() .. "/briefing.md")
        table.insert(test_bufs, briefing_buf)

        local other_buf = vim.api.nvim_create_buf(true, false)
        vim.bo[other_buf].filetype = "lua"
        vim.api.nvim_buf_set_lines(other_buf, 0, -1, false, { "-- other content" })
        vim.api.nvim_buf_set_name(other_buf, vim.fn.getcwd() .. "/other.lua")
        table.insert(test_bufs, other_buf)

        local result = buffers_resolver.resolve()

        eq(result:find("other.lua") ~= nil, true, "excludes the briefing buffer itself")
        eq(result:find("briefing.md") ~= nil, false, "excludes the briefing buffer itself")
        eq(result:find("briefing content") ~= nil, false, "excludes the briefing buffer itself")
        for _, winid in ipairs(test_wins) do
          if vim.api.nvim_win_is_valid(winid) then
            vim.api.nvim_win_close(winid, true)
          end
        end
        for _, cleanup_bufnr in ipairs(test_bufs) do
          if vim.api.nvim_buf_is_valid(cleanup_bufnr) then
            vim.api.nvim_buf_delete(cleanup_bufnr, { force = true })
          end
        end
        reset()
      end
      test_case()
    end

    -- includes line count for each buffer
    do
      local test_case = function()
        package.loaded["briefing.context.buffers"] = nil
        package.loaded["briefing.context.util"] = nil
        buffers_resolver = require("briefing.context.buffers")

        -- Clear any leftover test buffers/windows
        test_bufs = {}
        test_wins = {}
        local bufnr = vim.api.nvim_create_buf(true, false)
        vim.bo[bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "line1", "line2", "line3" })
        vim.api.nvim_buf_set_name(bufnr, vim.fn.getcwd() .. "/lines.lua")
        table.insert(test_bufs, bufnr)

        local result = buffers_resolver.resolve()

        eq(result:find("lines 1%-3") ~= nil, true, "includes line count for each buffer")
        for _, winid in ipairs(test_wins) do
          if vim.api.nvim_win_is_valid(winid) then
            vim.api.nvim_win_close(winid, true)
          end
        end
        for _, cleanup_bufnr in ipairs(test_bufs) do
          if vim.api.nvim_buf_is_valid(cleanup_bufnr) then
            vim.api.nvim_buf_delete(cleanup_bufnr, { force = true })
          end
        end
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- context.resolve() delegation
  -- ---------------------------------------------------------------------------

  -- briefing.context.resolve() #buffers
  do
    ---@type any
    local context

    -- delegates #buffers to buffers.resolve()
    do
      local test_case = function()
        reset()
        context = require("briefing.context")
        local called = false
        package.loaded["briefing.context.buffers"] = {
          resolve = function()
            called = true
            return "all buffers"
          end,
        }
        local token = { type = "context", name = "buffers", suboption = nil, raw = "#buffers" }
        local result = context.resolve(token, nil)

        eq(result, "all buffers", "delegates #buffers to buffers.resolve()")
        eq(called, true, "delegates #buffers to buffers.resolve()")
        reset()
      end
      test_case()
    end
  end
end
