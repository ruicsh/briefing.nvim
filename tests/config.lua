-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq
  local check = h.check
  local eq_deep = h.eq_deep

  -- ===== config.lua =====
  local config = require("briefing.config")

  -- briefing.config
  do
    -- Reset to defaults before each test so tests are fully isolated.

    -- -----------------------------------------------------------------------
    -- Default values
    -- -----------------------------------------------------------------------

    -- -----------------------------------------------------------------------
    -- Default keymaps
    -- -----------------------------------------------------------------------

    -- -----------------------------------------------------------------------
    -- setup() merging behaviour
    -- -----------------------------------------------------------------------

    -- defaults
    do
      -- sets debug to false
      do
        local test_case = function()
          config.setup()
          eq(config.options.debug, false, "sets debug to false")
        end
        test_case()
      end

      -- sets window.width to 100
      do
        local test_case = function()
          config.setup()
          eq(config.options.window.width, 100, "sets window.width to 100")
        end
        test_case()
      end

      -- sets window.height to 0.6
      do
        local test_case = function()
          config.setup()
          eq(config.options.window.height, 0.6, "sets window.height to 0.6")
        end
        test_case()
      end

      -- sets window.border to 'rounded'
      do
        local test_case = function()
          config.setup()
          eq(config.options.window.border, "rounded", "sets window.border to 'rounded'")
        end
        test_case()
      end

      -- sets window.title to ' Briefing '
      do
        local test_case = function()
          config.setup()
          eq(config.options.window.title, " Briefing ", "sets window.title to ' Briefing '")
        end
        test_case()
      end

      -- sets window.title_pos to 'center'
      do
        local test_case = function()
          config.setup()
          eq(config.options.window.title_pos, "center", "sets window.title_pos to 'center'")
        end
        test_case()
      end

      -- sets window.config to nil
      do
        local test_case = function()
          config.setup()
          eq(config.options.window.config, nil, "sets window.config to nil")
        end
        test_case()
      end

      -- sets window.wo to an empty table
      do
        local test_case = function()
          config.setup()
          eq_deep(config.options.window.wo, {}, "sets window.wo to an empty table")
        end
        test_case()
      end

      -- sets window.bo to an empty table
      do
        local test_case = function()
          config.setup()
          eq_deep(config.options.window.bo, {}, "sets window.bo to an empty table")
        end
        test_case()
      end
    end

    -- default keymaps
    do
      -- defines a 'send' keymap
      do
        local test_case = function()
          config.setup()
          check(config.options.keymaps.send ~= nil, "defines a 'send' keymap")
          assert(config.options.keymaps.send)
        end
        test_case()
      end

      -- binds send to <c-s>
      do
        local test_case = function()
          config.setup()
          eq(config.options.keymaps.send[1], "<c-s>", "binds send to <c-s>")
        end
        test_case()
      end

      -- send keymap action is 'send'
      do
        local test_case = function()
          config.setup()
          eq(config.options.keymaps.send[2], "send", "send keymap action is 'send'")
        end
        test_case()
      end

      -- send keymap mode is 'ni'
      do
        local test_case = function()
          config.setup()
          eq(config.options.keymaps.send.mode, "ni", "send keymap mode is 'ni'")
        end
        test_case()
      end

      -- defines a 'close' keymap
      do
        local test_case = function()
          config.setup()
          check(config.options.keymaps.close ~= nil, "defines a 'close' keymap")
          assert(config.options.keymaps.close)
        end
        test_case()
      end

      -- binds close to q
      do
        local test_case = function()
          config.setup()
          eq(config.options.keymaps.close[1], "q", "binds close to q")
        end
        test_case()
      end

      -- close keymap action is 'close'
      do
        local test_case = function()
          config.setup()
          eq(config.options.keymaps.close[2], "close", "close keymap action is 'close'")
        end
        test_case()
      end

      -- close keymap mode is 'n'
      do
        local test_case = function()
          config.setup()
          eq(config.options.keymaps.close.mode, "n", "close keymap mode is 'n'")
        end
        test_case()
      end
    end

    -- setup()
    do
      -- overrides a single window option while preserving the rest
      do
        local test_case = function()
          config.setup()
          config.setup({ window = { width = 80 } })
          eq(config.options.window.width, 80, "overrides a single window option while preserving the rest")
          -- Other defaults must survive
          eq(config.options.window.height, 0.6, "overrides a single window option while preserving the rest")
          eq(config.options.window.border, "rounded", "overrides a single window option while preserving the rest")
          eq(config.options.window.title, " Briefing ", "overrides a single window option while preserving the rest")
        end
        test_case()
      end

      -- overrides multiple window options at once
      do
        local test_case = function()
          config.setup()
          config.setup({ window = { width = 120, height = 0.8, border = "single" } })
          eq(config.options.window.width, 120, "overrides multiple window options at once")
          eq(config.options.window.height, 0.8, "overrides multiple window options at once")
          eq(config.options.window.border, "single", "overrides multiple window options at once")
        end
        test_case()
      end

      -- merges wo overrides without wiping other window keys
      do
        local test_case = function()
          config.setup()
          config.setup({ window = { wo = { wrap = false } } })
          eq((config.options.window.wo or {}).wrap, false, "merges wo overrides without wiping other window keys")
          -- Top-level window key still present
          eq(config.options.window.width, 100, "merges wo overrides without wiping other window keys")
        end
        test_case()
      end

      -- last call wins when called twice with conflicting values
      do
        local test_case = function()
          config.setup()
          config.setup({ window = { width = 50 } })
          config.setup({ window = { width = 90 } })
          eq(config.options.window.width, 90, "last call wins when called twice with conflicting values")
        end
        test_case()
      end

      -- accepts no arguments and restores defaults
      do
        local test_case = function()
          config.setup()
          config.setup({ window = { width = 999 } })
          config.setup()
          eq(config.options.window.width, 100, "accepts no arguments and restores defaults")
        end
        test_case()
      end

      -- stores a window.config callback when provided
      do
        local test_case = function()
          config.setup()
          local cb = function() end
          config.setup({ window = { config = cb } })
          eq(config.options.window.config, cb, "stores a window.config callback when provided")
        end
        test_case()
      end

      -- can disable a keymap by setting it to false
      do
        local test_case = function()
          config.setup()
          config.setup({ keymaps = { close = false } })
          eq(config.options.keymaps.close, false, "can disable a keymap by setting it to false")
        end
        test_case()
      end

      -- preserves other keymaps when one is disabled
      do
        local test_case = function()
          config.setup()
          config.setup({ keymaps = { close = false } })
          check(config.options.keymaps.send ~= nil, "preserves other keymaps when one is disabled")
          eq(config.options.keymaps.send[1], "<c-s>", "preserves other keymaps when one is disabled")
        end
        test_case()
      end

      -- can override a keymap lhs
      do
        local test_case = function()
          config.setup()
          config.setup({ keymaps = { send = { "<leader>s", "send", mode = "n" } } })
          eq(config.options.keymaps.send[1], "<leader>s", "can override a keymap lhs")
        end
        test_case()
      end
    end
  end
end
