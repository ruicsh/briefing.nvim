-- Regression tests for the review fixes: substitution safety, parse
-- boundaries, hunk extraction/routing, selection state, draft preservation,
-- templates/commands, and picker/config edges.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq
  local check = h.check
  local contains = h.contains

  local orig_notify = vim.notify
  vim.notify = function() end

  local function fresh(module)
    package.loaded[module] = nil
    return require(module)
  end

  -- parse: punctuation boundaries, trailing-dot trim, revspec tails
  do
    local context = fresh("briefing.context")
    local tokens = context.parse("see #buffer.")
    eq(#tokens, 1, "parses #buffer before sentence period")
    eq(tokens[1].raw, "#buffer", "parses #buffer before sentence period")

    tokens = context.parse("see #file:foo.lua.")
    eq(tokens[1].suboption, "foo.lua", "trims trailing sentence period from suboption")

    tokens = context.parse("chart #diff:HEAD~1 here")
    eq(#tokens, 1, "parses #diff:HEAD~1")
    eq(tokens[1].suboption, "HEAD~1", "parses #diff:HEAD~1")

    eq(#context.parse("foo#buffer"), 0, "still rejects token glued to a word")

    eq(context.preprocess_at_refs("see @a.lua, ok"), "see #file:a.lua, ok", "converts @ref before punctuation")
    eq(
      context.preprocess_at_refs("see (@src/b.lua) ok"),
      "see (#file:src/b.lua) ok",
      "converts @ref after opening punctuation"
    )

    -- URLs: #/@ inside a URL span are not tokens or refs
    eq(#context.parse("see https://x.com/#buffer ok"), 0, "does not parse #fragment inside a URL")
    eq(
      context.preprocess_at_refs("see https://x.com/@foo.lua ok"),
      "see https://x.com/@foo.lua ok",
      "does not rewrite @path inside a URL"
    )
    tokens = context.parse("#buffer after https://x.com/#frag link")
    eq(#tokens, 1, "parses token before a URL but not the URL fragment")

    -- ellipsis trims fully; parent segment preserved
    tokens = context.parse("see #file:foo.lua...")
    eq(tokens[1].suboption, "foo.lua", "trims ellipsis after suboption")
    tokens = context.parse("see #diff:a/.. ok")
    eq(tokens[1].suboption, "a/..", "keeps trailing parent segment")

    -- Windows paths: drive-letter colon and backslash separators stay in the tail
    tokens = context.parse("see #file:C:/Users/me/file.lua.")
    eq(tokens[1].suboption, "C:/Users/me/file.lua", "parses Windows drive-letter path token")
    tokens = context.parse("see #file:C:\\Users\\me\\file.lua ok")
    eq(tokens[1].suboption, "C:\\Users\\me\\file.lua", "parses Windows backslash path token")
    tokens = context.parse("see #file:\\\\server\\share\\file.lua ok")
    eq(tokens[1].suboption, "\\\\server\\share\\file.lua", "parses UNC path token")
    eq(
      context.preprocess_at_refs("see @C:\\Users\\me\\file.lua ok"),
      "see #file:C:\\Users\\me\\file.lua ok",
      "converts @Windows backslash path"
    )
    eq(
      context.preprocess_at_refs("see @C:/Users/me/file.lua ok"),
      "see #file:C:/Users/me/file.lua ok",
      "converts @Windows drive-letter path"
    )
    tokens = context.parse(context.preprocess_at_refs("see @C:\\dir\\file ok"))
    eq(tokens[1].suboption, "C:\\dir\\file", "parses @Windows path without extension after conversion")
  end

  -- substitute: % safety and no rescanning of resolved content
  do
    local context = fresh("briefing.context")
    local tokens = context.parse("#buffer then #diagnostics")
    local result = context.substitute("#buffer then #diagnostics", tokens, function(token)
      if token.name == "buffer" then
        return "100% %s %1 mention #diagnostics literal"
      end
      return "REALDIAG"
    end)
    contains(result, "100% %s %1 mention #diagnostics literal", "replacement % sequences stay literal")
    check(result:sub(-8) == "REALDIAG", "later real token replaced, not the copy inside content")

    -- span-based: a skipped earlier lookalike is not substituted
    local span_text = "foo#buffer and #buffer"
    local span_result = context.substitute(span_text, context.parse(span_text), function()
      return "RESOLVED"
    end)
    eq(span_result, "foo#buffer and RESOLVED", "substitute replaces the parsed occurrence, not a lookalike")

    -- through the callback adapter with a stubbed resolver
    local callback_adapter = fresh("briefing.adapter.callback")
    package.loaded["briefing.context"] = {
      resolve = function(token)
        if token.name == "buffer" then
          return "100% %s %1 #diagnostics"
        end
        return "REAL"
      end,
      parse = context.parse,
      preprocess_at_refs = context.preprocess_at_refs,
    }
    local config = fresh("briefing.config")
    local received = nil
    config.setup({
      adapter = {
        name = "callback",
        callback = function(text)
          received = text
        end,
      },
    })
    callback_adapter.send("#buffer #diagnostics", context.parse("#buffer #diagnostics"), nil)
    eq(received, "100% %s %1 #diagnostics REAL", "callback adapter substitution is % safe")
    package.loaded["briefing.context"] = nil
  end

  -- selection: stale register z is ignored
  do
    local selection = fresh("briefing.context.selection")
    vim.fn.setreg("z", "STALE_SECRET")
    vim.t.briefing_selection = nil
    vim.t.briefing_selection_lang = nil
    eq(selection.resolve(), "", "stale register z does not leak into #selection")
  end

  -- util: size cap applies to a single oversized line
  do
    local util = fresh("briefing.context.util")
    local kept, truncated = util.truncate_lines({ string.rep("x", 100) }, 10)
    eq(truncated, true, "single oversized line is truncated")
    eq(#kept[1], 10, "single oversized line is cut to the budget")
    contains(kept[2], "truncated", "single oversized line gets a truncation marker")
  end

  -- adapter: unknown name warns and falls back to callback
  do
    local config = fresh("briefing.config")
    local notifications = {}
    vim.notify = function(msg)
      notifications[#notifications + 1] = msg
    end
    config.setup({ adapter = { name = "sidekik" } })
    local adapter_mod = fresh("briefing.adapter")
    local resolved = adapter_mod.get()
    vim.notify = function() end
    eq(resolved, require("briefing.adapter.callback"), "unknown adapter falls back to callback")
    check(notifications[1] ~= nil and notifications[1]:find("unknown adapter", 1, true) ~= nil, "unknown adapter warns")
    config.setup({})
  end

  -- #file: escaped-space paths and directory listing
  do
    local file_resolver = fresh("briefing.context.file")
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir, "p")
    vim.fn.writefile({ "space content" }, dir .. "/my file.lua")
    vim.fn.mkdir(dir .. "/sub", "p")
    vim.fn.writefile({ "nested content" }, dir .. "/sub/nested.lua")
    vim.fn.writefile({ "SECRET_ENV_CONTENT" }, dir .. "/.env")
    local bin_fh = assert(io.open(dir .. "/bin.dat", "wb"))
    bin_fh:write("a\0b\n")
    bin_fh:close()

    local escaped = dir .. "/my\\ file.lua"
    contains(file_resolver.resolve(escaped), "space content", "reads file via escaped-space path")
    local dir_result = file_resolver.resolve(dir)
    contains(dir_result, "nested content", "directory #file attaches nested files")
    contains(dir_result, "space content", "directory #file attaches spaced files")
    check(dir_result:find("SECRET_ENV_CONTENT", 1, true) == nil, "directory #file skips hidden files outside git")
    check(dir_result:find("bin.dat", 1, true) == nil, "directory #file skips binary files")
  end

  -- #buffers: terminal buffers excluded
  do
    vim.cmd("terminal")
    local buffers = fresh("briefing.context.buffers")
    local out = buffers.resolve()
    check(out:find("term://", 1, true) == nil, "#buffers excludes terminal buffers")
    vim.cmd("bdelete!")
  end

  -- diff: fence lengthens around backticks in diff content
  do
    local diff = fresh("briefing.context.diff")
    local orig_system = vim.system
    vim.system = function(_args, _opts)
      return {
        wait = function()
          return {
            code = 0,
            stdout = "diff --git a/x b/x\n+```lua\n+code\n+```",
            stderr = "",
          }
        end,
      }
    end
    local result = diff.resolve("staged", 0)
    vim.system = orig_system
    eq(result:sub(1, 4), "````", "diff fence is longer than backtick runs in content")
    contains(result, "````diff", "diff fence is longer than backtick runs in content")
  end

  -- diff: staged-only hunk fallback, bare filename routing, untracked exit-1
  do
    local diff = fresh("briefing.context.diff")
    local orig_system = vim.system
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir, "p")
    local filepath = dir .. "/foo.lua"
    vim.fn.writefile({ "l1", "l2", "l3" }, filepath)
    vim.cmd("edit " .. vim.fn.fnameescape(filepath))
    local win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_cursor(win, { 2, 0 })

    local function mock_system(handler)
      vim.system = function(args, _opts)
        return {
          wait = function()
            return handler(args)
          end,
        }
      end
    end

    local staged_diff = table.concat({
      "diff --git a/foo.lua b/foo.lua",
      "index 111..222 100644",
      "--- a/foo.lua",
      "+++ b/foo.lua",
      "@@ -1,3 +1,3 @@",
      " l1",
      "-l2",
      "+l2 STAGEDMARKER",
      " l3",
    }, "\n")

    mock_system(function(args)
      if vim.tbl_contains(args, "--cached") then
        return { code = 0, stdout = staged_diff, stderr = "" }
      end
      return { code = 0, stdout = "", stderr = "" }
    end)
    local hunk_result = diff.resolve("hunk", win)
    contains(hunk_result, "+l2 STAGEDMARKER", "staged-only change resolves #diff:hunk")

    local saw_show = false
    mock_system(function(args)
      if args[2] == "show" then
        saw_show = true
        return { code = 0, stdout = "SHOWOUTPUT", stderr = "" }
      end
      return { code = 0, stdout = staged_diff, stderr = "" }
    end)
    local bare_result = diff.resolve("foo.lua", win)
    contains(bare_result, "STAGEDMARKER", "bare filename routes to file diff")
    eq(saw_show, false, "bare filename does not route to git show")

    local untracked_diff = table.concat({
      "diff --git a/new.lua b/new.lua",
      "new file mode 100644",
      "index 0000000..1111111",
      "--- /dev/null",
      "+++ b/new.lua",
      "@@ -0,0 +1,2 @@",
      "+u1",
      "+u2",
    }, "\n")
    mock_system(function(args)
      if vim.tbl_contains(args, "--no-index") then
        return { code = 1, stdout = untracked_diff, stderr = "" }
      end
      return { code = 0, stdout = "", stderr = "" }
    end)
    local untracked_result = diff.resolve("new.lua", win)
    contains(untracked_result, "diff --git a/new.lua b/new.lua", "untracked file diff resolves")
    contains(untracked_result, "+++ b/new.lua", "untracked file diff has normalized +++ header")
    vim.system = orig_system
  end

  -- diff: git-buffer hunk picks the containing hunk, keeps removed lines
  do
    local diff = fresh("briefing.context.diff")
    local buf = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_set_current_buf(buf)
    vim.bo[buf].filetype = "git"
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
      "diff --git a/foo.lua b/foo.lua",
      "index 111..222 100644",
      "--- a/foo.lua",
      "+++ b/foo.lua",
      "@@ -1,3 +1,3 @@",
      " l1",
      "-l2",
      "+l2 FIRST",
      " l3",
      "@@ -9,3 +9,3 @@",
      " l9",
      "-l10",
      "+l10 SECOND",
    })
    local win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_cursor(win, { 13, 0 })
    local result = diff.resolve("hunk", win)
    contains(result, "+l10 SECOND", "git-buffer cursor in second hunk returns second hunk")
    contains(result, "-l10", "git-buffer hunk keeps removed lines")
    check(result:find("FIRST", 1, true) == nil, "git-buffer hunk excludes earlier hunk")

    vim.api.nvim_win_set_cursor(win, { 8, 0 })
    local first_result = diff.resolve("hunk", win)
    contains(first_result, "+l2 FIRST", "git-buffer cursor in first hunk returns first hunk")
    contains(first_result, "-l2", "git-buffer first hunk keeps removed lines")
  end

  -- diff: fugitive:// buffer hunk via URL filename + cursor line
  do
    local diff = fresh("briefing.context.diff")
    local orig_system = vim.system
    local buf = vim.api.nvim_create_buf(true, false)
    vim.api.nvim_buf_set_name(buf, "fugitive:///repo//HEAD/foo.lua")
    vim.api.nvim_set_current_buf(buf)
    -- A summary-looking status line in file content must not win over the URL.
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "M fake.lua", "l1", "l2", "l3" })
    local win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_cursor(win, { 3, 0 })
    local fugitive = fresh("briefing.context.fugitive")
    local info_name, info_line = fugitive.get_file_info_for_hunk(win)
    eq(info_name, "foo.lua", "fugitive:// filename comes from URL, not content status line")
    eq(info_line, 3, "fugitive:// file line is the cursor line")
    vim.system = function(_args, _opts)
      return {
        wait = function()
          return {
            code = 0,
            stdout = "diff --git a/foo.lua b/foo.lua\n--- a/foo.lua\n+++ b/foo.lua\n@@ -1,3 +1,3 @@\n l1\n-l2\n+l2 FUGMARKER\n l3",
            stderr = "",
          }
        end,
      }
    end
    local result = diff.resolve("hunk", win)
    contains(result, "FUGMARKER", "fugitive:// #diff:hunk resolves via URL filename")
    vim.system = orig_system
  end

  -- diff: builtin diff direction is canonical from either pane
  do
    local diff = fresh("briefing.context.diff")
    local dir = vim.fn.tempname()
    vim.fn.mkdir(dir, "p")
    vim.fn.writefile({ "a1", "a2", "a3" }, dir .. "/orig.txt")
    vim.fn.writefile({ "a1", "a2 CHANGED", "a3" }, dir .. "/mod.txt")
    vim.cmd("only")
    vim.cmd("set splitright")
    vim.cmd("edit " .. dir .. "/orig.txt")
    vim.cmd("diffthis")
    local orig_win = vim.api.nvim_get_current_win()
    vim.cmd("vsplit " .. dir .. "/mod.txt")
    vim.cmd("diffthis")
    local mod_win = vim.api.nvim_get_current_win()
    vim.api.nvim_win_set_cursor(mod_win, { 2, 0 })
    contains(diff.resolve("hunk", mod_win), "+a2 CHANGED", "builtin diff from modified pane is old-to-new")
    vim.api.nvim_win_set_cursor(orig_win, { 2, 0 })
    contains(diff.resolve("hunk", orig_win), "+a2 CHANGED", "builtin diff from original pane is old-to-new")
    vim.cmd("set nosplitright")
  end

  -- #buffer: invalid prev_winid never resolves to the briefing buffer itself
  do
    local buffer_resolver = fresh("briefing.context.buffer")
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].filetype = "briefing"
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, { "draft self reference" })
    vim.api.nvim_set_current_buf(buf)
    local saved_bufnr = vim.t.briefing_bufnr
    local saved_prev_bufnr = vim.t.briefing_prev_bufnr
    vim.t.briefing_bufnr = buf
    vim.t.briefing_prev_bufnr = nil
    eq(buffer_resolver.resolve(99999), "", "#buffer with dead source does not resolve to draft")
    vim.t.briefing_bufnr = saved_bufnr
    vim.t.briefing_prev_bufnr = saved_prev_bufnr
  end

  -- ui: draft preserved and register z restored on visual reopen;
  -- templates, reset, open opts
  do
    local config = fresh("briefing.config")
    config.setup({
      templates = {
        {
          name = "explain error",
          description = "Explain the current error",
          content = "Explain this error:\n\n#diagnostics",
        },
      },
    })
    local ui = fresh("briefing.ui")
    local briefing = fresh("briefing")

    vim.cmd("enew")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "alpha line", "beta line", "gamma line" })
    ui.open()
    local bufnr = vim.t.briefing_bufnr
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "MY PRECIOUS DRAFT" })
    ui.close()

    vim.fn.setreg("z", "USERZ")
    vim.cmd("normal! gg")
    vim.cmd("normal! Vj")
    ui.open()
    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    eq(lines[1], "MY PRECIOUS DRAFT", "visual reopen preserves existing draft")
    check(table.concat(lines, "\n"):find("#selection", 1, true) ~= nil, "visual reopen appends #selection token")
    eq(vim.fn.getreg("z"), "USERZ", "visual capture restores register z")
    ui.close()

    briefing.open({ template = "explain error" })
    contains(ui.get_text(), "Explain this error:", "open({template}) preloads template")
    eq(briefing.apply_template("no such template"), false, "apply_template rejects unknown name")

    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "seed" })
    eq(briefing.apply_template("explain error"), true, "apply_template succeeds")
    contains(ui.get_text(), "#diagnostics", "apply_template replaces buffer content")

    briefing.reset()
    eq(ui.get_text(), "", "reset() clears the briefing buffer")

    briefing.open({ content = "hello content" })
    contains(ui.get_text(), "hello content", "open({content}) preloads content")
    briefing.close()
    config.setup({})
  end

  -- ui: characterwise visual selection captures exactly the selected text
  do
    local ui = fresh("briefing.ui")
    vim.cmd("enew")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "alpha beta gamma" })
    vim.api.nvim_win_set_cursor(0, { 1, 6 })
    vim.fn.setreg("z", "USERZ2")
    vim.cmd("normal! vll")
    ui.open()
    eq(vim.t.briefing_selection, "bet", "characterwise selection captures only the selected chars")
    eq(vim.fn.getreg("z"), "USERZ2", "characterwise capture restores register z")
    ui.close()
  end

  -- ui: width=0 no longer crashes; border_positional applies to positional windows
  do
    local config = fresh("briefing.config")
    local ui = fresh("briefing.ui")
    config.setup({ window = { width = 0, height = 0 } })
    local ok = pcall(ui.open)
    eq(ok, true, "width/height 0 does not crash open")
    ui.close()

    config.setup({
      window = { position = "cursor", border = "rounded", border_positional = "single" },
    })
    vim.cmd("enew")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "one", "two" })
    vim.cmd("normal! gg")
    vim.cmd("normal! V")
    ui.open()
    local winid = vim.t.briefing_winid
    local win_config = vim.api.nvim_win_get_config(winid)
    check(
      type(win_config.border) == "table" and win_config.border[1] == "┌",
      "positional window uses border_positional"
    )
    ui.close()
    config.setup({})
  end

  -- ui: re-invoking while window already open recaptures selection, keeps draft
  do
    local ui = fresh("briefing.ui")
    vim.cmd("enew")
    vim.api.nvim_buf_set_lines(0, 0, -1, false, { "alpha", "beta", "gamma" })
    local src_win = vim.api.nvim_get_current_win()
    ui.open()
    local bufnr = vim.t.briefing_bufnr
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "DRAFT-KEEP" })

    vim.api.nvim_set_current_win(src_win)
    vim.cmd("normal! gg")
    vim.cmd("normal! Vj")
    ui.open()
    local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    eq(lines[1], "DRAFT-KEEP", "already-open reopen preserves draft")
    contains(table.concat(lines, "\n"), "#selection", "already-open reopen appends #selection")
    eq(vim.t.briefing_selection, "alpha\nbeta\n", "already-open reopen recaptures selection")

    ui.open()
    eq(
      vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)[1],
      "DRAFT-KEEP",
      "re-invoking from briefing window does not duplicate content"
    )
    eq(
      #vim.api.nvim_buf_get_lines(bufnr, 0, -1, false),
      #lines,
      "re-invoking from briefing window does not duplicate content"
    )
    ui.close()
  end

  -- send failure keeps the window open
  do
    local config = fresh("briefing.config")
    local ui = fresh("briefing.ui")
    local briefing = fresh("briefing")
    config.setup({
      adapter = {
        name = "callback",
        callback = function()
          error("boom")
        end,
      },
    })
    vim.cmd("enew")
    ui.open()
    local bufnr = vim.t.briefing_bufnr
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "hello prompt" })
    briefing.send()
    local winid = vim.t.briefing_winid
    check(winid ~= nil and vim.api.nvim_win_is_valid(winid), "failed send keeps briefing window open")
    briefing.close()
    config.setup({})
  end

  -- sidekick/opencode: #file translation decodes escaped spaces
  do
    local config = fresh("briefing.config")
    local context = fresh("briefing.context")
    local sidekick_adapter = fresh("briefing.adapter.sidekick")
    config.setup({
      adapter = { name = "sidekick", sidekick = { tool = "opencode" } },
    })
    local captured_text = nil
    package.preload["sidekick.cli"] = function()
      return {
        send = function(opts)
          captured_text = opts.text
        end,
      }
    end
    package.preload["sidekick.text"] = function()
      return {
        to_text = function(str)
          return { str }
        end,
      }
    end
    package.loaded["sidekick.cli"] = nil
    package.loaded["sidekick.text"] = nil
    local text = "#file:/tmp/my\\ file.lua"
    sidekick_adapter.send(text, context.parse(text), nil)
    package.preload["sidekick.cli"] = nil
    package.preload["sidekick.text"] = nil
    package.loaded["sidekick.cli"] = nil
    package.loaded["sidekick.text"] = nil
    eq(captured_text and captured_text[1], "@/tmp/my file.lua", "opencode #file translation unescapes spaces")
    config.setup({})
  end

  -- picker: @ pattern matching and rejection of email-like text
  do
    local picker = fresh("briefing.picker")
    local pattern, start_col = picker.get_at_pattern("see @src/fo", #"see @src/fo")
    eq(pattern, "@", "matches bare @ref at cursor")
    eq(start_col, 5, "matches bare @ref at cursor")
    local email_pattern = picker.get_at_pattern("user@example.com", #"user@example.com")
    eq(email_pattern, nil, "rejects @ inside a word")
  end

  -- picker: template picker applies the chosen template
  do
    local config = fresh("briefing.config")
    local picker = fresh("briefing.picker")
    local ui = fresh("briefing.ui")
    config.setup({
      templates = {
        { name = "explain error", content = "Explain this error:\n\n#diagnostics" },
      },
    })
    ui.open()
    ui.close()
    local orig_select = vim.ui.select
    vim.ui.select = function(items, _opts, on_choice)
      on_choice(items[1])
    end
    picker.open_templates()
    vim.ui.select = orig_select
    contains(ui.get_text(), "Explain this error:", "template picker applies chosen template")
    config.setup({})
  end

  -- picker: @ trigger inserts @path (not #file:)
  do
    local picker = fresh("briefing.picker")
    local orig_get_buf = vim.api.nvim_get_current_buf
    local orig_get_win = vim.api.nvim_get_current_win
    local orig_get_lines = vim.api.nvim_buf_get_lines
    local orig_set_lines = vim.api.nvim_buf_set_lines
    local orig_win_valid = vim.api.nvim_win_is_valid
    local orig_set_win = vim.api.nvim_set_current_win
    local orig_schedule = vim.schedule
    local orig_cmd = vim.cmd
    local orig_getcwd = vim.fn.getcwd

    ---@type string[]|nil
    local captured_lines = nil
    vim.api.nvim_get_current_buf = function()
      return 1
    end
    vim.api.nvim_get_current_win = function()
      return 1
    end
    vim.api.nvim_buf_get_lines = function()
      return { "see @foo" }
    end
    vim.api.nvim_buf_set_lines = function(_, _, _, _, lines)
      captured_lines = lines
    end
    vim.api.nvim_win_is_valid = function()
      return true
    end
    vim.api.nvim_set_current_win = function() end
    vim.schedule = function(fn)
      fn()
    end
    vim.cmd = function() end
    vim.fn.getcwd = function()
      return "/home/user/project"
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
    picker.open_picker({ type = "file", pattern = "@", start_col = 5, line_nr = 1 })
    local mock_picker = {
      close = function() end,
      selected = function()
        return {}
      end,
    }
    assert(confirm_callback)(mock_picker, { file = "/home/user/project/lua/test.lua" })
    eq(captured_lines and captured_lines[1], "see @lua/test.lua ", "@ picker inserts @path token")

    vim.api.nvim_get_current_buf = orig_get_buf
    vim.api.nvim_get_current_win = orig_get_win
    vim.api.nvim_buf_get_lines = orig_get_lines
    vim.api.nvim_buf_set_lines = orig_set_lines
    vim.api.nvim_win_is_valid = orig_win_valid
    vim.api.nvim_set_current_win = orig_set_win
    vim.schedule = orig_schedule
    vim.cmd = orig_cmd
    vim.fn.getcwd = orig_getcwd
    package.loaded["snacks"] = nil
  end

  -- plugin commands and syntax file
  do
    local plugin_path = vim.fn.fnamemodify(assert(debug.getinfo(1, "S")).source:sub(2), ":h:h")
      .. "/plugin/briefing.lua"
    vim.g.loaded_briefing = nil
    for _, name in ipairs({ "Briefing", "BriefingTemplate", "BriefingSend" }) do
      pcall(vim.api.nvim_del_user_command, name)
    end
    vim.cmd("source " .. plugin_path)
    local cmds = vim.api.nvim_get_commands({})
    check(cmds["Briefing"] ~= nil, "registers :Briefing")
    check(cmds["BriefingTemplate"] ~= nil, "registers :BriefingTemplate")
    check(cmds["BriefingSend"] ~= nil, "registers :BriefingSend")
    eq(cmds["Briefing"].nargs, "*", ":Briefing accepts a template name argument")

    local root = vim.fn.fnamemodify(assert(debug.getinfo(1, "S")).source:sub(2), ":h:h")
    eq(vim.fn.filereadable(root .. "/syntax/briefing.vim"), 1, "ships syntax/briefing.vim")
    local syntax_lines = vim.fn.readfile(root .. "/syntax/briefing.vim")
    local syntax_text = table.concat(syntax_lines, "\n")
    contains(syntax_text, "BriefingContext", "syntax defines BriefingContext")
    contains(syntax_text, "BriefingResource", "syntax defines BriefingResource")
    contains(syntax_text, "BriefingUrl", "syntax defines BriefingUrl")
  end

  vim.notify = orig_notify
  local config = require("briefing.config")
  config.setup({})
end
