-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq
  local check = h.check

  -- ===== adapter.lua =====
  local config = require("briefing.config")

  -- ---------------------------------------------------------------------------
  -- Helpers
  -- ---------------------------------------------------------------------------

  local function reset()
    config.setup()
    package.loaded["briefing.adapter"] = nil
    package.loaded["briefing.adapter.callback"] = nil
    package.loaded["briefing.adapter.sidekick"] = nil
    package.loaded["briefing.context"] = nil
    package.loaded["briefing.context.buffer"] = nil
    package.loaded["sidekick.cli"] = nil
    package.loaded["sidekick.cli.session"] = nil
    package.loaded["sidekick.cli.state"] = nil
    package.loaded["sidekick.text"] = nil
    package.preload["sidekick.cli"] = nil
    package.preload["sidekick.cli.session"] = nil
    package.preload["sidekick.cli.state"] = nil
    package.preload["sidekick.text"] = nil
    package.preload["briefing.context"] = nil
  end

  -- Minimal fake tokens list for tests that don't care about token content
  local no_tokens = {}

  -- Minimal sidekick.text stub: to_text(str) → sidekick.Text[] (one chunk per line)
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

  -- Extract the plain string from a sidekick.Text[] (for assertions).
  -- Each element is a line (sidekick.Text = sidekick.Chunk[]).
  -- Joins lines with "\n" and concatenates all chunk strings per line.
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

  -- Fake sidekick.cli.State for State.with() callbacks: format reuses
  -- text_to_string; send/submit/focus record into `recorded`.
  ---@param recorded table
  ---@return table
  local function fake_state(recorded)
    return {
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
      terminal = {
        focus = function()
          recorded.focused = true
        end,
      },
    }
  end

  -- ---------------------------------------------------------------------------
  -- adapter.get() — factory dispatch
  -- ---------------------------------------------------------------------------

  -- briefing.adapter.get()
  do
    -- returns the callback adapter when config.adapter.name = 'callback'
    do
      local test_case = function()
        reset()
        config.setup({ adapter = { name = "callback" } })
        package.loaded["briefing.adapter"] = nil
        local adapter_mod = require("briefing.adapter")
        local callback_mod = require("briefing.adapter.callback")
        eq(adapter_mod.get(), callback_mod, "returns the callback adapter when config.adapter.name = 'callback'")
        reset()
      end
      test_case()
    end

    -- returns the sidekick adapter when config.adapter.name = 'sidekick'
    do
      local test_case = function()
        reset()
        config.setup({ adapter = { name = "sidekick" } })
        package.loaded["briefing.adapter"] = nil
        local adapter_mod = require("briefing.adapter")
        local sidekick_mod = require("briefing.adapter.sidekick")
        eq(adapter_mod.get(), sidekick_mod, "returns the sidekick adapter when config.adapter.name = 'sidekick'")
        reset()
      end
      test_case()
    end

    -- returns a custom table adapter when adapter.name is a table
    do
      local test_case = function()
        reset()
        local custom = { send = function() end }
        config.setup({ adapter = { name = custom } })
        package.loaded["briefing.adapter"] = nil
        local adapter_mod = require("briefing.adapter")
        eq(adapter_mod.get(), custom, "returns a custom table adapter when adapter.name is a table")
        reset()
      end
      test_case()
    end

    -- defaults to sidekick adapter when no adapter is configured
    do
      local test_case = function()
        reset()
        config.setup()
        package.loaded["briefing.adapter"] = nil
        local adapter_mod = require("briefing.adapter")
        local sidekick_mod = require("briefing.adapter.sidekick")
        eq(adapter_mod.get(), sidekick_mod, "defaults to sidekick adapter when no adapter is configured")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- callback adapter
  -- ---------------------------------------------------------------------------

  -- briefing.adapter.callback
  do
    ---@type any
    local callback_adapter

    -- calls the configured callback with the resolved text (no tokens)
    do
      local test_case = function()
        reset()
        callback_adapter = require("briefing.adapter.callback")
        ---@type string|nil
        local received = nil
        config.setup({
          adapter = {
            name = "callback",
            callback = function(text)
              received = text
            end,
          },
        })

        callback_adapter.send("hello world", no_tokens, nil)
        eq(received, "hello world", "calls the configured callback with the resolved text (no tokens)")
        reset()
      end
      test_case()
    end

    -- copies to clipboard when no callback is configured
    do
      local test_case = function()
        reset()
        callback_adapter = require("briefing.adapter.callback")
        config.setup({ adapter = { name = "callback" } })

        local setreg_called = false
        local orig_setreg = vim.fn.setreg
        vim.fn.setreg = function(reg, val)
          if reg == "+" then
            setreg_called = true
          end
          return orig_setreg(reg, val)
        end

        local orig_notify = vim.notify
        vim.notify = function() end

        callback_adapter.send("clip me", no_tokens, nil)

        vim.fn.setreg = orig_setreg
        vim.notify = orig_notify
        eq(setreg_called, true, "copies to clipboard when no callback is configured")
        reset()
      end
      test_case()
    end

    -- notifies INFO when copying to clipboard
    do
      local test_case = function()
        reset()
        callback_adapter = require("briefing.adapter.callback")
        config.setup({ adapter = { name = "callback" } })

        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        local orig_setreg = vim.fn.setreg
        vim.fn.setreg = function() end

        callback_adapter.send("clip me", no_tokens, nil)

        vim.notify = orig
        vim.fn.setreg = orig_setreg
        eq(notified_level, vim.log.levels.INFO, "notifies INFO when copying to clipboard")
        reset()
      end
      test_case()
    end

    -- substitutes a #buffer token with its resolved content
    do
      local test_case = function()
        reset()
        callback_adapter = require("briefing.adapter.callback")
        -- Stub context resolver
        package.loaded["briefing.context"] = {
          resolve = function()
            return "BUFFER_CONTENT"
          end,
        }

        ---@type string|nil
        local received = nil
        config.setup({
          adapter = {
            callback = function(text)
              received = text
            end,
          },
        })

        local tokens = { { type = "context", name = "buffer", suboption = nil, raw = "#buffer" } }
        callback_adapter.send("Review: #buffer please", tokens, nil)

        eq(received, "Review: BUFFER_CONTENT please", "substitutes a #buffer token with its resolved content")
        reset()
      end
      test_case()
    end

    -- leaves unresolvable tokens in place
    do
      local test_case = function()
        reset()
        callback_adapter = require("briefing.adapter.callback")
        package.loaded["briefing.context"] = {
          resolve = function()
            return nil
          end,
        }

        ---@type string|nil
        local received = nil
        config.setup({
          adapter = {
            callback = function(text)
              received = text
            end,
          },
        })

        local tokens = { { type = "context", name = "unknown", suboption = nil, raw = "#unknown" } }
        callback_adapter.send("see #unknown token", tokens, nil)

        eq(received, "see #unknown token", "leaves unresolvable tokens in place")
        reset()
      end
      test_case()
    end

    -- notifies WARN and does not call callback when resolved text is empty
    do
      local test_case = function()
        reset()
        callback_adapter = require("briefing.adapter.callback")
        package.loaded["briefing.context"] = {
          resolve = function()
            return ""
          end,
        }

        local callback_called = false
        local notified_level = nil
        local notified_message = nil
        local orig_notify = vim.notify
        vim.notify = function(msg, level)
          notified_message = msg
          notified_level = level
        end

        config.setup({
          adapter = {
            name = "callback",
            callback = function()
              callback_called = true
            end,
          },
        })

        local tokens = { { type = "context", name = "diff", suboption = nil, raw = "#diff" } }
        callback_adapter.send("#diff", tokens, nil)

        vim.notify = orig_notify
        eq(notified_level, vim.log.levels.WARN, "notifies WARN and does not call callback when resolved text is empty")
        eq(
          notified_message,
          "Briefing: prompt is empty after resolving tokens",
          "notifies WARN and does not call callback when resolved text is empty"
        )
        eq(callback_called, false, "notifies WARN and does not call callback when resolved text is empty")
        reset()
      end
      test_case()
    end

    -- notifies WARN and does not copy to clipboard when resolved text is only whitespace
    do
      local test_case = function()
        reset()
        callback_adapter = require("briefing.adapter.callback")
        package.loaded["briefing.context"] = {
          resolve = function()
            return "   \n\t  "
          end,
        }

        local setreg_called = false
        local orig_setreg = vim.fn.setreg
        vim.fn.setreg = function(reg, val)
          if reg == "+" then
            setreg_called = true
          end
          return orig_setreg(reg, val)
        end

        local notified_level = nil
        local orig_notify = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        config.setup({ adapter = { name = "callback" } })

        local tokens = { { type = "context", name = "diff", suboption = nil, raw = "#diff" } }
        callback_adapter.send("#diff", tokens, nil)

        vim.notify = orig_notify
        vim.fn.setreg = orig_setreg
        eq(
          notified_level,
          vim.log.levels.WARN,
          "notifies WARN and does not copy to clipboard when resolved text is only whitespace"
        )
        eq(setreg_called, false, "notifies WARN and does not copy to clipboard when resolved text is only whitespace")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- sidekick adapter
  -- ---------------------------------------------------------------------------

  -- briefing.adapter.sidekick
  do
    ---@type any
    local sidekick_adapter

    -- self-resolves #buffer inline when tool is not opencode
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        ---@type table|nil
        local received = nil
        package.preload["sidekick.cli"] = function()
          return {
            send = function(opts)
              received = opts
            end,
          }
        end

        -- mock context.resolve to return a known string
        package.loaded["briefing.context"] = {
          resolve = function()
            return "INLINED"
          end,
        }

        local tokens = { { type = "context", name = "buffer", suboption = nil, raw = "#buffer" } }
        sidekick_adapter.send("Review: #buffer thanks", tokens, nil)

        check(received ~= nil, "self-resolves #buffer inline when tool is not opencode")
        assert(received)
        eq(
          text_to_string(received.text),
          "Review: INLINED thanks",
          "self-resolves #buffer inline when tool is not opencode"
        )
        eq(received.name, nil, "self-resolves #buffer inline when tool is not opencode")
        reset()
      end
      test_case()
    end

    -- translates #buffer to @<path> when tool is opencode and prev_winid is valid
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        ---@type table|nil
        local received = nil
        package.preload["sidekick.cli"] = function()
          return {
            send = function(opts)
              received = opts
            end,
          }
        end

        config.setup({ adapter = { sidekick = { tool = "opencode" } } })

        -- create a real named buffer and a window to use as prev_winid
        local bufnr = vim.api.nvim_create_buf(true, false)
        vim.api.nvim_buf_set_name(bufnr, "/tmp/test_briefing_file.lua")
        local winid = vim.api.nvim_open_win(bufnr, false, {
          relative = "editor",
          width = 10,
          height = 1,
          row = 0,
          col = 0,
        })

        local expected_path = vim.api.nvim_buf_get_name(bufnr)

        local tokens = { { type = "context", name = "buffer", suboption = nil, raw = "#buffer" } }
        sidekick_adapter.send("Review: #buffer thanks", tokens, winid)

        vim.api.nvim_win_close(winid, true)
        vim.api.nvim_buf_delete(bufnr, { force = true })

        check(received ~= nil, "translates #buffer to @<path> when tool is opencode and prev_winid is valid")
        assert(received)
        eq(
          text_to_string(received.text),
          "Review: @" .. expected_path .. " thanks",
          "translates #buffer to @<path> when tool is opencode and prev_winid is valid"
        )
        eq(received.name, "opencode", "translates #buffer to @<path> when tool is opencode and prev_winid is valid")
        reset()
      end
      test_case()
    end

    -- self-resolves #diff:buffer inline even when tool is opencode
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        ---@type table|nil
        local received = nil
        package.preload["sidekick.cli"] = function()
          return {
            send = function(opts)
              received = opts
            end,
          }
        end

        package.loaded["briefing.context"] = {
          resolve = function()
            return "DIFF_CONTENT"
          end,
        }

        config.setup({ adapter = { sidekick = { tool = "opencode" } } })

        local tokens = { { type = "context", name = "diff", suboption = "buffer", raw = "#diff:buffer" } }
        sidekick_adapter.send("see #diff:buffer", tokens, nil)

        check(received ~= nil, "self-resolves #diff:buffer inline even when tool is opencode")
        assert(received)
        eq(
          text_to_string(received.text),
          "see DIFF_CONTENT",
          "self-resolves #diff:buffer inline even when tool is opencode"
        )
        reset()
      end
      test_case()
    end

    -- passes prompt unchanged when there are no tokens
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        ---@type table|nil
        local received = nil
        package.preload["sidekick.cli"] = function()
          return {
            send = function(opts)
              received = opts
            end,
          }
        end

        sidekick_adapter.send("plain prompt", no_tokens, nil)
        assert(received)
        eq(text_to_string(received.text), "plain prompt", "passes prompt unchanged when there are no tokens")
        eq(received.name, nil, "passes prompt unchanged when there are no tokens")
        reset()
      end
      test_case()
    end

    -- forwards adapter.sidekick.tool as name to sidekick_cli.send()
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        ---@type table|nil
        local received = nil
        package.preload["sidekick.cli"] = function()
          return {
            send = function(opts)
              received = opts
            end,
          }
        end

        config.setup({ adapter = { sidekick = { tool = "opencode" } } })

        sidekick_adapter.send("plain prompt", no_tokens, nil)
        assert(received)
        eq(
          text_to_string(received.text),
          "plain prompt",
          "forwards adapter.sidekick.tool as name to sidekick_cli.send()"
        )
        eq(received.name, "opencode", "forwards adapter.sidekick.tool as name to sidekick_cli.send()")
        eq(received.submit, true, "forwards adapter.sidekick.tool as name to sidekick_cli.send()")
        reset()
      end
      test_case()
    end

    -- forwards submit = false when configured
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        ---@type table|nil
        local received = nil
        package.preload["sidekick.cli"] = function()
          return {
            send = function(opts)
              received = opts
            end,
          }
        end

        config.setup({ adapter = { sidekick = { tool = "opencode", submit = false } } })

        sidekick_adapter.send("plain prompt", no_tokens, nil)
        assert(received)
        eq(text_to_string(received.text), "plain prompt", "forwards submit = false when configured")
        eq(received.submit, false, "forwards submit = false when configured")
        reset()
      end
      test_case()
    end

    -- notifies ERROR when sidekick.nvim is not installed
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        package.loaded["sidekick.cli"] = nil
        package.preload["sidekick.cli"] = nil

        local notified_level = nil
        local orig = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        sidekick_adapter.send("hello", no_tokens, nil)

        vim.notify = orig
        eq(notified_level, vim.log.levels.ERROR, "notifies ERROR when sidekick.nvim is not installed")
        reset()
      end
      test_case()
    end

    -- calls State.with() to attach-and-send when a running session exists
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        local with_called = false
        ---@type table|nil
        local with_opts = nil
        package.preload["sidekick.cli.state"] = function()
          return {
            get = function()
              return { { tool = { name = "opencode" }, session = { id = "s1" } } }
            end,
            with = function(_cb, opts)
              with_called = true
              with_opts = opts
              -- do NOT invoke _cb — mirrors real async behaviour
            end,
          }
        end
        package.preload["sidekick.cli"] = function()
          return { send = function() end }
        end

        config.setup({ adapter = { sidekick = { tool = "opencode" } } })

        local result = sidekick_adapter.send("prompt", no_tokens, nil)

        eq(result, false, "returns false so briefing stays open until the State.with() callback fires")
        eq(with_called, true, "calls State.with() to attach-and-send when a running session exists")
        assert(with_opts)
        eq(with_opts.filter.name, "opencode", "calls State.with() to attach-and-send when a running session exists")
        eq(with_opts.filter.started, true, "calls State.with() to attach-and-send when a running session exists")
        eq(with_opts.filter.external, false, "calls State.with() to attach-and-send when a running session exists")
        eq(with_opts.attach, true, "calls State.with() to attach-and-send when a running session exists")
        eq(with_opts.show, true, "calls State.with() to attach-and-send when a running session exists")
        eq(with_opts.focus, false, "calls State.with() to attach-and-send when a running session exists")
        reset()
      end
      test_case()
    end

    -- State.with() callback sends to its session and closes the briefing window
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        local recorded = {}
        ---@type table|nil
        local cli_sent_opts = nil
        package.preload["sidekick.cli.state"] = function()
          return {
            get = function()
              return { { tool = { name = "opencode" }, session = { id = "s1" } } }
            end,
            with = function(cb, _opts)
              cb(fake_state(recorded)) -- invoke synchronously to simulate attach completing
            end,
          }
        end
        package.preload["sidekick.cli"] = function()
          return {
            send = function(opts)
              cli_sent_opts = opts
            end,
          }
        end
        local close_called = false
        local orig_ui = package.loaded["briefing.ui"]
        package.loaded["briefing.ui"] = {
          close = function()
            close_called = true
          end,
        }
        local orig_schedule = vim.schedule
        vim.schedule = function(fn)
          fn()
        end
        vim.t.briefing_winid = 4242

        config.setup({ adapter = { sidekick = { tool = "opencode" } } })

        sidekick_adapter.send("my prompt", no_tokens, nil)

        vim.schedule = orig_schedule
        package.loaded["briefing.ui"] = orig_ui
        vim.t.briefing_winid = nil
        local msg = recorded.msg
        local submitted = recorded.submitted
        local focused = recorded.focused
        eq(msg, "my prompt\n", "State.with() callback sends to its session and closes the briefing window")
        eq(submitted, true, "State.with() callback sends to its session and closes the briefing window")
        eq(focused, true, "State.with() callback sends to its session and closes the briefing window")
        eq(cli_sent_opts, nil, "State.with() callback sends to its session and closes the briefing window")
        eq(close_called, true, "State.with() callback sends to its session and closes the briefing window")
        reset()
      end
      test_case()
    end

    -- falls back to sidekick_cli.send() directly when no session is running and Session module is unavailable
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        local send_called = false
        local with_called = false
        package.preload["sidekick.cli.state"] = function()
          return {
            get = function()
              return {}
            end,
            with = function()
              with_called = true
            end,
          }
        end
        package.preload["sidekick.cli"] = function()
          return {
            send = function()
              send_called = true
            end,
          }
        end

        config.setup({ adapter = { sidekick = { tool = "opencode" } } })

        sidekick_adapter.send("prompt", no_tokens, nil)

        eq(
          with_called,
          false,
          "falls back to sidekick_cli.send() directly when no session is running and Session module is unavailable"
        )
        eq(
          send_called,
          true,
          "falls back to sidekick_cli.send() directly when no session is running and Session module is unavailable"
        )
        reset()
      end
      test_case()
    end

    -- pre-starts a local terminal session when no local session is running
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        ---@type table|nil
        local new_called_with = nil
        ---@type table|nil
        local attach_called_with = nil
        local send_called = false
        package.preload["sidekick.cli.session"] = function()
          return {
            attached = function()
              return {}
            end,
            detach = function() end,
            new = function(opts)
              new_called_with = opts
              return { tool = { name = opts.tool }, id = "new-session" }
            end,
            attach = function(session)
              attach_called_with = session
              return session
            end,
          }
        end
        package.preload["sidekick.cli.state"] = function()
          return {
            get = function()
              return {}
            end,
            with = function() end,
          }
        end
        package.preload["sidekick.cli"] = function()
          return {
            send = function()
              send_called = true
            end,
          }
        end

        config.setup({ adapter = { sidekick = { tool = "opencode" } } })

        sidekick_adapter.send("prompt", no_tokens, nil)

        check(new_called_with ~= nil, "pre-starts a local terminal session when no local session is running")
        assert(new_called_with)
        eq(new_called_with.tool, "opencode", "pre-starts a local terminal session when no local session is running")
        check(attach_called_with ~= nil, "pre-starts a local terminal session when no local session is running")
        assert(attach_called_with)
        eq(attach_called_with.id, "new-session", "pre-starts a local terminal session when no local session is running")
        eq(send_called, true, "pre-starts a local terminal session when no local session is running")
        reset()
      end
      test_case()
    end

    -- falls back to sidekick_cli.send() directly when only external sessions exist and Session module is unavailable
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        local send_called = false
        local with_called = false
        -- State.get() returns empty (external=false filter excludes external sessions)
        package.preload["sidekick.cli.state"] = function()
          return {
            get = function()
              return {}
            end,
            with = function()
              with_called = true
            end,
          }
        end
        package.preload["sidekick.cli"] = function()
          return {
            send = function()
              send_called = true
            end,
          }
        end

        config.setup({ adapter = { sidekick = { tool = "opencode" } } })

        sidekick_adapter.send("prompt", no_tokens, nil)

        eq(
          with_called,
          false,
          "falls back to sidekick_cli.send() directly when only external sessions exist and Session module is unavailable"
        )
        eq(
          send_called,
          true,
          "falls back to sidekick_cli.send() directly when only external sessions exist and Session module is unavailable"
        )
        reset()
      end
      test_case()
    end

    -- uses State.with() and defers the close when no tool is configured
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        local recorded = {}
        local cli_send_called = false
        ---@type fun(state: table|nil)|nil
        local with_cb = nil
        ---@type table|nil
        local with_opts = nil
        package.preload["sidekick.cli.state"] = function()
          return {
            get = function()
              return {}
            end,
            with = function(cb, opts)
              with_cb = cb
              with_opts = opts
              -- do NOT invoke cb — real State.with() resolves the tool
              -- picker asynchronously before calling it
            end,
          }
        end
        package.preload["sidekick.cli"] = function()
          return {
            send = function()
              cli_send_called = true
            end,
          }
        end
        local close_called = false
        local stub_ui = {
          close = function()
            close_called = true
          end,
        }
        local orig_ui = package.loaded["briefing.ui"]
        package.loaded["briefing.ui"] = stub_ui
        vim.t.briefing_winid = 4242

        config.setup({ adapter = { sidekick = {} } })

        local result = sidekick_adapter.send("prompt", no_tokens, nil)

        local captured_cb = with_cb
        local captured_opts = with_opts
        local close_before_cb = close_called
        package.loaded["briefing.ui"] = orig_ui
        vim.t.briefing_winid = nil
        eq(result, false, "uses State.with() and defers the close when no tool is configured")
        check(captured_cb ~= nil, "uses State.with() and defers the close when no tool is configured")
        assert(captured_opts)
        eq(captured_opts.attach, true, "uses State.with() and defers the close when no tool is configured")
        eq(captured_opts.show, true, "uses State.with() and defers the close when no tool is configured")
        eq(recorded.msg, nil, "uses State.with() and defers the close when no tool is configured")
        eq(cli_send_called, false, "uses State.with() and defers the close when no tool is configured")
        eq(close_before_cb, false, "uses State.with() and defers the close when no tool is configured")

        -- Simulate the user picking a tool in the picker.
        package.loaded["briefing.ui"] = stub_ui
        vim.t.briefing_winid = 4242
        local orig_schedule = vim.schedule
        vim.schedule = function(fn)
          fn()
        end
        assert(captured_cb)
        captured_cb(fake_state(recorded))
        vim.schedule = orig_schedule
        package.loaded["briefing.ui"] = orig_ui
        vim.t.briefing_winid = nil
        local msg = recorded.msg
        local submitted = recorded.submitted
        local focused = recorded.focused
        eq(msg, "prompt\n", "uses State.with() and defers the close when no tool is configured")
        eq(submitted, true, "uses State.with() and defers the close when no tool is configured")
        eq(focused, true, "uses State.with() and defers the close when no tool is configured")
        eq(cli_send_called, false, "uses State.with() and defers the close when no tool is configured")
        eq(close_called, true, "uses State.with() and defers the close when no tool is configured")
        reset()
      end
      test_case()
    end

    -- does not send or close when the State.with() callback has no state
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        local send_called = false
        ---@type fun(state: table|nil)|nil
        local with_cb = nil
        package.preload["sidekick.cli.state"] = function()
          return {
            get = function()
              return {}
            end,
            with = function(cb)
              with_cb = cb
            end,
          }
        end
        package.preload["sidekick.cli"] = function()
          return {
            send = function()
              send_called = true
            end,
          }
        end
        local close_called = false
        local orig_ui = package.loaded["briefing.ui"]
        package.loaded["briefing.ui"] = {
          close = function()
            close_called = true
          end,
        }
        vim.t.briefing_winid = 4242

        config.setup({ adapter = { sidekick = {} } })

        sidekick_adapter.send("prompt", no_tokens, nil)
        assert(with_cb)
        with_cb(nil)

        package.loaded["briefing.ui"] = orig_ui
        vim.t.briefing_winid = nil
        eq(send_called, false, "does not send or close when the State.with() callback has no state")
        eq(close_called, false, "does not send or close when the State.with() callback has no state")
        reset()
      end
      test_case()
    end

    -- does not close a briefing window reopened while the picker was open
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        local recorded = {}
        ---@type fun(state: table|nil)|nil
        local with_cb = nil
        package.preload["sidekick.cli.state"] = function()
          return {
            get = function()
              return {}
            end,
            with = function(cb)
              with_cb = cb
            end,
          }
        end
        package.preload["sidekick.cli"] = function()
          return { send = function() end }
        end
        local close_called = false
        local orig_ui = package.loaded["briefing.ui"]
        package.loaded["briefing.ui"] = {
          close = function()
            close_called = true
          end,
        }
        vim.t.briefing_winid = 4242

        config.setup({ adapter = { sidekick = {} } })

        sidekick_adapter.send("prompt", no_tokens, nil)
        -- Briefing was reopened meanwhile: a different window now holds the slot.
        vim.t.briefing_winid = 9999
        local orig_schedule = vim.schedule
        vim.schedule = function(fn)
          fn()
        end
        assert(with_cb)
        with_cb(fake_state(recorded))
        vim.schedule = orig_schedule
        package.loaded["briefing.ui"] = orig_ui
        vim.t.briefing_winid = nil
        local msg = recorded.msg
        eq(msg, "prompt\n", "does not close a briefing window reopened while the picker was open")
        eq(close_called, false, "does not close a briefing window reopened while the picker was open")
        reset()
      end
      test_case()
    end

    -- falls back to sidekick_cli.send() directly when no tool is configured and State is unavailable
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        local send_called = false
        package.preload["sidekick.cli"] = function()
          return {
            send = function()
              send_called = true
            end,
          }
        end

        config.setup({ adapter = { sidekick = {} } })

        local result = sidekick_adapter.send("prompt", no_tokens, nil)

        eq(
          result,
          true,
          "falls back to sidekick_cli.send() directly when no tool is configured and State is unavailable"
        )
        eq(
          send_called,
          true,
          "falls back to sidekick_cli.send() directly when no tool is configured and State is unavailable"
        )
        reset()
      end
      test_case()
    end

    -- notifies WARN and does not send when translated text is empty
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        package.loaded["briefing.context"] = {
          resolve = function()
            return ""
          end,
        }

        local send_called = false
        package.preload["sidekick.cli"] = function()
          return {
            send = function()
              send_called = true
            end,
          }
        end

        local notified_level = nil
        local notified_message = nil
        local orig_notify = vim.notify
        vim.notify = function(msg, level)
          notified_message = msg
          notified_level = level
        end

        config.setup({ adapter = { sidekick = { tool = "opencode" } } })

        local tokens = { { type = "context", name = "diff", suboption = nil, raw = "#diff" } }
        sidekick_adapter.send("#diff", tokens, nil)

        vim.notify = orig_notify
        eq(notified_level, vim.log.levels.WARN, "notifies WARN and does not send when translated text is empty")
        eq(
          notified_message,
          "Briefing: prompt is empty after resolving tokens",
          "notifies WARN and does not send when translated text is empty"
        )
        eq(send_called, false, "notifies WARN and does not send when translated text is empty")
        reset()
      end
      test_case()
    end

    -- notifies WARN and does not send when translated text is only whitespace
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        package.loaded["briefing.context"] = {
          resolve = function()
            return "   \n\t  "
          end,
        }

        local send_called = false
        package.preload["sidekick.cli"] = function()
          return {
            send = function()
              send_called = true
            end,
          }
        end

        local notified_level = nil
        local orig_notify = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        config.setup({ adapter = { sidekick = { tool = "opencode" } } })

        local tokens = { { type = "context", name = "diff", suboption = nil, raw = "#diff" } }
        sidekick_adapter.send("#diff", tokens, nil)

        vim.notify = orig_notify
        eq(
          notified_level,
          vim.log.levels.WARN,
          "notifies WARN and does not send when translated text is only whitespace"
        )
        eq(send_called, false, "notifies WARN and does not send when translated text is only whitespace")
        reset()
      end
      test_case()
    end

    -- does not pre-start a session when translated text is empty
    do
      local test_case = function()
        reset()
        stub_sidekick_text()
        sidekick_adapter = require("briefing.adapter.sidekick")
        package.loaded["briefing.context"] = {
          resolve = function()
            return ""
          end,
        }

        local new_called = false
        package.preload["sidekick.cli.session"] = function()
          return {
            new = function()
              new_called = true
              return { id = "test" }
            end,
            attach = function() end,
          }
        end
        package.preload["sidekick.cli.state"] = function()
          return {
            get = function()
              return {}
            end,
            with = function() end,
          }
        end

        local orig_notify = vim.notify
        vim.notify = function() end

        config.setup({ adapter = { sidekick = { tool = "opencode" } } })

        local tokens = { { type = "context", name = "diff", suboption = nil, raw = "#diff" } }
        sidekick_adapter.send("#diff", tokens, nil)

        vim.notify = orig_notify
        eq(new_called, false, "does not pre-start a session when translated text is empty")
        reset()
      end
      test_case()
    end
  end

  -- ---------------------------------------------------------------------------
  -- adapter.send() — top-level dispatch
  -- ---------------------------------------------------------------------------

  -- briefing.adapter.send()
  do
    -- dispatches to the configured adapter's send()
    do
      local test_case = function()
        reset()
        local called = false
        local custom = {
          send = function()
            called = true
          end,
        }
        config.setup({ adapter = { name = custom } })
        package.loaded["briefing.adapter"] = nil

        require("briefing.adapter").send("text", no_tokens, nil)
        eq(called, true, "dispatches to the configured adapter's send()")
        reset()
      end
      test_case()
    end
  end
end
