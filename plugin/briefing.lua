if vim.g.loaded_briefing then
  return
end
vim.g.loaded_briefing = true

local function trimmed_args(opts)
  local args = opts.args or ""
  args = args:gsub("^%s+", "")
  args = args:gsub("%s+$", "")
  return args
end

vim.api.nvim_create_user_command("Briefing", function(opts)
  local name = trimmed_args(opts)
  if name ~= "" then
    require("briefing").open({ template = name })
  else
    require("briefing").open()
  end
end, { desc = "Open the Briefing prompt window", nargs = "*" })

vim.api.nvim_create_user_command("BriefingTemplate", function(opts)
  require("briefing").apply_template(trimmed_args(opts))
end, { desc = "Apply a Briefing template to the current buffer", nargs = "+" })

vim.api.nvim_create_user_command("BriefingSend", function()
  require("briefing").send()
end, { desc = "Send the Briefing prompt to the configured agent" })
