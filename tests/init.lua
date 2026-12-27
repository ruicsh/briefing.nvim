-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq
  local check = h.check

  -- ===== init.lua =====
  local config = require("briefing.config")
  local briefing = require("briefing")

  -- ---------------------------------------------------------------------------
  -- Helpers
  -- ---------------------------------------------------------------------------

  --- Clean up window / buffer / config between tests.
  local function reset()
    local winid = vim.t.briefing_winid
    if winid and vim.api.nvim_win_is_valid(winid) then
      vim.api.nvim_win_close(winid, true)
    end
    vim.t.briefing_winid = nil

    local bufnr = vim.t.briefing_bufnr
    if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
      vim.api.nvim_buf_delete(bufnr, { force = true })
    end
    vim.t.briefing_bufnr = nil

    config.setup()

    -- Remove any injected mock modules from the package cache so tests that
    -- install or remove sidekick don't bleed into each other.
    package.loaded["sidekick.cli"] = nil
    package.preload["sidekick.cli"] = nil
    package.loaded["sidekick.cli.session"] = nil
    package.preload["sidekick.cli.session"] = nil
    package.loaded["sidekick.cli.state"] = nil
    package.preload["sidekick.cli.state"] = nil
    package.loaded["sidekick.text"] = nil
    package.preload["sidekick.text"] = nil
    package.loaded["briefing.adapter"] = nil
    package.loaded["briefing.adapter.callback"] = nil
    package.loaded["briefing.adapter.sidekick"] = nil
    package.loaded["briefing.context"] = nil
  end

  -- Minimal sidekick.text stub used by tests that exercise the sidekick adapter.
  local function stub_sidekick_text()
    package.preload["sidekick.text"] = function()
      return {
        to_text = function(data)
          if type(data) == "string" then
            if data == "" then
              return {}
            end
            local lines = vim.split(data, "\n", { plain = true })
            return vim.tbl_map(function(s)
              return { { s } }
            end, lines)
          end
          return data
        end,
      }
    end
  end

  -- Extract a plain string from a sidekick.Text[] (reverses to_text).
  local function text_to_string(text)
    if not text then
      return nil
    end
    local lines = {}
    for _, line in ipairs(text) do
      local parts = {}
      for _, chunk in ipairs(line) do
        parts[#parts + 1] = chunk[1]
      end
      lines[#lines + 1] = table.concat(parts)
    end
    return table.concat(lines, "\n")
  end

  -- ---------------------------------------------------------------------------
  -- setup()
  -- ---------------------------------------------------------------------------

  -- briefing.setup()
  do
    -- delegates to config and updates options
    do
      local test_case = function()
        reset()
        briefing.setup({ window = { width = 55 } })
        eq(config.options.window.width, 55, "delegates to config and updates options")
        reset()
      end
      test_case()
    end

    -- preserves other defaults when called with partial opts
    do
      local test_case = function()
        reset()
        briefing.setup({ window = { border = "single" } })
        eq(config.options.window.border, "single", "preserves other defaults when called with partial opts")
        eq(config.options.window.width, 100, "preserves other defaults when called with partial opts")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- open() / close()
  -- ---------------------------------------------------------------------------

  -- briefing.open() / close()
  do
    -- open() creates a valid floating window
    do
      local test_case = function()
        reset()
        briefing.open()
        eq(vim.api.nvim_win_is_valid(vim.t.briefing_winid), true, "open() creates a valid floating window")
        reset()
      end
      test_case()
    end

    -- close() hides the window
    do
      local test_case = function()
        reset()
        briefing.open()
        local winid = vim.t.briefing_winid
        briefing.close()
        eq(vim.api.nvim_win_is_valid(winid), false, "close() hides the window")
        reset()
      end
      test_case()
    end

    -- close() sets briefing_winid to nil
    do
      local test_case = function()
        reset()
        briefing.open()
        briefing.close()
        eq(vim.t.briefing_winid, nil, "close() sets briefing_winid to nil")
        reset()
      end
      test_case()
    end

    -- close() preserves buffer content
    do
      local test_case = function()
        reset()
        briefing.open()
        local bufnr = vim.t.briefing_bufnr
        vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "persist me" })
        briefing.close()
        eq(vim.api.nvim_buf_is_valid(bufnr), true, "close() preserves buffer content")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- send()
  -- ---------------------------------------------------------------------------

  -- briefing.send()
  do
    -- Helper: set the briefing buffer to the given lines.
    local function set_buffer_text(lines)
      briefing.open()
      local bufnr = vim.t.briefing_bufnr
      vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
    end

    -- notifies WARN when the buffer is empty
    do
      local test_case = function()
        reset()
        briefing.open()

        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        briefing.send()

        vim.notify = orig
        eq(notified_level, vim.log.levels.WARN, "notifies WARN when the buffer is empty")
        reset()
      end
      test_case()
    end

    -- notifies WARN when the buffer contains only whitespace
    do
      local test_case = function()
        reset()
        set_buffer_text({ "   ", "\t", "" })

        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        briefing.send()

        vim.notify = orig
        eq(notified_level, vim.log.levels.WARN, "notifies WARN when the buffer contains only whitespace")
        reset()
      end
      test_case()
    end

    -- notifies WARN when the buffer contains only empty lines
    do
      local test_case = function()
        reset()
        set_buffer_text({ "", "", "" })

        local notified_level = nil
        local notified_message = nil
        local orig = vim.notify
        vim.notify = function(msg, level)
          notified_message = msg
          notified_level = level
        end

        briefing.send()

        vim.notify = orig
        eq(notified_level, vim.log.levels.WARN, "notifies WARN when the buffer contains only empty lines")
        eq(notified_message, "Briefing: prompt is empty", "notifies WARN when the buffer contains only empty lines")
        reset()
      end
      test_case()
    end

    -- notifies ERROR when using the sidekick adapter and sidekick.nvim is not installed
    do
      local test_case = function()
        reset()
        set_buffer_text({ "hello" })
        -- Configure the sidekick adapter
        config.setup({ adapter = { name = "sidekick" } })
        -- Ensure sidekick.cli is absent
        package.loaded["sidekick.cli"] = nil
        package.preload["sidekick.cli"] = nil

        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        briefing.send()

        vim.notify = orig
        eq(
          notified_level,
          vim.log.levels.ERROR,
          "notifies ERROR when using the sidekick adapter and sidekick.nvim is not installed"
        )
        reset()
      end
      test_case()
    end

    -- sends via sidekick adapter with the trimmed buffer text
    do
      local test_case = function()
        reset()
        set_buffer_text({ "  hello world  " })
        config.setup({ adapter = { name = "sidekick" } })
        stub_sidekick_text()

        ---@type table|nil
        local received = nil
        package.preload["sidekick.cli"] = function()
          return {
            send = function(opts)
              received = opts
            end,
          }
        end
        -- Force reload to pick up the preload stub
        package.loaded["sidekick.cli"] = nil

        briefing.send()

        check(received ~= nil, "sends via sidekick adapter with the trimmed buffer text")
        assert(received)
        eq(text_to_string(received.text), "hello world", "sends via sidekick adapter with the trimmed buffer text")
        reset()
      end
      test_case()
    end

    -- sends via sidekick adapter with multi-line text intact
    do
      local test_case = function()
        reset()
        set_buffer_text({ "line one", "line two" })
        config.setup({ adapter = { name = "sidekick" } })
        stub_sidekick_text()

        ---@type table|nil
        local received = nil
        package.preload["sidekick.cli"] = function()
          return {
            send = function(opts)
              received = opts
            end,
          }
        end
        package.loaded["sidekick.cli"] = nil

        briefing.send()

        check(received ~= nil, "sends via sidekick adapter with multi-line text intact")
        assert(received)
        eq(
          text_to_string(received.text),
          "line one\nline two",
          "sends via sidekick adapter with multi-line text intact"
        )
        reset()
      end
      test_case()
    end

    -- closes the window after a successful send
    do
      local test_case = function()
        reset()
        set_buffer_text({ "send this" })
        -- Use callback adapter with a no-op callback to avoid clipboard side effects
        config.setup({
          adapter = {
            name = "callback",
            callback = function() end,
          },
        })

        briefing.send()

        eq(vim.t.briefing_winid, nil, "closes the window after a successful send")
        reset()
      end
      test_case()
    end

    -- does not close the window until the sidekick State.with() callback fires
    do
      local test_case = function()
        reset()
        set_buffer_text({ "hello" })
        config.setup({ adapter = { name = "sidekick" } })
        stub_sidekick_text()

        local cli_send_called = false
        package.preload["sidekick.cli"] = function()
          return {
            send = function()
              cli_send_called = true
            end,
          }
        end
        package.loaded["sidekick.cli"] = nil
        local recorded = {}
        local fake_state = {
          tool = {
            name = "opencode",
            format = function(_, text)
              return text_to_string(text)
            end,
          },
          session = {
            send = function(_, msg)
              recorded.msg = msg
            end,
            submit = function()
              recorded.submitted = true
            end,
          },
        }
        ---@type fun(state: table)|nil
        local with_cb = nil
        package.preload["sidekick.cli.state"] = function()
          return {
            get = function()
              return {}
            end,
            with = function(cb)
              with_cb = cb
              -- do NOT invoke cb — real State.with() waits for the tool
              -- picker (or attach) before calling it
            end,
          }
        end
        package.loaded["sidekick.cli.state"] = nil

        briefing.send()

        local winid = vim.t.briefing_winid
        check(winid ~= nil, "does not close the window until the sidekick State.with() callback fires")
        assert(winid)
        eq(
          vim.api.nvim_win_is_valid(winid),
          true,
          "does not close the window until the sidekick State.with() callback fires"
        )
        eq(cli_send_called, false, "does not close the window until the sidekick State.with() callback fires")

        local orig_schedule = vim.schedule
        vim.schedule = function(fn)
          fn()
        end
        assert(with_cb)
        with_cb(fake_state)
        vim.schedule = orig_schedule

        local msg = recorded.msg
        local submitted = recorded.submitted
        eq(msg, "hello\n", "does not close the window until the sidekick State.with() callback fires")
        eq(submitted, true, "does not close the window until the sidekick State.with() callback fires")
        eq(cli_send_called, false, "does not close the window until the sidekick State.with() callback fires")
        eq(vim.t.briefing_winid, nil, "does not close the window until the sidekick State.with() callback fires")
        reset()
      end
      test_case()
    end

    -- stays open with its draft when the sidekick tool picker is cancelled
    do
      local test_case = function()
        reset()
        set_buffer_text({ "keep this draft" })
        config.setup({ adapter = { name = "sidekick" } })
        stub_sidekick_text()

        local cli_send_called = false
        package.preload["sidekick.cli"] = function()
          return {
            send = function()
              cli_send_called = true
            end,
          }
        end
        package.loaded["sidekick.cli"] = nil
        package.preload["sidekick.cli.state"] = function()
          return {
            get = function()
              return {}
            end,
            with = function()
              -- Picker cancelled: real State.with() never invokes the callback.
            end,
          }
        end
        package.loaded["sidekick.cli.state"] = nil

        briefing.send()

        local winid = vim.t.briefing_winid
        check(winid ~= nil, "stays open with its draft when the sidekick tool picker is cancelled")
        assert(winid)
        eq(
          vim.api.nvim_win_is_valid(winid),
          true,
          "stays open with its draft when the sidekick tool picker is cancelled"
        )
        eq(
          require("briefing.ui").get_text(),
          "keep this draft",
          "stays open with its draft when the sidekick tool picker is cancelled"
        )
        eq(cli_send_called, false, "stays open with its draft when the sidekick tool picker is cancelled")
        reset()
      end
      test_case()
    end

    -- does NOT close the window when the buffer is empty
    do
      local test_case = function()
        reset()
        briefing.open()
        local winid = vim.t.briefing_winid

        local orig = vim.notify
        vim.notify = function() end

        briefing.send()

        vim.notify = orig
        -- Window should still be open
        eq(vim.api.nvim_win_is_valid(winid), true, "does NOT close the window when the buffer is empty")
        reset()
      end
      test_case()
    end
  end
end
