-- Run with `just test` (nvim --headless -u NONE --noplugin -l tests/test_briefing.lua).
vim.opt.rtp:append(vim.fn.getcwd())
package.path = package.path .. ";" .. vim.fn.getcwd() .. "/?.lua"

local helpers = require("tests.helpers")

local themes = {
  "tests.health",
  "tests.adapter",
  "tests.buffers",
  "tests.codediff",
  "tests.config",
  "tests.context",
  "tests.context_new",
  "tests.diff",
  "tests.fugitive",
  "tests.init",
  "tests.picker",
  "tests.plugin",
  "tests.ui",
  "tests.regression",
}

local function main()
  for _, name in ipairs(themes) do
    local run = require(name)
    run(helpers)
  end
  print(string.format("briefing tests: OK (%d checks)", helpers.checks))
end

local ok, err = xpcall(main, debug.traceback)
if not ok then
  io.stderr:write("briefing tests failed: " .. tostring(err) .. "\n")
  os.exit(1)
end
os.exit(0)
