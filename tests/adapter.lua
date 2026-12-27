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

  -- Hermetic tmux: discovery must never shell out to a real server in
  -- tests (it could paste a test prompt into a live agent pane).
  -- reset() installs this stub; tmux cases override it locally via
  -- stub_tmux(), capturing the stub as their "orig" to restore.
  local real_executable = vim.fn.executable
  local function tmux_off_executable(prog)
    if prog == "tmux" then
      return 0
    end
    return real_executable(prog)
  end

  local function reset()
    vim.fn.executable = tmux_off_executable
    vim.env.TMUX = ""
    vim.env.TMUX_PANE = nil
    config.setup()
    package.loaded["briefing.adapter"] = nil
    package.loaded["briefing.adapter.callback"] = nil
    package.loaded["briefing.adapter.terminal"] = nil
    package.loaded["briefing.adapter.terminal.tmux"] = nil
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

  -- Stub vim.system for tmux list-panes / ps / buffer commands and
  -- (optionally) vim.ui.select; records every system call. Returns the
  -- calls table and a restore function.
  ---@param opts? table  { panes?, ps?, panes_code?, panes_stderr?, load_code?, load_stderr?, select? }
  ---@return table[] calls, fun() restore
  local function stub_tmux(opts)
    opts = opts or {}
    local calls = {}
    local orig_system = vim.system
    local orig_executable = vim.fn.executable
    local orig_select = vim.ui.select
    vim.system = function(args, sopts)
      calls[#calls + 1] = { args = args, stdin = sopts and sopts.stdin or nil }
      local code, stdout, stderr = 0, "", ""
      if args[1] == "ps" then
        stdout = opts.ps or ""
      elseif args[2] == "list-panes" then
        code = opts.panes_code or 0
        stderr = opts.panes_stderr or ""
        stdout = opts.panes or ""
      elseif args[2] == "load-buffer" then
        code = opts.load_code or 0
        stderr = opts.load_stderr or ""
      end
      return {
        wait = function()
          return { code = code, stdout = stdout, stderr = stderr }
        end,
      }
    end
    vim.fn.executable = function(prog)
      if prog == "tmux" then
        return 1
      end
      return orig_executable(prog)
    end
    if opts.select then
      vim.ui.select = opts.select
    end
    local function restore()
      vim.system = orig_system
      vim.fn.executable = orig_executable
      vim.ui.select = orig_select
    end
    return calls, restore
  end

  ---@param calls table[]
  ---@param pane string
  ---@return boolean
  local function saw_paste_to(calls, pane)
    for _, call in ipairs(calls) do
      if call.args[2] == "paste-buffer" and vim.tbl_contains(call.args, pane) then
        return true
      end
    end
    return false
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

    -- returns the terminal adapter when config.adapter.name = 'terminal'
    do
      local test_case = function()
        reset()
        config.setup({ adapter = { name = "terminal" } })
        package.loaded["briefing.adapter"] = nil
        local adapter_mod = require("briefing.adapter")
        local terminal_mod = require("briefing.adapter.terminal")
        eq(adapter_mod.get(), terminal_mod, "returns the terminal adapter when config.adapter.name = 'terminal'")
        reset()
      end
      test_case()
    end

    -- defaults to terminal adapter when no adapter is configured
    do
      local test_case = function()
        reset()
        config.setup()
        package.loaded["briefing.adapter"] = nil
        local adapter_mod = require("briefing.adapter")
        local terminal_mod = require("briefing.adapter.terminal")
        eq(adapter_mod.get(), terminal_mod, "defaults to terminal adapter when no adapter is configured")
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
  -- terminal adapter (default)
  -- ---------------------------------------------------------------------------

  -- briefing.adapter.terminal
  do
    ---@type any
    local terminal_adapter

    ---@param name string
    ---@param job integer
    ---@return integer bufnr
    local function make_terminal_buf(name, job)
      -- 'buftype' cannot be set to "terminal" directly (E474); a real
      -- termopen() buffer is required, then renamed to the fake agent name.
      local bufnr = vim.api.nvim_create_buf(true, false)
      local winid =
        vim.api.nvim_open_win(bufnr, false, { relative = "editor", width = 10, height = 2, row = 0, col = 0 })
      vim.api.nvim_set_current_win(winid)
      vim.fn.termopen({ "cat" })
      vim.api.nvim_buf_set_name(bufnr, name)
      vim.b[bufnr].terminal_job_id = job
      return bufnr
    end

    ---@param bufnr integer
    local function delete_buf(bufnr)
      for _, winid in ipairs(vim.fn.win_findbuf(bufnr)) do
        pcall(vim.api.nvim_win_close, winid, true)
      end
      pcall(vim.api.nvim_buf_delete, bufnr, { force = true })
    end

    -- sends bracketed-paste payload to the only terminal job, tokens resolved inline
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = ""
        terminal_adapter = require("briefing.adapter.terminal")
        package.loaded["briefing.context"] = {
          resolve = function()
            return "INLINED"
          end,
        }
        local bufnr = make_terminal_buf("term://tmp//111:opencode", 4242)
        config.setup({ adapter = { name = "terminal" } })

        ---@type integer|nil
        local sent_job = nil
        ---@type string|nil
        local sent_data = nil
        local orig_chansend = vim.fn.chansend
        vim.fn.chansend = function(job, data)
          sent_job = job
          sent_data = data
          return #data
        end

        local tokens = { { type = "context", name = "buffer", suboption = nil, raw = "#buffer" } }
        local result = terminal_adapter.send("Review #buffer", tokens, nil)

        vim.fn.chansend = orig_chansend
        vim.env.TMUX = saved_tmux
        delete_buf(bufnr)

        eq(result, true, "terminal adapter sends to the only terminal job")
        eq(sent_job, 4242, "terminal adapter sends to the only terminal job")
        eq(sent_data, "\027[200~Review INLINED\027[201~\r", "terminal adapter bracketed-pastes with submit")
        reset()
      end
      test_case()
    end

    -- prefers the job running the configured command among several terminal jobs
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = ""
        terminal_adapter = require("briefing.adapter.terminal")
        local buf_oc = make_terminal_buf("term://tmp//222:opencode", 111)
        local buf_cl = make_terminal_buf("term://tmp//333:claude", 222)
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })

        ---@type integer|nil
        local sent_job = nil
        local orig_chansend = vim.fn.chansend
        vim.fn.chansend = function(job, data)
          sent_job = job
          return #data
        end

        local result = terminal_adapter.send("hello", no_tokens, nil)

        vim.fn.chansend = orig_chansend
        vim.env.TMUX = saved_tmux
        delete_buf(buf_oc)
        delete_buf(buf_cl)

        eq(result, true, "terminal adapter prefers the job running the configured command")
        eq(sent_job, 111, "terminal adapter prefers the job running the configured command")
        reset()
      end
      test_case()
    end

    -- refuses to guess when several terminal jobs are open and no command is configured
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = ""
        terminal_adapter = require("briefing.adapter.terminal")
        local buf_a = make_terminal_buf("term://tmp//444:opencode", 333)
        local buf_b = make_terminal_buf("term://tmp//555:claude", 444)
        config.setup({ adapter = { name = "terminal" } })

        local sent = false
        local orig_chansend = vim.fn.chansend
        vim.fn.chansend = function(_, data)
          sent = true
          return #data
        end
        local notified_level = nil
        local orig_notify = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        local result = terminal_adapter.send("hello", no_tokens, nil)

        vim.fn.chansend = orig_chansend
        vim.notify = orig_notify
        vim.env.TMUX = saved_tmux
        delete_buf(buf_a)
        delete_buf(buf_b)

        eq(result, false, "terminal adapter refuses ambiguous terminal jobs")
        eq(sent, false, "terminal adapter refuses ambiguous terminal jobs")
        eq(notified_level, vim.log.levels.ERROR, "terminal adapter refuses ambiguous terminal jobs")
        reset()
      end
      test_case()
    end

    -- notifies WARN and sends nothing when the resolved prompt is empty
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = ""
        terminal_adapter = require("briefing.adapter.terminal")
        package.loaded["briefing.context"] = {
          resolve = function()
            return ""
          end,
        }
        local bufnr = make_terminal_buf("term://tmp//666:opencode", 555)
        config.setup({ adapter = { name = "terminal" } })

        local sent = false
        local orig_chansend = vim.fn.chansend
        vim.fn.chansend = function(_, data)
          sent = true
          return #data
        end
        local notified_level = nil
        local orig_notify = vim.notify
        vim.notify = function(_, level)
          notified_level = level
        end

        local tokens = { { type = "context", name = "diff", suboption = nil, raw = "#diff" } }
        local result = terminal_adapter.send("#diff", tokens, nil)

        vim.fn.chansend = orig_chansend
        vim.notify = orig_notify
        vim.env.TMUX = saved_tmux
        delete_buf(bufnr)

        eq(result, false, "terminal adapter sends nothing for an empty resolved prompt")
        eq(sent, false, "terminal adapter sends nothing for an empty resolved prompt")
        eq(notified_level, vim.log.levels.WARN, "terminal adapter sends nothing for an empty resolved prompt")
        reset()
      end
      test_case()
    end

    -- pastes into the tmux pane running the configured command when no job matches
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = "/tmp/tmux-501/default,1,0"
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })

        ---@type table[]
        local calls = {}
        local orig_system = vim.system
        vim.system = function(args, opts)
          calls[#calls + 1] = { args = args, stdin = opts and opts.stdin or nil }
          local stdout = ""
          if args[2] == "list-panes" then
            stdout = "%3\topencode\topencode\n%4\tnvim\tnvim\n"
          end
          return {
            wait = function()
              return { code = 0, stdout = stdout, stderr = "" }
            end,
          }
        end
        local orig_executable = vim.fn.executable
        vim.fn.executable = function(prog)
          if prog == "tmux" then
            return 1
          end
          return orig_executable(prog)
        end

        local result = terminal_adapter.send("hello pane", no_tokens, nil)

        vim.system = orig_system
        vim.fn.executable = orig_executable
        vim.env.TMUX = saved_tmux

        local saw_load, saw_paste, saw_enter = false, false, false
        for _, call in ipairs(calls) do
          if call.args[1] == "tmux" and call.args[2] == "load-buffer" then
            saw_load = call.stdin == "hello pane"
          end
          if call.args[1] == "tmux" and call.args[2] == "paste-buffer" then
            saw_paste = vim.tbl_contains(call.args, "%3") and vim.tbl_contains(call.args, "-p")
          end
          if call.args[1] == "tmux" and call.args[2] == "send-keys" then
            saw_enter = vim.tbl_contains(call.args, "Enter")
          end
        end

        eq(result, true, "terminal adapter pastes into the tmux pane running the command")
        eq(saw_load, true, "terminal adapter loads the resolved prompt into a tmux buffer")
        eq(saw_paste, true, "terminal adapter paste-buffers with bracketed paste to the pane")
        eq(saw_enter, true, "terminal adapter submits with Enter after pasting to tmux")
        reset()
      end
      test_case()
    end

    -- spawns the configured command in a split when no job or pane is found
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = ""
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = { "cat" } } } })

        ---@type string|nil
        local sent_data = nil
        local orig_chansend = vim.fn.chansend
        vim.fn.chansend = function(_, data)
          sent_data = data
          return #data
        end
        ---@type integer|nil
        local defer_ms = nil
        local orig_defer = vim.defer_fn
        vim.defer_fn = function(fn, ms)
          defer_ms = ms
          fn()
        end

        local result = terminal_adapter.send("spawn me", no_tokens, nil)

        local term_winid = vim.api.nvim_get_current_win()
        local term_bufnr = vim.api.nvim_win_get_buf(term_winid)
        pcall(vim.cmd, "stopinsert")
        pcall(vim.api.nvim_win_close, term_winid, true)
        delete_buf(term_bufnr)

        vim.fn.chansend = orig_chansend
        vim.defer_fn = orig_defer
        vim.env.TMUX = saved_tmux

        eq(result, false, "terminal adapter defers the close when spawning an agent terminal")
        eq(defer_ms, 1000, "terminal adapter waits spawn_delay before pasting into the spawned TUI")
        eq(sent_data, "\027[200~spawn me\027[201~\r", "terminal adapter pastes into the spawned terminal")
        reset()
      end
      test_case()
    end

    -- matches the job by command segment only, not by a path containing the name
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = ""
        terminal_adapter = require("briefing.adapter.terminal")
        local buf_decoy = make_terminal_buf("term:///tmp/opencode-workspace//111:bash", 111)
        local buf_real = make_terminal_buf("term://tmp//222:opencode", 222)
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })

        ---@type integer|nil
        local sent_job = nil
        local orig_chansend = vim.fn.chansend
        vim.fn.chansend = function(job, data)
          sent_job = job
          return #data
        end

        local result = terminal_adapter.send("hello", no_tokens, nil)

        vim.fn.chansend = orig_chansend
        vim.env.TMUX = saved_tmux
        delete_buf(buf_decoy)
        delete_buf(buf_real)

        eq(result, true, "terminal adapter matches jobs by command segment, not path substring")
        eq(sent_job, 222, "terminal adapter matches jobs by command segment, not path substring")
        reset()
      end
      test_case()
    end

    -- strips paste-end sequences from resolved content before bracketed-pasting
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = ""
        terminal_adapter = require("briefing.adapter.terminal")
        package.loaded["briefing.context"] = {
          resolve = function()
            return "a\027[201~b"
          end,
        }
        local bufnr = make_terminal_buf("term://tmp//888:opencode", 888)
        config.setup({ adapter = { name = "terminal" } })

        ---@type string|nil
        local sent_data = nil
        local orig_chansend = vim.fn.chansend
        vim.fn.chansend = function(_, data)
          sent_data = data
          return #data
        end

        local tokens = { { type = "context", name = "buffer", suboption = nil, raw = "#buffer" } }
        local result = terminal_adapter.send("#buffer", tokens, nil)

        vim.fn.chansend = orig_chansend
        vim.env.TMUX = saved_tmux
        delete_buf(bufnr)

        eq(result, true, "terminal adapter strips embedded paste-end sequences")
        eq(sent_data, "\027[200~ab\027[201~\r", "terminal adapter strips embedded paste-end sequences")
        reset()
      end
      test_case()
    end

    -- an explicit tmux pane takes precedence over a matching terminal job
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = "/tmp/tmux-501/default,1,0"
        terminal_adapter = require("briefing.adapter.terminal")
        local bufnr = make_terminal_buf("term://tmp//999:opencode", 999)
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode", pane = "%9" } } })

        local chansend_called = false
        local orig_chansend = vim.fn.chansend
        vim.fn.chansend = function(_, data)
          chansend_called = true
          return #data
        end
        ---@type table[]
        local calls = {}
        local orig_system = vim.system
        vim.system = function(args, opts)
          calls[#calls + 1] = { args = args, stdin = opts and opts.stdin or nil }
          return {
            wait = function()
              return { code = 0, stdout = "", stderr = "" }
            end,
          }
        end
        local orig_executable = vim.fn.executable
        vim.fn.executable = function(prog)
          if prog == "tmux" then
            return 1
          end
          return orig_executable(prog)
        end

        local result = terminal_adapter.send("hello pane", no_tokens, nil)

        vim.fn.chansend = orig_chansend
        vim.system = orig_system
        vim.fn.executable = orig_executable
        vim.env.TMUX = saved_tmux
        delete_buf(bufnr)

        local saw_paste_to_pane = false
        for _, call in ipairs(calls) do
          if call.args[2] == "paste-buffer" then
            saw_paste_to_pane = vim.tbl_contains(call.args, "%9")
          end
        end

        eq(result, true, "terminal adapter explicit pane beats job discovery")
        eq(chansend_called, false, "terminal adapter explicit pane beats job discovery")
        eq(saw_paste_to_pane, true, "terminal adapter explicit pane beats job discovery")
        reset()
      end
      test_case()
    end

    -- matches a tmux pane by title when its current command is a runtime (node)
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = "/tmp/tmux-501/default,1,0"
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })

        ---@type table[]
        local calls = {}
        local orig_system = vim.system
        vim.system = function(args, opts)
          calls[#calls + 1] = { args = args, stdin = opts and opts.stdin or nil }
          local stdout = ""
          if args[2] == "list-panes" then
            stdout = "%3\tnode\topencode\n%4\tzsh\tzsh\n"
          end
          return {
            wait = function()
              return { code = 0, stdout = stdout, stderr = "" }
            end,
          }
        end
        local orig_executable = vim.fn.executable
        vim.fn.executable = function(prog)
          if prog == "tmux" then
            return 1
          end
          return orig_executable(prog)
        end

        local result = terminal_adapter.send("hello pane", no_tokens, nil)

        vim.system = orig_system
        vim.fn.executable = orig_executable
        vim.env.TMUX = saved_tmux

        local saw_paste = false
        for _, call in ipairs(calls) do
          if call.args[2] == "paste-buffer" then
            saw_paste = vim.tbl_contains(call.args, "%3")
          end
        end

        eq(result, true, "terminal adapter matches tmux panes by title when command is a runtime")
        eq(saw_paste, true, "terminal adapter matches tmux panes by title when command is a runtime")
        reset()
      end
      test_case()
    end

    -- matches a tmux pane by its process tree when the pane command is a
    -- runtime (node) and the pane title does not contain the agent name
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })
        local calls, restore_tmux = stub_tmux({
          panes = "%5\t500\tnode\tmyproject\n%4\t400\tnvim\tnvim\n",
          ps = "400 1 /opt/homebrew/bin/nvim nvim\n500 1 /bin/zsh -zsh\n"
            .. "501 500 /opt/homebrew/bin/node node /opt/homebrew/lib/node_modules/opencode/cli.js\n",
        })

        local result = terminal_adapter.send("hello pane", no_tokens, nil)
        restore_tmux()

        eq(result, true, "terminal adapter matches tmux panes by process tree")
        eq(saw_paste_to(calls, "%5"), true, "terminal adapter matches tmux panes by process tree")
        reset()
      end
      test_case()
    end

    -- discovers the pane running a known agent when no command is configured
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal" } })
        local calls, restore_tmux = stub_tmux({
          panes = "%7\t700\topencode\tOpenCode\n%4\t400\tnvim\tnvim\n",
          ps = "400 1 /opt/homebrew/bin/nvim nvim\n700 1 /opt/homebrew/bin/opencode opencode\n",
        })

        local result = terminal_adapter.send("hello pane", no_tokens, nil)
        restore_tmux()

        eq(result, true, "terminal adapter discovers a known-agent tmux pane without a configured command")
        eq(
          saw_paste_to(calls, "%7"),
          true,
          "terminal adapter discovers a known-agent tmux pane without a configured command"
        )
        reset()
      end
      test_case()
    end

    -- discovers a tmux pane when Neovim itself runs outside tmux
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })
        local calls, restore_tmux = stub_tmux({ panes = "%7\topencode\topencode\n" })

        local result = terminal_adapter.send("hello pane", no_tokens, nil)
        restore_tmux()

        eq(result, true, "terminal adapter discovers tmux panes when Neovim runs outside tmux")
        eq(saw_paste_to(calls, "%7"), true, "terminal adapter discovers tmux panes when Neovim runs outside tmux")
        reset()
      end
      test_case()
    end

    -- with several agent panes, the one in the current directory wins outright
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })
        local cwd = vim.fn.getcwd()
        local select_called = false
        local calls, restore_tmux = stub_tmux({
          panes = "%7\t700\tmain:5.agent\t"
            .. cwd
            .. "\topencode\tOpenCode\n%8\t800\tmain:6.other\t/tmp/other-project\topencode\tOpenCode\n",
          ps = "400 1 /opt/homebrew/bin/nvim nvim\n700 1 /opt/homebrew/bin/opencode opencode\n800 1 /opt/homebrew/bin/opencode opencode\n",
          select = function(_, _, on_choice)
            select_called = true
            on_choice(nil)
          end,
        })

        local result = terminal_adapter.send("hello pane", no_tokens, nil)
        restore_tmux()

        eq(result, true, "terminal adapter prefers the tmux pane in the current directory")
        eq(saw_paste_to(calls, "%7"), true, "terminal adapter prefers the tmux pane in the current directory")
        eq(select_called, false, "terminal adapter prefers the tmux pane in the current directory")
        reset()
      end
      test_case()
    end

    -- with several agent panes and no directory match, asks which pane to use
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })
        ---@type string|nil
        local picker_label = nil
        local calls, restore_tmux = stub_tmux({
          panes = "%7\t700\tmain:5.agent\t/tmp/project-a\topencode\tOpenCode\n%8\t800\tmain:6.other\t/tmp/project-b\topencode\tOpenCode\n",
          ps = "700 1 /opt/homebrew/bin/opencode opencode\n800 1 /opt/homebrew/bin/opencode opencode\n",
          select = function(items, opts, on_choice)
            picker_label = opts.format_item(items[2])
            on_choice(items[2])
          end,
        })

        local result = terminal_adapter.send("hello pane", no_tokens, nil)
        restore_tmux()

        eq(result, false, "terminal adapter defers to the pane picker for ambiguous tmux panes")
        eq(saw_paste_to(calls, "%8"), true, "terminal adapter defers to the pane picker for ambiguous tmux panes")
        check(
          picker_label ~= nil and picker_label:find("/tmp/project-b", 1, true) ~= nil,
          "terminal adapter pane picker labels panes with their directory"
        )
        reset()
      end
      test_case()
    end

    -- cancelling the pane picker sends nothing and leaves the draft open
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })
        local calls, restore_tmux = stub_tmux({
          panes = "%7\topencode\tOpenCode\n%8\topencode\tOpenCode\n",
          select = function(_, _, on_choice)
            on_choice(nil)
          end,
        })

        local result = terminal_adapter.send("hello pane", no_tokens, nil)
        restore_tmux()

        eq(result, false, "terminal adapter sends nothing when the pane picker is cancelled")
        eq(saw_paste_to(calls, "%7"), false, "terminal adapter sends nothing when the pane picker is cancelled")
        eq(saw_paste_to(calls, "%8"), false, "terminal adapter sends nothing when the pane picker is cancelled")
        reset()
      end
      test_case()
    end

    -- falls through to spawn when no tmux server is running
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = { "cat" } } } })
        local _, restore_tmux = stub_tmux({
          panes_code = 1,
          panes_stderr = "no server running on /tmp/tmux-501/default\n",
        })
        ---@type string|nil
        local sent_data = nil
        local orig_chansend = vim.fn.chansend
        vim.fn.chansend = function(_, data)
          sent_data = data
          return #data
        end
        local orig_defer = vim.defer_fn
        vim.defer_fn = function(fn, _)
          fn()
        end

        local result = terminal_adapter.send("spawn me", no_tokens, nil)

        local term_winid = vim.api.nvim_get_current_win()
        local term_bufnr = vim.api.nvim_win_get_buf(term_winid)
        pcall(vim.cmd, "stopinsert")
        pcall(vim.api.nvim_win_close, term_winid, true)
        delete_buf(term_bufnr)

        restore_tmux()
        vim.fn.chansend = orig_chansend
        vim.defer_fn = orig_defer

        eq(result, false, "terminal adapter spawns when no tmux server is running")
        eq(sent_data, "\027[200~spawn me\027[201~\r", "terminal adapter spawns when no tmux server is running")
        reset()
      end
      test_case()
    end

    -- with no command configured and several known-agent panes, asks which pane to use
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal" } })
        local calls, restore_tmux = stub_tmux({
          panes = "%7\t700\tmain:5.agent\t/tmp/project-a\topencode\tOpenCode\n%8\t800\tmain:6.other\t/tmp/project-b\topencode\tOpenCode\n",
          ps = "700 1 /opt/homebrew/bin/opencode opencode\n800 1 /opt/homebrew/bin/opencode opencode\n",
          select = function(items, _, on_choice)
            on_choice(items[1])
          end,
        })

        local result = terminal_adapter.send("hello pane", no_tokens, nil)
        restore_tmux()

        eq(result, false, "terminal adapter asks which pane to use for known agents")
        eq(saw_paste_to(calls, "%7"), true, "terminal adapter asks which pane to use for known agents")
        reset()
      end
      test_case()
    end

    -- with several agent panes in the same directory, asks which pane to use
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })
        local cwd = vim.fn.getcwd()
        local select_called = false
        local calls, restore_tmux = stub_tmux({
          panes = "%7\t700\tmain:5.agent\t"
            .. cwd
            .. "\topencode\tOpenCode\n%8\t800\tmain:6.other\t"
            .. cwd
            .. "\topencode\tOpenCode\n",
          ps = "700 1 /opt/homebrew/bin/opencode opencode\n800 1 /opt/homebrew/bin/opencode opencode\n",
          select = function(items, _, on_choice)
            select_called = true
            on_choice(items[2])
          end,
        })

        local result = terminal_adapter.send("hello pane", no_tokens, nil)
        restore_tmux()

        eq(result, false, "terminal adapter asks which pane to use on a directory tie")
        eq(select_called, true, "terminal adapter asks which pane to use on a directory tie")
        eq(saw_paste_to(calls, "%8"), true, "terminal adapter asks which pane to use on a directory tie")
        reset()
      end
      test_case()
    end

    -- a failed send to the picked pane notifies and keeps the draft open
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })
        local dummy_bufnr = vim.api.nvim_create_buf(true, false)
        local dummy_winid =
          vim.api.nvim_open_win(dummy_bufnr, false, { relative = "editor", width = 20, height = 3, row = 0, col = 0 })
        vim.t.briefing_winid = dummy_winid
        ---@type string|nil
        local notified = nil
        local orig_notify = vim.notify
        vim.notify = function(msg, _)
          notified = msg
        end
        local calls, restore_tmux = stub_tmux({
          panes = "%7\t700\topencode\tOpenCode\n%8\t800\topencode\tOpenCode\n",
          load_code = 1,
          load_stderr = "boom\n",
          select = function(items, _, on_choice)
            on_choice(items[1])
          end,
        })

        local result = terminal_adapter.send("hello pane", no_tokens, nil)
        restore_tmux()
        vim.notify = orig_notify

        check(
          (notified or ""):find("load-buffer", 1, true) ~= nil,
          "terminal adapter keeps the draft open when the picked pane send fails"
        )
        eq(result, false, "terminal adapter keeps the draft open when the picked pane send fails")
        eq(vim.t.briefing_winid, dummy_winid, "terminal adapter keeps the draft open when the picked pane send fails")
        eq(saw_paste_to(calls, "%7"), false, "terminal adapter keeps the draft open when the picked pane send fails")

        vim.t.briefing_winid = nil
        pcall(vim.api.nvim_win_close, dummy_winid, true)
        delete_buf(dummy_bufnr)
        reset()
      end
      test_case()
    end

    -- a successful send to the picked pane closes the briefing window
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })
        local dummy_bufnr = vim.api.nvim_create_buf(true, false)
        local dummy_winid =
          vim.api.nvim_open_win(dummy_bufnr, false, { relative = "editor", width = 20, height = 3, row = 0, col = 0 })
        vim.t.briefing_winid = dummy_winid
        local calls, restore_tmux = stub_tmux({
          panes = "%7\t700\topencode\tOpenCode\n%8\t800\topencode\tOpenCode\n",
          select = function(items, _, on_choice)
            on_choice(items[1])
          end,
        })

        local result = terminal_adapter.send("hello pane", no_tokens, nil)
        restore_tmux()

        eq(result, false, "terminal adapter defers the close until the picked pane send")
        eq(saw_paste_to(calls, "%7"), true, "terminal adapter closes the briefing window after a picked-pane send")
        eq(vim.t.briefing_winid, nil, "terminal adapter closes the briefing window after a picked-pane send")

        if vim.api.nvim_win_is_valid(dummy_winid) then
          vim.t.briefing_winid = nil
          pcall(vim.api.nvim_win_close, dummy_winid, true)
        end
        delete_buf(dummy_bufnr)
        reset()
      end
      test_case()
    end

    -- discovers a known agent launched through npx when no command is configured
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal" } })
        local calls, restore_tmux = stub_tmux({
          panes = "%7\t700\tnode\tmyproject\n%4\t400\tnvim\tnvim\n",
          ps = "400 1 /opt/homebrew/bin/nvim nvim\n700 1 /bin/zsh -zsh\n701 700 /opt/homebrew/bin/npx npx opencode\n",
        })

        local result = terminal_adapter.send("hello pane", no_tokens, nil)
        restore_tmux()

        eq(result, true, "terminal adapter discovers known agents launched through npx")
        eq(saw_paste_to(calls, "%7"), true, "terminal adapter discovers known agents launched through npx")
        reset()
      end
      test_case()
    end

    -- the directory shortcut compares real paths, so a symlinked pane path still wins
    do
      local test_case = function()
        reset()
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = "opencode" } } })
        local real_dir = vim.fn.tempname()
        vim.fn.mkdir(real_dir, "p")
        local link_dir = real_dir .. "-link"
        local linked = pcall(vim.uv.fs_symlink, real_dir, link_dir)
        if linked then
          local bufnr = vim.api.nvim_create_buf(true, false)
          vim.api.nvim_buf_set_name(bufnr, real_dir .. "/file.lua")
          local winid =
            vim.api.nvim_open_win(bufnr, false, { relative = "editor", width = 20, height = 3, row = 0, col = 0 })
          local calls, restore_tmux = stub_tmux({
            panes = "%7\t700\tmain:5.agent\t"
              .. link_dir
              .. "\topencode\tOpenCode\n%8\t800\tmain:6.other\t/tmp/briefing-other-project\topencode\tOpenCode\n",
            ps = "700 1 /opt/homebrew/bin/opencode opencode\n800 1 /opt/homebrew/bin/opencode opencode\n",
          })

          local result = terminal_adapter.send("hello pane", no_tokens, winid)
          restore_tmux()

          eq(result, true, "terminal adapter matches pane directories through symlinks")
          eq(saw_paste_to(calls, "%7"), true, "terminal adapter matches pane directories through symlinks")

          pcall(vim.api.nvim_win_close, winid, true)
          delete_buf(bufnr)
          vim.fn.delete(link_dir, "rf")
          vim.fn.delete(real_dir, "rf")
        else
          eq(1, 1, "terminal adapter matches pane directories through symlinks (skipped: no symlink support)")
        end
        reset()
      end
      test_case()
    end

    -- falls through to spawn when the matched terminal job no longer accepts input
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = ""
        terminal_adapter = require("briefing.adapter.terminal")
        local stale_bufnr = make_terminal_buf("term://tmp//777:cat", 999)
        config.setup({ adapter = { name = "terminal", terminal = { command = { "cat" } } } })

        ---@type string|nil
        local sent_data = nil
        local orig_chansend = vim.fn.chansend
        vim.fn.chansend = function(job, data)
          if job == 999 then
            return 0
          end
          sent_data = data
          return #data
        end
        local defer_ms = nil
        local orig_defer = vim.defer_fn
        vim.defer_fn = function(fn, ms)
          defer_ms = ms
          fn()
        end

        local result = terminal_adapter.send("stale probe", no_tokens, nil)

        local term_winid = vim.api.nvim_get_current_win()
        local term_bufnr = vim.api.nvim_win_get_buf(term_winid)
        pcall(vim.cmd, "stopinsert")
        pcall(vim.api.nvim_win_close, term_winid, true)
        delete_buf(term_bufnr)
        delete_buf(stale_bufnr)

        vim.fn.chansend = orig_chansend
        vim.defer_fn = orig_defer
        vim.env.TMUX = saved_tmux

        eq(result, false, "terminal adapter falls through to spawn when the job is stale")
        eq(defer_ms, 1000, "terminal adapter falls through to spawn when the job is stale")
        eq(
          sent_data,
          "\027[200~stale probe\027[201~\r",
          "terminal adapter falls through to spawn when the job is stale"
        )
        reset()
      end
      test_case()
    end

    -- spawning through an open briefing float leaves the underlying buffer untouched
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = ""
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = { "cat" } } } })

        local file_bufnr = vim.api.nvim_create_buf(true, false)
        vim.api.nvim_buf_set_name(file_bufnr, "/tmp/briefing_spawn_integration.lua")
        vim.api.nvim_buf_set_lines(file_bufnr, 0, -1, false, { "local x = 1" })
        local file_winid =
          vim.api.nvim_open_win(file_bufnr, false, { relative = "editor", width = 20, height = 3, row = 0, col = 0 })
        vim.api.nvim_set_current_win(file_winid)

        ---@type string|nil
        local sent_data = nil
        local orig_chansend = vim.fn.chansend
        vim.fn.chansend = function(_, data)
          sent_data = data
          return #data
        end
        local defer_ms = nil
        local orig_defer = vim.defer_fn
        vim.defer_fn = function(fn, ms)
          defer_ms = ms
          fn()
        end

        require("briefing").open()
        vim.api.nvim_buf_set_lines(vim.t.briefing_bufnr, 0, -1, false, { "spawn integration" })
        require("briefing").send()

        vim.wait(100, function()
          return vim.api.nvim_get_mode().mode == "t"
        end, 10)
        local mode_after = vim.api.nvim_get_mode().mode
        local current_bufnr = vim.api.nvim_get_current_buf()
        local file_buftype = vim.bo[file_bufnr].buftype
        local file_lines = vim.api.nvim_buf_get_lines(file_bufnr, 0, -1, false)
        ---@type integer|nil
        local term_bufnr = nil
        for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
          if vim.bo[bufnr].buftype == "terminal" then
            term_bufnr = bufnr
          end
        end
        local briefing_bufnr = vim.t.briefing_bufnr

        pcall(vim.cmd, "stopinsert")
        if term_bufnr then
          delete_buf(term_bufnr)
        end
        pcall(vim.api.nvim_win_close, file_winid, true)
        delete_buf(file_bufnr)
        if briefing_bufnr and vim.api.nvim_buf_is_valid(briefing_bufnr) then
          pcall(vim.api.nvim_buf_delete, briefing_bufnr, { force = true })
        end
        vim.t.briefing_bufnr = nil
        vim.t.briefing_winid = nil
        vim.t.briefing_prev_winid = nil

        vim.fn.chansend = orig_chansend
        vim.defer_fn = orig_defer
        vim.env.TMUX = saved_tmux

        eq(file_buftype, "", "spawn through briefing float leaves the underlying buffer untouched")
        check(
          #file_lines == 1 and file_lines[1] == "local x = 1",
          "spawn through briefing float leaves the underlying buffer untouched"
        )
        check(
          term_bufnr ~= nil and term_bufnr ~= file_bufnr,
          "spawn through briefing float leaves the underlying buffer untouched"
        )
        eq(current_bufnr, term_bufnr, "spawn focuses the new terminal")
        check(
          mode_after == "t" or mode_after == "nt",
          "spawn enters terminal mode in the new terminal (got " .. mode_after .. ")"
        )
        eq(defer_ms, 1000, "spawn through briefing float waits spawn_delay before pasting")
        eq(sent_data, "\027[200~spawn integration\027[201~\r", "spawn through briefing float pastes the prompt")
        reset()
      end
      test_case()
    end

    -- errors without spawning when the configured command is not on PATH
    do
      local test_case = function()
        reset()
        local saved_tmux = vim.env.TMUX
        vim.env.TMUX = ""
        terminal_adapter = require("briefing.adapter.terminal")
        config.setup({ adapter = { name = "terminal", terminal = { command = "briefing-no-such-cmd-xyz" } } })

        local windows_before = #vim.api.nvim_list_wins()
        ---@type string|nil
        local notified_message = nil
        local notified_level = nil
        local orig_notify = vim.notify
        vim.notify = function(msg, level)
          notified_message = msg
          notified_level = level
        end

        local result = terminal_adapter.send("hello", no_tokens, nil)

        vim.notify = orig_notify
        vim.env.TMUX = saved_tmux

        eq(result, false, "terminal adapter refuses a command that is not on PATH")
        eq(#vim.api.nvim_list_wins(), windows_before, "terminal adapter spawns nothing for a missing command")
        eq(notified_level, vim.log.levels.ERROR, "terminal adapter refuses a command that is not on PATH")
        check(
          (notified_message or ""):find("briefing-no-such-cmd-xyz", 1, true) ~= nil,
          "terminal adapter names the missing command"
        )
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

  vim.fn.executable = real_executable
end
