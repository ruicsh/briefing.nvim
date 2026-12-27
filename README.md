# briefing.nvim

Compose prompts in Neovim, send them straight into your agent's terminal.

briefing.nvim is for people who run their coding agent (`opencode`, `claude`, `codex`, …) in a plain terminal — a Neovim split, `snacks.terminal`, toggleterm, or a tmux pane next to the editor — with no editor-integration plugin in between. It opens a floating window for composing natural language prompts enriched with editor context: reference your current buffer, diagnostics, git diff, or specific files using `#context` variables and `@resource` references, then press `<C-s>`. Tokens resolve inline as text and the prompt is bracketed-pasted into your agent's terminal input — no copy-pasting from a scratch buffer, no typing multiline prompts into the agent TUI.

No other plugin is required to send. If you already use [sidekick.nvim](https://github.com/folke/sidekick.nvim), an opt-in sidekick adapter is included.

![Composing a prompt about a status filter that never reaches the request (keys shown on screen): the briefing float collects the question with a `#diff` and an `@src/db.lua` reference, closes and reopens with the draft intact, then `<C-s>` — with two agent instances running, briefing asks which should receive it, and the resolved prompt lands in the chosen acme-api instance](assets/demo.gif)

## Features

- Floating markdown window tuned for writing prompts (wrap, line breaks, no code autocompletion)
- Context variables (`#buffer`, `#buffers`, `#diagnostics`, `#diff`, `#filepath`, `#selection`, `#quickfix`, `#file`) that resolve editor state into your prompt
- Resource references (`@<file>`, `@<folder>`, `http(s)://url`) for attaching external content
- Interactive file and buffer pickers — fuzzy picker via snacks.picker when installed, built-in `vim.ui.select` fallback otherwise
- Built-in terminal adapter (default): bracketed-pastes into your agent's in-Neovim terminal job, its tmux pane, or a freshly spawned split — clipboard/callback and opt-in sidekick adapters also included
- Reusable prompt templates

## Requirements

- Neovim >= 0.10
- [folke/snacks.nvim](https://github.com/folke/snacks.nvim) — optional, picker backend (adds fuzzy filtering and multi-select; the picker falls back to built-in `vim.ui.select` without it)
- tmux — optional, only for sending to an agent running in a tmux pane outside Neovim
- [folke/sidekick.nvim](https://github.com/folke/sidekick.nvim) — optional, only for the opt-in sidekick adapter

## Installation

Using [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "ruicsh/briefing.nvim",
  keys = {
    { "<leader>b", "<cmd>Briefing<cr>", mode = { "n", "v" }, desc = "Open Briefing" },
  },
  opts = {
    adapter = {
      name = "terminal", -- default
      terminal = {
        command = "opencode", -- or "claude", "codex"; omit to use any single terminal job
      },
    },
  },
}
```

## Usage

### Commands

| Command                    | Description                                     |
| -------------------------- | ----------------------------------------------- |
| `:Briefing`                | Open the floating window                        |
| `:Briefing <template>`     | Open with a template pre-loaded                 |
| `:BriefingTemplate <name>` | Apply a template to the current briefing buffer |
| `:BriefingSend`            | Send the prompt to the configured agent         |

### Keymaps

| Key     | Mode          | Action                               |
| ------- | ------------- | ------------------------------------ |
| `<C-s>` | insert/normal | Send prompt to agent                 |
| `q`     | normal        | Close window (content persists)      |
| `<C-c>` | insert/normal | Reset buffer (clear all content)     |
| `<C-t>` | insert/normal | Open template picker                 |
| `<Tab>` | insert        | Open picker after token or reference |

### Workflow

1. Open the briefing window with `:Briefing`
2. Write your prompt in natural language
3. Add context with `#` variables (e.g. `#buffer`, `#diagnostics`)
4. Reference files with `@` or `#file:<Tab>` to open a picker
5. Press `<C-s>` to resolve all tokens and send the prompt to your agent

### Visual mode

Select text, then run `:Briefing`. The selection is captured and can be referenced in your prompt via `#selection`.

### Git diff buffers

When opening Briefing from a git diff buffer (e.g., from `:Git diff HEAD %` or any buffer with `filetype=git`):

- **Cursor on a hunk** (lines starting with `+`, `-`, or context lines): auto-inserts `#diff:hunk` to capture just that hunk
- **Cursor elsewhere**: auto-inserts `#diff` to capture the entire diff content

This works seamlessly with fugitive, gitsigns, or any tool that creates git diff buffers.

### Buffer lifecycle

- Content **persists** when you close the window with `q` — reopening shows your previous draft
- `<C-c>` clears the buffer completely
- One buffer per tab, reused across open/close cycles

## Context Variables (`#`)

Context variables insert editor state into your prompt.

| Variable              | Description                                    | Notes                                                              |
| --------------------- | ---------------------------------------------- | ------------------------------------------------------------------ |
| `#buffer`             | Current buffer contents                        | —                                                                  |
| `#buffers`            | All listed buffers contents                    | Excludes unlisted, unnamed, and briefing buffers                   |
| `#selection`          | Visual selection captured when Briefing opened | Resolves to empty if no selection was active                       |
| `#diagnostics`        | LSP diagnostics for current buffer (default)   | Same as `#diagnostics:buffer`                                      |
| `#diagnostics:buffer` | LSP diagnostics for current buffer             | —                                                                  |
| `#diagnostics:all`    | LSP diagnostics for entire workspace           | —                                                                  |
| `#diff`               | Changed portions of current buffer (default)   | Same as `#diff:buffer`; in git diff buffers, uses buffer content   |
| `#diff:staged`        | Staged changes                                 | —                                                                  |
| `#diff:buffer`        | Changed portions of current buffer             | `<Tab>` opens buffer picker                                        |
| `#diff:hunk`          | Hunk at cursor position                        | Works in normal buffers, diff mode, fugitive, and git diff buffers |
| `#diff:<file>`        | Diff for a specific file                       | e.g. `#diff:src/foo.lua`                                           |
| `#diff:<sha>`         | Diff for a specific commit                     | e.g. `#diff:abc123`                                                |
| `#file:<path>`        | A specific file's content                      | `<Tab>` opens file picker                                          |
| `#filepath`           | Relative path to the current file              | Resolves to empty for unnamed buffers                              |
| `#filepath:absolute`  | Absolute path to the current file              | —                                                                  |
| `#quickfix`           | Quickfix list contents                         | —                                                                  |

## Resources (`@`)

Resources are explicit references to external content. Type `@` then `<tab>` to open a picker, or type the path manually. URLs are recognized as standalone tokens without a prefix.

| Syntax            | Description                                                                       |
| ----------------- | --------------------------------------------------------------------------------- |
| `@<file-path>`    | Attach a specific file                                                            |
| `@<folder-path>`  | Attach all files in a directory                                                   |
| `http(s)://<url>` | Reference a URL (left in the prompt for the agent to fetch; no `@` prefix needed) |

## Picker

When `<Tab>` is pressed after a token that accepts input, an interactive picker opens:

| Trigger              | Picker        | Result                                       |
| -------------------- | ------------- | -------------------------------------------- |
| `#file:<Tab>`        | File picker   | `#file:src/foo.lua` (multi-select supported) |
| `@<Tab>`             | File picker   | `@src/foo.lua`                               |
| `#buffer:<Tab>`      | Buffer picker | Select from open buffers                     |
| `#diff:buffer:<Tab>` | Buffer picker | `#file:path/to/buffer`                       |

Multi-select in the file picker produces separate tokens: `#file:a.lua #file:b.lua`.

With [folke/snacks.nvim](https://github.com/folke/snacks.nvim) installed, the picker is its fuzzy picker (with multi-select). Without it, briefing falls back to the built-in `vim.ui.select` list — single-select, filtered only as far as your `vim.ui.select` provider allows — so the picker works with no picker plugin installed. The fallback lists files only (the snacks file picker also lists files); type a folder path manually for `@<folder>`.

## Templates

Templates are reusable prompts with pre-configured context variables.

### Defining templates

```lua
require("briefing").setup({
  templates = {
    {
      name = "explain error",
      description = "Explain the current error",
      content = "Explain this error:\n\n#diagnostics",
    },
    {
      name = "review changes",
      description = "Review unstaged changes",
      content = "Please review my changes:\n\n#diff:unstaged",
    },
    {
      name = "refactor selection",
      description = "Refactor selected code",
      content = "Refactor this code for clarity and maintainability:\n\n#selection",
    },
  },
})
```

### Applying templates

- `:Briefing <template>` — open with a template pre-loaded
- `:BriefingTemplate <name>` — apply to the current buffer
- `<C-t>` — open a picker to browse and select templates

## Configuration

The plugin ships with safe defaults and exposes everything through
`require("briefing").setup({ ... })`.

<details>
<summary>Default settings</summary>

<!-- config:start -->

```lua
---@class briefing.Config
local defaults = {
  --- Enable debug logging to :messages (via echom).
  --- Messages are prefixed with "Briefing [debug]:".
  --- Default: false
  ---@type boolean
  debug = false,

  --- Adapter used when sending the prompt.
  --- Built-in values: "terminal" (default), "callback", "sidekick".
  --- May also be a table implementing the adapter interface.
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
    --- else into the tmux pane running it, else spawns it in a new split.
    terminal = {
      --- Agent command, e.g. "opencode", "claude", or { "codex" }.
      --- Recognises its already-running terminal job / tmux pane, and is
      --- spawned in a split when neither is found. Tmux pane matching uses
      --- the pane's current command and title, plus the process tree under
      --- the pane, so node-based and wrapper launches (`node …/cli.js`,
      --- `mise exec opencode`) also match. Any tmux window or session on
      --- the server qualifies, also when Neovim runs outside tmux. When
      --- several panes match, the one in the current buffer's directory
      --- wins; otherwise a picker asks which pane to use.
      --- Default (nil): any single terminal job qualifies; tmux discovery
      --- then only accepts a pane running a known agent (opencode, claude,
      --- codex, aider, gemini, goose), and spawn is disabled.
      ---@type string|string[]?
      command = nil,

      --- Explicit tmux pane target, e.g. "%3" or "{next}".
      --- Takes precedence over job discovery. Default (nil): auto-discover.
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
    --- Called just before the window opens.
    --- Mutate the win_config table to override any option.
    ---@type fun(win_config: vim.api.keyset.win_config)?
    config = nil,
    wo = {}, ---@type vim.wo  window-local option overrides
    bo = {}, ---@type vim.bo  buffer-local option overrides
    -- width / height: absolute integers, or 0–1 as a fraction of the editor size
    width = 100,
    height = 0.6,
    width_positional = 0.4,
    height_positional = 0.3,
    border = "rounded",
    border_positional = "none",
    title = " Briefing ",
    title_pos = "center", ---@type "left"|"center"|"right"
    ---@type briefing.Footer
    footer = {
      enabled = true,                  -- show keymap hint footer on the border
      pos = "center",                  ---@type "left"|"center"|"right"
    },
    position = "smart",                ---@type "center"|"cursor"|"smart"
  },

  --- Named keymaps for the briefing window.
  --- Each entry is { lhs, action, mode?, desc? }.
  --- Set any entry to `false` to disable that binding.
  --- mode is a string of mode characters: "n" = normal, "i" = insert, "ni" = both.
  ---@type table<string, briefing.Keymap|false>
  keymaps = {
    send        = { "<c-s>", "send",        mode = "ni", desc = "send prompt to agent" },
    reset       = { "<c-c>", "reset",       mode = "ni", desc = "clear the buffer" },
    close       = { "q",     "close",       mode = "n",  desc = "close the window" },
    picker      = { "<tab>", "picker",      mode = "i",  desc = "picker after :" },
    template    = { "<c-t>", "template",    mode = "ni", desc = "open template picker" },
  },

  ---@type briefing.Template[]
  templates = {},
}
```

<!-- config:end -->

</details>

## Adapters

Adapters deliver the resolved prompt to your agent. Tokens are always resolved inline as text, except on the sidekick path (below).

### `terminal` (default)

For agents running in a plain terminal with no editor integration. On `<C-s>`, briefing finds your agent and bracketed-pastes the prompt into its input (so TUIs receive it as one paste, not line-by-line submits), then sends Enter unless `submit = false`. Transports, in order:

1. **In-Neovim terminal job** — a `:terminal`/`snacks.terminal`/toggleterm buffer. With `command` set, the job whose buffer name contains it wins (e.g. `term://…:opencode`); without `command`, any single terminal job qualifies. Multiple matches are an error, never a guess.
2. **tmux pane** — any window or session on the tmux server (also when Neovim runs outside tmux): the pane whose current command or title matches `command`, or whose process tree contains the agent (catches node-based installs reporting `node` and wrapper launches like `mise exec opencode`). Without `command`, a single pane running a known agent (`opencode`, `claude`, `codex`, `aider`, `gemini`, `goose`) qualifies instead. If several panes match, the one whose directory matches the current buffer's directory (else Neovim's cwd) wins; if none does, a picker asks which pane — cancelling keeps the draft open. Sent with `tmux paste-buffer -p`, so bracketed paste applies when the agent TUI requested it. Set `pane = "%3"` (or `"{next}"`) to target a pane explicitly and skip discovery.
3. **Spawn** — when neither is found and `command` is set, the agent is opened in a new split and the prompt pasted after `spawn_delay` ms (default 1000) for its TUI to start.

```lua
require("briefing").setup({
  adapter = {
    name = "terminal", -- default
    terminal = {
      command = "opencode", -- or "claude", "codex", { "opencode", "--model", "…" }
      -- pane = "%3",        -- optional: explicit tmux pane, skips discovery
      submit = true,         -- default; false stages the prompt without submitting
    },
  },
})
```

### `callback`

Resolves all tokens into plain text and passes the result to your callback. With no callback configured, the prompt is copied to the system clipboard (`+` register) — note clipboard managers may sync that content elsewhere. One callback covers the remaining raw-terminal setups:

Clipboard (default when callback is nil) — paste into any TUI or web chat:

```lua
require("briefing").setup({
  adapter = {
    name = "callback",
    callback = function(resolved_text)
      vim.fn.setreg("+", resolved_text)
      vim.notify("Copied to clipboard!")
    end,
  },
})
```

A specific in-Neovim terminal job (e.g. one managed by toggleterm/snacks.terminal):

```lua
require("briefing").setup({
  adapter = {
    name = "callback",
    callback = function(resolved_text)
      for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
        local job = vim.bo[bufnr].buftype == "terminal" and vim.b[bufnr].terminal_job_id or nil
        if job and vim.api.nvim_buf_get_name(bufnr):find("opencode", 1, true) then
          vim.fn.chansend(job, "\27[200~" .. resolved_text .. "\27[201~\r")
          return
        end
      end
      vim.notify("Briefing: no opencode terminal job found", vim.log.levels.ERROR)
    end,
  },
})
```

Headless agent run (no persistent TUI):

```lua
require("briefing").setup({
  adapter = {
    name = "callback",
    callback = function(resolved_text)
      vim.system({ "opencode", "run", resolved_text }, { detach = true })
    end,
  },
})
```

### `sidekick` (opt-in)

If you already use [sidekick.nvim](https://github.com/folke/sidekick.nvim) to host your agents, briefing can send through it instead. When `tool = "opencode"`, `#buffer` and `#buffers` are translated to `@<relative-path>` references so opencode can resolve the files itself. All other tokens are resolved by briefing.nvim and inlined as text before sending.

```lua
require("briefing").setup({
  adapter = {
    name = "sidekick",
    sidekick = {
      -- Pin a specific tool so you never have to pick one:
      tool = "opencode", -- or "claude", "gemini", etc.
      -- Set to false to append the prompt without auto-submitting:
      submit = true,     -- default
    },
  },
})
```

Requires `folke/sidekick.nvim` to be installed and configured. The default `terminal` adapter needs no plugins.

## Lua API

```lua
require("briefing").open()                       -- open empty window
require("briefing").open({ template = "name" })  -- open with template
require("briefing").open({ content = "text" })   -- open with content
require("briefing").send()                       -- send current buffer
require("briefing").close()                      -- close window
require("briefing").reset()                      -- clear buffer
````

## Syntax Highlighting

Tokens in the briefing buffer are highlighted:

| Pattern              | Highlight Group                      | Default Link       |
| -------------------- | ------------------------------------ | ------------------ |
| `#context`           | `BriefingContext`                    | `@keyword`         |
| `#context:suboption` | `BriefingContext` + dimmed suboption | `@keyword`         |
| `@path`              | `BriefingResource`                   | `@string`          |
| `http(s)://url`      | `BriefingUrl`                        | `@markup.link.url` |

Override these highlight groups in your colorscheme to customize appearance.

## Development

`:checkhealth briefing` reports the Neovim version, the configured adapter (and whether tmux is available for the terminal adapter's pane transport, or sidekick.nvim is installed for the opt-in sidekick adapter), and whether git is available for `#diff`.

```bash
just test   # headless specs (single plain script, no dependencies)
just check  # format (stylua), lint (luacheck), tests
just types  # EmmyLua type-check
```

MIT — see [LICENSE](LICENSE).
