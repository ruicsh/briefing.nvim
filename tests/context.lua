-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq
  local check = h.check
  local eq_deep = h.eq_deep

  -- ===== context.lua =====
  local context = require("briefing.context")
  local buffer_resolver = require("briefing.context.buffer")
  local config = require("briefing.config")

  -- ---------------------------------------------------------------------------
  -- Helpers
  -- ---------------------------------------------------------------------------

  local function reset()
    config.setup()
    package.loaded["briefing.context"] = nil
    package.loaded["briefing.context.buffer"] = nil
  end

  -- ---------------------------------------------------------------------------
  --- context.parse()
  -- ---------------------------------------------------------------------------

  -- briefing.context.parse()
  do
    -- returns an empty table for an empty string
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        context = require("briefing.context")
        eq_deep(context.parse(""), {}, "returns an empty table for an empty string")
        reset()
      end
      test_case()
    end

    -- returns an empty table when no tokens present
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        context = require("briefing.context")
        eq_deep(context.parse("hello world"), {}, "returns an empty table when no tokens present")
        reset()
      end
      test_case()
    end

    -- parses a bare #buffer token
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        context = require("briefing.context")
        local tokens = context.parse("#buffer")
        eq(#tokens, 1, "parses a bare #buffer token")
        local tokens_1 = assert(tokens[1])
        eq(tokens_1.type, "context", "parses a bare #buffer token")
        eq(tokens_1.name, "buffer", "parses a bare #buffer token")
        eq(tokens_1.suboption, nil, "parses a bare #buffer token")
        eq(tokens_1.raw, "#buffer", "parses a bare #buffer token")
        reset()
      end
      test_case()
    end

    -- parses #diff:buffer suboption
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        context = require("briefing.context")
        local tokens = context.parse("#diff:buffer")
        eq(#tokens, 1, "parses #diff:buffer suboption")
        local tokens_1 = assert(tokens[1])
        eq(tokens_1.name, "diff", "parses #diff:buffer suboption")
        eq(tokens_1.suboption, "buffer", "parses #diff:buffer suboption")
        eq(tokens_1.raw, "#diff:buffer", "parses #diff:buffer suboption")
        reset()
      end
      test_case()
    end

    -- parses a token in the middle of a sentence
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        context = require("briefing.context")
        local tokens = context.parse("Please review #buffer and let me know")
        eq(#tokens, 1, "parses a token in the middle of a sentence")
        local tokens_1 = assert(tokens[1])
        eq(tokens_1.name, "buffer", "parses a token in the middle of a sentence")
        reset()
      end
      test_case()
    end

    -- parses a token at the start of a line
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        context = require("briefing.context")
        local tokens = context.parse("intro\n#buffer\nend")
        eq(#tokens, 1, "parses a token at the start of a line")
        local tokens_1 = assert(tokens[1])
        eq(tokens_1.name, "buffer", "parses a token at the start of a line")
        reset()
      end
      test_case()
    end

    -- parses multiple tokens in order
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        context = require("briefing.context")
        local tokens = context.parse("#diff:buffer fix and #buffer")
        eq(#tokens, 2, "parses multiple tokens in order")
        local tokens_1 = assert(tokens[1])
        local tokens_2 = assert(tokens[2])
        eq(tokens_1.suboption, "buffer", "parses multiple tokens in order")
        eq(tokens_2.suboption, nil, "parses multiple tokens in order")
        reset()
      end
      test_case()
    end

    -- does NOT parse a token that is not preceded by whitespace or start
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        context = require("briefing.context")
        local tokens = context.parse("foo#buffer")
        eq_deep(tokens, {}, "does NOT parse a token that is not preceded by whitespace or start")
        reset()
      end
      test_case()
    end

    -- parses #bufferfoo as a single token named 'bufferfoo', not as #buffer
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        context = require("briefing.context")
        local tokens = context.parse("#bufferfoo")
        eq(#tokens, 1, "parses #bufferfoo as a single token named 'bufferfoo', not as #buffer")
        local tokens_1 = assert(tokens[1])
        eq(tokens_1.name, "bufferfoo", "parses #bufferfoo as a single token named 'bufferfoo', not as #buffer")
        reset()
      end
      test_case()
    end

    -- is case-sensitive: #Buffer is not parsed as #buffer
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        context = require("briefing.context")
        local tokens = context.parse("#Buffer")
        -- #Buffer parses as a token with name "Buffer", not "buffer"
        eq(#tokens, 1, "is case-sensitive: #Buffer is not parsed as #buffer")
        local tokens_1 = assert(tokens[1])
        eq(tokens_1.name, "Buffer", "is case-sensitive: #Buffer is not parsed as #buffer")
        reset()
      end
      test_case()
    end

    -- parses unknown token names without error
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        context = require("briefing.context")
        local tokens = context.parse("#unknownvar")
        eq(#tokens, 1, "parses unknown token names without error")
        local tokens_1 = assert(tokens[1])
        eq(tokens_1.name, "unknownvar", "parses unknown token names without error")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  --- context.resolve()
  -- ---------------------------------------------------------------------------

  -- briefing.context.resolve()
  do
    -- returns nil for an unknown token name
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        package.loaded["briefing.context.buffer"] = nil
        context = require("briefing.context")
        local token = { type = "context", name = "unknown", suboption = nil, raw = "#unknown" }
        eq(context.resolve(token, nil), nil, "returns nil for an unknown token name")
        reset()
      end
      test_case()
    end

    -- delegates #buffer to buffer.resolve()
    do
      local test_case = function()
        package.loaded["briefing.context"] = nil
        package.loaded["briefing.context.buffer"] = nil
        context = require("briefing.context")
        ---@type table|nil
        local called_with = nil
        package.loaded["briefing.context.buffer"] = {
          resolve = function(prev_winid)
            called_with = { prev_winid = prev_winid }
            return "resolved"
          end,
        }

        local token = { type = "context", name = "buffer", suboption = nil, raw = "#buffer" }
        local result = context.resolve(token, 42)

        eq(result, "resolved", "delegates #buffer to buffer.resolve()")
        eq(assert(called_with).prev_winid, 42, "delegates #buffer to buffer.resolve()")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  --- context.buffer.resolve() — #buffer
  -- ---------------------------------------------------------------------------

  -- briefing.context.buffer.resolve() #buffer
  do
    ---@type integer|nil
    local test_bufnr
    ---@type integer|nil
    local test_winid

    -- returns a non-empty string
    do
      local test_case = function()
        package.loaded["briefing.context.buffer"] = nil
        buffer_resolver = require("briefing.context.buffer")

        -- Create a scratch buffer with known content
        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.bo[test_bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, { "local x = 1", "return x" })

        -- Open it in a window so we can pass a valid winid
        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 10,
          height = 2,
          col = 0,
          row = 0,
          style = "minimal",
        })
        local result = buffer_resolver.resolve(test_winid)
        check(result ~= nil, "returns a non-empty string")
        eq(#result > 0, true, "returns a non-empty string")
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        package.loaded["briefing.context.buffer"] = nil
      end
      test_case()
    end

    -- includes the buffer content
    do
      local test_case = function()
        package.loaded["briefing.context.buffer"] = nil
        buffer_resolver = require("briefing.context.buffer")

        -- Create a scratch buffer with known content
        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.bo[test_bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, { "local x = 1", "return x" })

        -- Open it in a window so we can pass a valid winid
        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 10,
          height = 2,
          col = 0,
          row = 0,
          style = "minimal",
        })
        local result = buffer_resolver.resolve(test_winid)
        eq(result:find("local x = 1") ~= nil, true, "includes the buffer content")
        eq(result:find("return x") ~= nil, true, "includes the buffer content")
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        package.loaded["briefing.context.buffer"] = nil
      end
      test_case()
    end

    -- includes the line count
    do
      local test_case = function()
        package.loaded["briefing.context.buffer"] = nil
        buffer_resolver = require("briefing.context.buffer")

        -- Create a scratch buffer with known content
        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.bo[test_bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, { "local x = 1", "return x" })

        -- Open it in a window so we can pass a valid winid
        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 10,
          height = 2,
          col = 0,
          row = 0,
          style = "minimal",
        })
        local result = buffer_resolver.resolve(test_winid)
        eq(result:find("lines 1%-2") ~= nil, true, "includes the line count")
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        package.loaded["briefing.context.buffer"] = nil
      end
      test_case()
    end

    -- includes the filetype as fenced code language
    do
      local test_case = function()
        package.loaded["briefing.context.buffer"] = nil
        buffer_resolver = require("briefing.context.buffer")

        -- Create a scratch buffer with known content
        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.bo[test_bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, { "local x = 1", "return x" })

        -- Open it in a window so we can pass a valid winid
        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 10,
          height = 2,
          col = 0,
          row = 0,
          style = "minimal",
        })
        local result = buffer_resolver.resolve(test_winid)
        eq(result:find("```lua") ~= nil, true, "includes the filetype as fenced code language")
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        package.loaded["briefing.context.buffer"] = nil
      end
      test_case()
    end

    -- uses the current window buffer when prev_winid is nil
    do
      local test_case = function()
        package.loaded["briefing.context.buffer"] = nil
        buffer_resolver = require("briefing.context.buffer")

        -- Create a scratch buffer with known content
        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.bo[test_bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, { "local x = 1", "return x" })

        -- Open it in a window so we can pass a valid winid
        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 10,
          height = 2,
          col = 0,
          row = 0,
          style = "minimal",
        })
        -- The current window shows test_bufnr (we opened it); set it as current
        vim.api.nvim_set_current_win(test_winid)
        local result = buffer_resolver.resolve(nil)
        eq(result:find("local x = 1") ~= nil, true, "uses the current window buffer when prev_winid is nil")
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        package.loaded["briefing.context.buffer"] = nil
      end
      test_case()
    end

    -- uses the current window buffer when prev_winid is invalid
    do
      local test_case = function()
        package.loaded["briefing.context.buffer"] = nil
        buffer_resolver = require("briefing.context.buffer")

        -- Create a scratch buffer with known content
        test_bufnr = vim.api.nvim_create_buf(false, true)
        vim.bo[test_bufnr].filetype = "lua"
        vim.api.nvim_buf_set_lines(test_bufnr, 0, -1, false, { "local x = 1", "return x" })

        -- Open it in a window so we can pass a valid winid
        test_winid = vim.api.nvim_open_win(test_bufnr, false, {
          relative = "editor",
          width = 10,
          height = 2,
          col = 0,
          row = 0,
          style = "minimal",
        })
        vim.api.nvim_set_current_win(test_winid)
        local result = buffer_resolver.resolve(99999)
        eq(result:find("local x = 1") ~= nil, true, "uses the current window buffer when prev_winid is invalid")
        if test_winid and vim.api.nvim_win_is_valid(test_winid) then
          vim.api.nvim_win_close(test_winid, true)
        end
        if test_bufnr and vim.api.nvim_buf_is_valid(test_bufnr) then
          vim.api.nvim_buf_delete(test_bufnr, { force = true })
        end
        package.loaded["briefing.context.buffer"] = nil
      end
      test_case()
    end
  end
end
