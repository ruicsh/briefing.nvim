-- Tests clear package.loaded and re-require modules per case for isolation.
---@diagnostic disable: duplicate-require

return function(h)
  local eq = h.eq
  local check = h.check
  local contains = h.contains

  -- ===== briefing.health (checkhealth) =====
  local health = require("briefing.health")
  local config = require("briefing.config")

  local function new_reporter()
    local warns, infos, errors = {}, {}, 0
    local reporter = {
      start = function() end,
      ok = function() end,
      warn = function(msg)
        warns[#warns + 1] = msg
      end,
      error = function()
        errors = errors + 1
      end,
      info = function(msg)
        infos[#infos + 1] = msg
      end,
    }
    return reporter, warns, function()
      return errors
    end, infos
  end

  -- snacks present: no warnings about the picker, no errors.
  package.loaded["snacks"] = { picker = {} }
  config.setup()
  local reporter, warns, get_errors = new_reporter()
  health.check(reporter)
  eq(get_errors(), 0, "health: no errors with snacks installed")
  check(
    not table.concat(warns, "\n"):find("snacks.nvim not found", 1, true),
    "health: installed snacks is not warned about"
  )

  -- snacks absent: reported as info (builtin picker fallback), never an error.
  package.loaded["snacks"] = nil
  package.preload["snacks"] = nil
  local infos
  reporter, warns, get_errors, infos = new_reporter()
  health.check(reporter)
  eq(get_errors(), 0, "health: missing snacks is not an error")
  contains(table.concat(infos, "\n"), "snacks.nvim not found", "health: missing snacks reported by name")
  contains(table.concat(infos, "\n"), "vim.ui.select fallback", "health: missing snacks mentions builtin fallback")
  check(
    not table.concat(warns, "\n"):find("snacks.nvim not found", 1, true),
    "health: missing snacks is not warned about"
  )

  -- default (terminal) adapter: sidekick is irrelevant and never warned about.
  config.setup()
  package.loaded["sidekick.cli"] = nil
  package.preload["sidekick.cli"] = nil
  reporter, warns, get_errors = new_reporter()
  health.check(reporter)
  eq(get_errors(), 0, "health: no errors with the default terminal adapter")
  check(
    not table.concat(warns, "\n"):find("sidekick", 1, true),
    "health: default terminal adapter does not warn about sidekick"
  )

  -- sidekick adapter (opt-in) without sidekick.nvim: warned by name.
  config.setup({ adapter = { name = "sidekick" } })
  package.loaded["sidekick.cli"] = nil
  package.preload["sidekick.cli"] = nil
  reporter, warns, get_errors = new_reporter()
  health.check(reporter)
  eq(get_errors(), 0, "health: missing sidekick is not an error")
  contains(table.concat(warns, "\n"), "sidekick.nvim not found", "health: missing sidekick warns by name")

  -- sidekick adapter with sidekick.nvim installed: no warning.
  package.preload["sidekick.cli"] = function()
    return {}
  end
  reporter, warns, get_errors = new_reporter()
  health.check(reporter)
  eq(get_errors(), 0, "health: no errors with sidekick installed")
  check(
    not table.concat(warns, "\n"):find("sidekick.nvim not found", 1, true),
    "health: installed sidekick is not warned about"
  )
  package.loaded["sidekick.cli"] = nil
  package.preload["sidekick.cli"] = nil

  -- callback adapter: sidekick is irrelevant and never warned about.
  config.setup({ adapter = { name = "callback" } })
  reporter, warns, get_errors = new_reporter()
  health.check(reporter)
  eq(get_errors(), 0, "health: no errors with callback adapter")
  check(
    not table.concat(warns, "\n"):find("sidekick", 1, true),
    "health: callback adapter does not warn about sidekick"
  )

  -- git missing from PATH: warned about, never an error.
  local empty_bin = vim.fn.tempname()
  vim.fn.mkdir(empty_bin, "p")
  local orig_path = vim.env.PATH
  vim.env.PATH = empty_bin
  reporter, warns, get_errors = new_reporter()
  health.check(reporter)
  vim.env.PATH = orig_path
  eq(get_errors(), 0, "health: missing git is not an error")
  contains(table.concat(warns, "\n"), "git not found", "health: missing git warns by name")
  vim.fn.delete(empty_bin, "rf")
  config.setup()
end
