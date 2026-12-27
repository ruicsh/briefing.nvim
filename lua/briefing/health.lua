---`:checkhealth briefing` — report the versions and pieces briefing
---uses. Only Neovim itself is required: the floating window, context
---resolution, and the default terminal adapter work without snacks.nvim
---(the `<Tab>` picker falls back to a builtin `vim.ui.select` list
---without it; snacks adds fuzzy filtering and multi-select),
---sidekick.nvim (only the opt-in sidekick adapter needs it), tmux
---(only the terminal adapter's pane transport needs it), and git
---(only `#diff` and the fallback file listing need it).
local M = {}

local MIN_NVIM = "0.10"

---Health API used to be `report_*`; keep working on both shapes.
---@return table
local function reporter()
  local h = vim.health or require("health")
  return {
    start = h.start or h.report_start,
    ok = h.ok or h.report_ok,
    warn = h.warn or h.report_warn,
    error = h.error or h.report_error,
    info = h.info or h.report_info,
  }
end

---@param out table
local function nvim_check(out)
  out.start("Neovim")
  if vim.fn.has("nvim-" .. MIN_NVIM) == 1 then
    out.ok("Neovim >= " .. MIN_NVIM)
  else
    out.error("Neovim >= " .. MIN_NVIM .. " is required", {
      "briefing.nvim uses APIs added in " .. MIN_NVIM .. "; upgrade Neovim.",
    })
  end
end

---@param out table
local function snacks_check(out)
  out.start("snacks.nvim (picker)")
  local ok, snacks = pcall(require, "snacks")
  if ok and snacks.picker then
    out.ok("snacks.nvim found; the <Tab> picker has fuzzy filtering and multi-select")
  else
    out.info("snacks.nvim not found; the <Tab> picker uses the builtin vim.ui.select fallback (single-select)", {
      "Install folke/snacks.nvim for fuzzy filtering and multi-select in the picker; everything else works without it.",
    })
  end
end

---@param out table
local function adapter_check(out)
  out.start("adapter")
  local adapter_cfg = require("briefing.config").options.adapter
  local name = type(adapter_cfg) == "table" and adapter_cfg.name or nil
  if type(name) == "table" then
    if type(name.send) == "function" then
      out.ok("a custom adapter table is configured; sidekick.nvim is not required")
    else
      out.error("a custom adapter table is configured but has no send() function")
    end
    return
  end
  if name == "callback" then
    out.ok('adapter "callback" configured; sidekick.nvim is not required')
    return
  end
  if name == "terminal" or name == nil then
    out.ok('adapter "terminal" configured; sidekick.nvim is not required')
    if vim.fn.executable("tmux") ~= 1 then
      out.info(
        "tmux not found; the terminal adapter's tmux-pane transport is unavailable (in-Neovim terminal jobs still work)"
      )
    end
    return
  end
  if name ~= "sidekick" then
    out.warn(
      string.format(
        'unknown adapter %q; expected "terminal", "callback", "sidekick", or a custom table',
        tostring(name)
      )
    )
    return
  end
  local ok = pcall(require, "sidekick.cli")
  if ok then
    out.ok("sidekick.nvim found; the sidekick adapter can send prompts")
  else
    out.warn("sidekick.nvim not found; the sidekick adapter cannot send prompts", {
      'Install folke/sidekick.nvim and configure it, or set adapter.name = "terminal" (default) to send via a plain terminal instead.',
    })
  end
end

---@param out table
local function git_check(out)
  out.start("git")
  if vim.fn.executable("git") ~= 1 then
    out.warn("git not found in PATH (optional)", {
      "Without git, the #diff context variable cannot resolve diffs.",
    })
    return
  end
  local version = vim.fn.systemlist({ "git", "--version" })
  if vim.v.shell_error ~= 0 or not version[1] then
    out.warn("git found but `git --version` failed")
    return
  end
  out.ok(version[1])
end

---Entry point for `:checkhealth briefing`.
---@param out? table health reporter; tests pass a stub
function M.check(out)
  out = out or reporter()
  nvim_check(out)
  snacks_check(out)
  adapter_check(out)
  git_check(out)
end

return M
