-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq
  local check = h.check

  -- ===== plugin.lua =====
  -- Tests for plugin/briefing.lua
  -- We source the file directly rather than relying on Neovim's plugin loader so
  -- that the double-load guard can be exercised in isolation.

  local plugin_path = vim.fn.fnamemodify(
    assert(debug.getinfo(1, "S")).source:sub(2),
    ":h:h" -- tests/ → repo root
  ) .. "/plugin/briefing.lua"

  -- plugin/briefing.lua
  do
    -- registers the :Briefing user command
    do
      local test_case = function()
        -- Start each test with a clean slate: remove the load guard and the
        -- command so that sourcing the file is always a fresh attempt.
        vim.g.loaded_briefing = nil
        pcall(vim.api.nvim_del_user_command, "Briefing")
        vim.cmd("source " .. plugin_path)
        local cmds = vim.api.nvim_get_commands({})
        check(cmds["Briefing"] ~= nil, "registers the :Briefing user command")
        assert(cmds["Briefing"])
        vim.g.loaded_briefing = nil
        pcall(vim.api.nvim_del_user_command, "Briefing")
      end
      test_case()
    end

    -- :Briefing command has the expected description
    do
      local test_case = function()
        -- Start each test with a clean slate: remove the load guard and the
        -- command so that sourcing the file is always a fresh attempt.
        vim.g.loaded_briefing = nil
        pcall(vim.api.nvim_del_user_command, "Briefing")
        vim.cmd("source " .. plugin_path)
        local cmd = assert(vim.api.nvim_get_commands({})["Briefing"])
        -- Older Neovim reports the description as `definition`, newer as `desc`.
        eq(
          cmd.desc or cmd.definition,
          "Open the Briefing prompt window",
          ":Briefing command has the expected description"
        )
        vim.g.loaded_briefing = nil
        pcall(vim.api.nvim_del_user_command, "Briefing")
      end
      test_case()
    end

    -- sets vim.g.loaded_briefing after sourcing
    do
      local test_case = function()
        -- Start each test with a clean slate: remove the load guard and the
        -- command so that sourcing the file is always a fresh attempt.
        vim.g.loaded_briefing = nil
        pcall(vim.api.nvim_del_user_command, "Briefing")
        vim.cmd("source " .. plugin_path)
        check(vim.g.loaded_briefing, "sets vim.g.loaded_briefing after sourcing")
        vim.g.loaded_briefing = nil
        pcall(vim.api.nvim_del_user_command, "Briefing")
      end
      test_case()
    end

    -- double-load guard prevents re-registering the command
    do
      local test_case = function()
        -- Start each test with a clean slate: remove the load guard and the
        -- command so that sourcing the file is always a fresh attempt.
        vim.g.loaded_briefing = nil
        pcall(vim.api.nvim_del_user_command, "Briefing")
        vim.cmd("source " .. plugin_path)
        -- Remove the command manually to simulate a fresh state while keeping
        -- the guard flag, then re-source to verify the guard fires early.
        pcall(vim.api.nvim_del_user_command, "Briefing")
        vim.cmd("source " .. plugin_path)
        -- The command should NOT have been re-created because the guard returned early.
        local cmds = vim.api.nvim_get_commands({})
        eq(cmds["Briefing"], nil, "double-load guard prevents re-registering the command")
        vim.g.loaded_briefing = nil
        pcall(vim.api.nvim_del_user_command, "Briefing")
      end
      test_case()
    end
  end
end
