local M = {}

--- A named keymap entry for the briefing window.
--- Set a keymap to `false` in your config to disable it entirely.
---@class briefing.Keymap
---@field [1] string            lhs – the key sequence to bind
---@field [2] string|fun()      action name ("send" | "close" | "reset" | "picker" | "template") or a custom function
---@field mode? string|string[]  mode characters concatenated (e.g. "ni" for normal + insert), or a list of modes. Default: "n"
---@field desc? string          human-readable description shown in which-key / :map

--- Footer configuration for the briefing window border.
---@class briefing.Footer
---@field enabled? boolean               show the keymap hint footer (default: true)
---@field pos? "left"|"center"|"right"   footer alignment (default: "center")

---@class briefing.Window.Opts
---@field config? fun(win_config: table)  called just before the window opens; mutate the table to override any option
---@field wo? table   window-local option overrides applied after the defaults
---@field bo? table   buffer-local option overrides applied after the defaults
---@field width? number    window width – values 0–1 are treated as a fraction of the editor width
---@field height? number   window height – values 0–1 are treated as a fraction of the editor height
---@field width_positional? number  window width when using cursor positioning (default: 0.4, a fraction)
---@field height_positional? number  window height when using cursor positioning (default: 0.3, a fraction)
---@field border? string   border style passed to nvim_open_win
---@field border_positional? string  border style for positional windows (default: "none")
---@field title? string    window title
---@field title_pos? "left"|"center"|"right"  title alignment
---@field footer? briefing.Footer  footer keymap hints rendered on the window border
---@field position? "center"|"cursor"|"smart"  window positioning strategy (default: "smart")

--- Adapter configuration for the briefing send action.
---@class briefing.Adapter
---@field name? string|table  built-in adapter name ("terminal" | "callback" | "sidekick") or a custom adapter table
---@field callback? fun(resolved_text: string)  called by the callback adapter with the fully resolved prompt
---@field terminal? briefing.TerminalAdapterConfig
---@field sidekick? briefing.SidekickAdapterConfig

--- Options for the terminal adapter (the default): paste the resolved
--- prompt into a plain terminal running your agent.
---@class briefing.TerminalAdapterConfig
---@field command? string|string[]  agent command (e.g. "opencode", "claude", { "codex" }); recognises its terminal job by name, and is spawned in a split when no job is found; tmux panes are listed for picking instead of being recognised
---@field pane? string  explicit tmux pane target (e.g. "%3", "{next}"); takes precedence over job discovery and the pane list
---@field submit? boolean  send Enter after pasting (default true); false leaves the prompt staged in the agent input
---@field spawn_delay? integer  milliseconds to wait for a spawned agent TUI to start before pasting (default 1000)

--- Configuration for the sidekick adapter.
---@class briefing.SidekickAdapterConfig
---@field tool? string          sidekick CLI tool name to target (e.g. "opencode"). nil uses the active session.
---@field submit? boolean       submit the prompt automatically after appending (default: true)

--- A named prompt template.
---@class briefing.Template
---@field name string
---@field description? string
---@field content string

--- Full briefing configuration, as stored after setup() merges user opts over the defaults.
---@class briefing.Config
---@field debug boolean
---@field adapter briefing.Adapter
---@field window briefing.Window.Opts
---@field keymaps table<string, briefing.Keymap|false>
---@field templates briefing.Template[]

--- User-facing setup() options: every field optional, deep-merged over the defaults.
---@class briefing.SetupOpts
---@field debug? boolean
---@field adapter? briefing.Adapter
---@field window? briefing.Window.Opts
---@field keymaps? table<string, briefing.Keymap|false>
---@field templates? briefing.Template[]

---@type briefing.Config
local defaults = {
  --- Enable debug logging to :messages (via echom).
  --- Messages are prefixed with "Briefing [debug]:".
  --- Default: false
  ---@type boolean
  debug = false,

  ---@type briefing.Adapter
  adapter = {
    --- Built-in adapter to use: "terminal" (default), "callback", or "sidekick".
    --- May also be a table implementing the adapter interface ({ send = fun(...) }).
    name = "terminal",

    --- Called by the callback adapter with the fully resolved prompt text.
    --- Default (nil): copies the prompt to the system clipboard.
    callback = nil,

    --- Options for the terminal adapter (default). Pastes the resolved prompt
    --- (bracketed paste) into an in-Neovim terminal job running the agent,
    --- else lists the server's tmux panes for picking, else spawns it in a
    --- new split.
    terminal = {
      --- Agent command, e.g. "opencode", "claude", or { "codex" }.
      --- Recognises its already-running terminal job by name, and is
      --- spawned in a split when no job is found. Tmux: when no job
      --- matches, every pane except Neovim's own is listed (id,
      --- session:window, path, current command, title) and the prompt
      --- goes to the pane you pick — briefing never guesses which pane
      --- runs the agent, so node-based and wrapper launches
      --- (`node …/cli.js`, `mise exec opencode`) need no special
      --- handling. Cancelling the picker keeps the draft open.
      --- Default (nil): any single terminal job qualifies and spawn is
      --- disabled; the tmux pane list still applies.
      ---@type string|string[]?
      command = nil,

      --- Explicit tmux pane target, e.g. "%3" or "{next}".
      --- Takes precedence over job discovery and the pane list.
      --- Default (nil): list panes for picking.
      ---@type string?
      pane = nil,

      --- Send Enter after pasting. Set to false to stage the prompt in the
      --- agent input without submitting (useful for review before send).
      --- Default: true
      ---@type boolean
      submit = true,

      --- Milliseconds to wait for a spawned agent TUI to start before pasting.
      --- Default: 1000
      ---@type integer
      spawn_delay = 1000,
    },

    --- Options for the (opt-in) sidekick adapter.
    sidekick = {
      --- sidekick CLI tool to target when sending the prompt.
      --- Set to a tool name (e.g. "opencode", "claude") to always send to that tool.
      --- Default (nil): sends to the active sidekick session, or opens
      --- sidekick's tool picker when none is attached; briefing closes after you pick.
      ---@type string?
      tool = nil,

      --- Automatically submit the prompt after appending it to the tool input.
      --- Set to false to only append without submitting (useful for review before send).
      --- Default: true
      ---@type boolean
      submit = true,
    },
  },

  ---@type briefing.Window.Opts
  window = {
    config = nil,
    wo = {},
    bo = {},
    width = 100,
    height = 0.6,
    width_positional = 0.4,
    height_positional = 0.3,
    border = "rounded",
    border_positional = "none",
    title = " Briefing ",
    title_pos = "center",
    footer = {
      enabled = true,
      pos = "center",
    },
    position = "smart",
  },

  --- Named keymaps for the briefing window.
  --- Each entry is { lhs, action, mode?, desc? }; action is a built-in
  --- action name ("send" | "close" | "reset" | "picker" | "template")
  --- or a custom function.
  --- Set any entry to `false` to disable that binding.
  --- mode is a string of mode characters ("ni" = normal + insert) or a list of modes.
  ---@type table<string, briefing.Keymap|false>
  keymaps = {
    send = { "<c-s>", "send", mode = "ni", desc = "send prompt to agent" },
    reset = { "<c-c>", "reset", mode = "ni", desc = "clear the buffer" },
    close = { "q", "close", mode = "n", desc = "close the window" },
    picker = { "<Tab>", "picker", mode = "i", desc = "picker / autocomplete" },
    template = { "<c-t>", "template", mode = "ni", desc = "open template picker" },
  },

  ---@type briefing.Template[]
  templates = {},
}

---@type briefing.Config
M.options = vim.deepcopy(defaults)

---@param opts? briefing.SetupOpts
function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", defaults, opts or {})
end

-- Initialize with defaults
M.setup()

--- Find a configured template by name.
---@param name string
---@return briefing.Template|nil
function M.find_template(name)
  for _, template in ipairs(M.options.templates or {}) do
    if template.name == name then
      return template
    end
  end
  return nil
end

return M
