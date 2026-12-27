# briefing.nvim

Compose prompts in Neovim, send them straight into your agent's terminal.

briefing.nvim is for people who run their coding agent (`opencode`, `claude`, `codex`, …) in a plain terminal — a Neovim split, `snacks.terminal`, toggleterm, or a tmux pane next to the editor — with no editor-integration plugin in between. It opens a floating window for composing natural language prompts enriched with editor context: reference your current buffer, diagnostics, git diff, or specific files using `#context` variables and `@resource` references, then press `<C-s>`. Tokens resolve inline as text and the prompt is bracketed-pasted into your agent's terminal input — no copy-pasting from a scratch buffer, no typing multiline prompts into the agent TUI.

No other plugin is required to send. If you already use [sidekick.nvim](https://github.com/folke/sidekick.nvim), an opt-in sidekick adapter is included.

![Composing a prompt about a status filter that never reaches the request (keys shown on screen): the briefing float collects the question, completing `#diff:unstaged` via `<Tab>` autocomplete and picking `@src/db.lua` in the file picker, closes and reopens with the draft intact, then `<C-s>` — with two agent instances running, briefing asks which should receive it, and the resolved prompt lands in the chosen acme-api instance](assets/demo.gif)

## Features

- Floating markdown window tuned for writing prompts (wrap, line breaks, no code autocompletion)
- Context variables (`#buffer`, `#buffers`, `#diagnostics`, `#diff`, `#filepath`, `#selection`, `#quickfix`, `#file`) that resolve editor state into your prompt — `<Tab>` after `#` autocompletes names and suboptions
- Resource references (`@<file>`, `@<folder>`, `http(s)://url`): `@path` is shorthand for `#file:path`; both inline file contents into the prompt
- Interactive file and buffer pickers — fuzzy picker via snacks.picker when installed, built-in `vim.ui.select` fallback otherwise
- Built-in terminal adapter (default): bracketed-pastes into your agent's in-Neovim terminal job, a tmux pane you pick from a list, or a freshly spawned split — clipboard/callback and opt-in sidekick adapters also included
- Reusable prompt templates

## Requirements

- Neovim >= 0.10
- [folke/snacks.nvim](https://github.com/folke/snacks.nvim) — optional, picker backend (adds fuzzy filtering and multi-select; the picker falls back to built-in `vim.ui.select` without it)
- git — optional, for `#diff` and for listing files in the fallback picker
- tmux — optional, only for sending to an agent running in a tmux pane outside Neovim
- [folke/sidekick.nvim](https://github.com/folke/sidekick.nvim) — optional, only for the opt-in sidekick adapter
- [vim-fugitive](https://github.com/tpope/vim-fugitive) and [codediff.nvim](https://github.com/esmuellert/codediff.nvim) — optional, only for opening Briefing from their buffers (see [Diff buffers](#diff-buffers))

## Installation

Using [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  "ruicsh/briefing.nvim",
  keys = {
    { "<localleader>b", "<cmd>Briefing<cr>", mode = { "n", "v" }, desc = "Open Briefing" },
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

| Key     | Mode          | Action                                               |
| ------- | ------------- | ---------------------------------------------------- |
| `<C-s>` | insert/normal | Send prompt to agent                                 |
| `q`     | normal        | Close window (content persists)                      |
| `<C-c>` | insert/normal | Reset buffer (clear all content)                     |
| `<C-t>` | insert/normal | Open template picker                                 |
| `<Tab>` | insert        | Picker after token/reference; autocomplete after `#` |

### Workflow

1. Open the briefing window with `:Briefing`
2. Write your prompt in natural language
3. Add context with `#` variables (e.g. `#buffer`, `#diagnostics`) — type `#` then `<Tab>` to autocomplete, again after `:` for suboptions
4. Reference files with `@` or `#file:<Tab>` to open a picker
5. Press `<C-s>` to resolve all tokens and send the prompt to your agent

### Visual mode

Select text, then run `:Briefing`. The selection is captured and can be referenced in your prompt via `#selection`. Briefing also pre-fills `on file: #filepath` (when the source buffer is named) followed by `#selection`, and opens the smaller positional window described under [Configuration](#configuration).

### Diff buffers

Opening Briefing from a diff buffer auto-inserts a token for the context under the cursor:

- **`filetype=git` buffer** (e.g. `:Git diff HEAD %`): cursor on a hunk line (starts with `+`, `-`, or space, excluding `+++`/`---` headers) inserts `#diff:hunk`; elsewhere inserts `#diff` (the whole buffer content)
- **fugitive summary buffer**: cursor on a diff line inserts `#diff:hunk`; on a filename line inserts `#diff:<path>`; in a `fugitive://` diff buffer inserts `#diff:hunk`
- **codediff.nvim buffer** (either side of a session): inserts `#diff:hunk`

### Buffer lifecycle

- Content **persists** when you close the window with `q` — reopening shows your previous draft
- Auto-inserted scaffolds above are **appended** after a blank separator line when a draft already exists; an explicit template or `content` (see [Lua API](#lua-api)) **replaces** the buffer
- `<C-c>` clears the buffer completely
- One buffer per tab, reused across open/close cycles

## Context variables (`#`) and resources (`@`)

One token system, two prefixes by provenance:

- `#` names **editor state** only briefing can supply — current buffer, selection, diagnostics, git diff, quickfix, filepath. Briefing expands each inline as text before sending.
- `@<path>` names **disk content** — a file or folder. `@src/db.lua` is shorthand for `#file:src/db.lua`; both read from disk and inline contents as fenced text. The agent receives file contents, not the reference.
- Bare `http(s)://url` is the exception: left in the prompt untouched for the agent to fetch.

Type `#` then `<Tab>` to autocomplete variable names, and `<Tab>` again after `:` to autocomplete suboptions (`#diff:st<Tab>` → `#diff:staged`).

| Syntax                | Description                                    | Notes                                                              |
| --------------------- | ---------------------------------------------- | ------------------------------------------------------------------ |
| `#buffer`             | Current buffer contents                        | —                                                                  |
| `#buffers`            | All listed buffers contents                    | Excludes unlisted, unnamed, briefing, and non-normal buffers       |
| `#selection`          | Visual selection captured when Briefing opened | Resolves to empty if no selection was active                       |
| `#diagnostics`        | LSP diagnostics for current buffer (default)   | Same as `#diagnostics:buffer`                                      |
| `#diagnostics:buffer` | LSP diagnostics for current buffer             | —                                                                  |
| `#diagnostics:all`    | LSP diagnostics for entire workspace           | —                                                                  |
| `#diff`               | Changed portions of current buffer (default)   | Same as `#diff:buffer`; in git diff buffers, uses buffer content   |
| `#diff:staged`        | Staged changes                                 | —                                                                  |
| `#diff:unstaged`      | Unstaged changes                               | —                                                                  |
| `#diff:buffer`        | Changed portions of current buffer             | `<Tab>` after `#diff:buffer:` opens buffer picker                  |
| `#diff:hunk`          | Hunk at cursor position                        | Normal buffers, diff mode, fugitive, codediff, git diff buffers    |
| `#diff:<file>`        | Diff for a specific file                       | e.g. `#diff:src/foo.lua`; unstaged → staged → untracked            |
| `#diff:<revspec>`     | Diff for a specific commit/revision            | e.g. `#diff:abc123`, `#diff:HEAD~1`                                |
| `#file:<path>`        | A specific file's or folder's content          | Same as `@<path>` (folders recursive); `<Tab>` opens file picker   |
| `#filepath`           | Relative path to the current file              | Resolves to empty for unnamed buffers                              |
| `#filepath:absolute`  | Absolute path to the current file              | —                                                                  |
| `#quickfix`           | Quickfix list contents                         | —                                                                  |
| `@<file-path>`        | Attach a specific file                         | Same as `#file:<path>`; `<Tab>` opens file picker                  |
| `@<folder-path>`      | Attach all files in a directory                | Recursive                                                          |
| `http(s)://<url>`     | Reference a URL                                | Left in prompt for agent to fetch; no `@` prefix needed            |

## Picker

What `<Tab>` does depends on what precedes the cursor:

| Trigger                        | Picker                 | Result                                       |
| ------------------------------ | ---------------------- | -------------------------------------------- |
| `#<Tab>`, `#di<Tab>`           | Context autocomplete   | Completed token, e.g. `#diagnostics`         |
| `#diff:<Tab>`, `#diff:st<Tab>` | Suboption autocomplete | `#diff:staged`                               |
| `#file:<Tab>`                  | File picker            | `#file:src/foo.lua` (snacks multi-select)    |
| `@<Tab>`                       | File picker            | `@src/foo.lua`                               |
| `#buffer:<Tab>`                | Buffer picker          | `#file:path/to/buffer` for the chosen buffer |
| `#diff:buffer:<Tab>`           | Buffer picker          | `#file:path/to/buffer`                       |

Autocomplete uses Neovim's insert-completion popup: `<C-n>`/`<C-p>` to move, `<CR>` or `<C-y>` to accept, and typing more characters keeps filtering. `<Tab>` anywhere else inserts a literal tab.

Multi-select in the file picker produces separate tokens: `#file:a.lua #file:b.lua`.

With [folke/snacks.nvim](https://github.com/folke/snacks.nvim) installed, the picker is its fuzzy picker (with multi-select). Without it, briefing falls back to the built-in `vim.ui.select` list — single-select, filtered only as far as your `vim.ui.select` provider allows — so the picker works with no picker plugin installed. The fallback lists files under the cwd via `git ls-files` (tracked plus untracked, honoring `.gitignore`) inside a worktree, else via `rg`/`fd` when available, else a glob excluding hidden paths. Neither picker lists folders; type a folder path manually for `@<folder>`.

Paths containing spaces selected in a picker are inserted with `\ ` escapes (e.g. `#file:my\ file.lua`), decoded again on resolve — type manual paths the same way.

## Templates

Templates are reusable prompts with pre-configured context variables. Each template has a `name` and `content`; `description` is optional and shown next to the name in the template picker.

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
  --- Each entry is { lhs, action, mode?, desc? }; action is a built-in
  --- action name ("send" | "close" | "reset" | "picker" | "template")
  --- or a custom function.
  --- Set any entry to `false` to disable that binding.
  --- mode is a string of mode characters ("ni" = normal + insert) or a list of modes.
  ---@type table<string, briefing.Keymap|false>
  keymaps = {
    send        = { "<c-s>", "send",        mode = "ni", desc = "send prompt to agent" },
    reset       = { "<c-c>", "reset",       mode = "ni", desc = "clear the buffer" },
    close       = { "q",     "close",       mode = "n",  desc = "close the window" },
    picker      = { "<Tab>", "picker",      mode = "i",  desc = "picker / autocomplete" },
    template    = { "<c-t>", "template",    mode = "ni", desc = "open template picker" },
  },

  ---@type briefing.Template[]
  templates = {},
}
```

<!-- config:end -->

</details>

Beyond the dump:

- `window.position = "smart"` (default) opens a smaller window next to the cursor for positional contexts (visual selection, diff buffers above) and a centred window otherwise; `"center"` always centres, `"cursor"` always positions at the cursor. `width_positional` / `height_positional` / `border_positional` size the positional window.
- `window.config`, when set, is called with the `win_config` table just before the window opens; mutate it to override any option. `window.wo` / `window.bo` apply buffer/window-local option overrides, and `window.footer` controls the keymap-hint footer on the border.
- Keymap entries can be set to `false` to disable them, and the action may be a custom function instead of a built-in action name.

## Adapters

Adapters deliver the resolved prompt to your agent. Tokens — including `@path` references — are always resolved inline as text, except on the sidekick path (below), where `#buffer`, `#buffers`, and `#file:` become `@refs` for opencode when `sidekick.tool = "opencode"`.

### `terminal` (default)

For agents running in a plain terminal with no editor integration. On `<C-s>`, briefing bracketed-pastes the prompt into its input (so TUIs receive it as one paste, not line-by-line submits) via the first transport that applies, then sends Enter unless `submit = false`. Setting `pane` (below) targets that tmux pane directly, ahead of every transport here. Transports, in order:

1. **In-Neovim terminal job** — a `:terminal`/`snacks.terminal`/toggleterm buffer. With `command` set, the job whose buffer name's segment after the final `:` is the command name, optionally followed by arguments, wins (e.g. `term://…:opencode`); without `command`, any single terminal job qualifies. Multiple matches are an error, never a guess. A job that no longer accepts input falls through to the transports below.
2. **tmux pane list** — every pane on the tmux server except Neovim's own (any window or session, also when Neovim runs outside tmux) is listed with its id, `session:window`, path, current command, and title, and the prompt goes to the pane you pick. Briefing never guesses which pane runs the agent, so node-based installs reporting `node` and wrapper launches like `mise exec opencode` need no special handling — you recognise the pane from its label. Cancelling the picker keeps the draft open. Sent with `tmux paste-buffer -p`, so bracketed paste applies when the agent TUI requested it.
3. **Spawn** — when no job matches, tmux is unavailable or lists no panes, and `command` is set, the agent is opened in a new split and the prompt pasted after `spawn_delay` ms (default 1000) for its TUI to start.

```lua
require("briefing").setup({
  adapter = {
    name = "terminal", -- default
    terminal = {
      command = "opencode", -- or "claude", "codex", { "opencode", "--model", "…" }
      -- pane = "%3",        -- optional: explicit tmux pane, skips the pane list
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

If you already use [sidekick.nvim](https://github.com/folke/sidekick.nvim) to host your agents, briefing can send through it instead. When `tool = "opencode"`, `#buffer`, `#buffers`, and `#file:<path>` are translated to `@<relative-path>` references so opencode can resolve the files itself; with any other tool (or `tool = nil`, the active session), every token is resolved by briefing.nvim and inlined as text before sending. With a pinned tool, an already-running local session is reused when one exists, otherwise a new local session is created for it.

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

### Custom adapter

Set `adapter.name` to a table with a `send` function to deliver the prompt yourself. An unknown adapter name, or a table without `send`, falls back to the `callback` adapter with an error notification.

```lua
require("briefing").setup({
  adapter = {
    name = {
      ---@param raw_text string  trimmed prompt with `@path` rewritten to `#file:path`; tokens unresolved
      ---@param tokens briefing.Token[]  parsed tokens ({ name, suboption, raw, first, last } indexing `raw_text`)
      ---@param prev_winid? integer  window active before briefing opened (source buffer)
      ---@return boolean?  false keeps the briefing window open (async send:
      ---                  close it yourself with require("briefing").close() when done)
      send = function(raw_text, tokens, prev_winid)
        local context = require("briefing.context")
        local resolved = context.substitute(raw_text, tokens, function(token)
          return context.resolve(token, prev_winid)
        end)
        -- deliver `resolved` however you like
      end,
    },
  },
})
```

## Lua API

```lua
require("briefing").open()                       -- open empty window
require("briefing").open({ template = "name" })  -- open with template
require("briefing").open({ content = "text" })   -- open with content (wins over template)
require("briefing").send()                       -- send current buffer
require("briefing").apply_template("name")       -- replace current tab's briefing buffer with template (needs one open in the tab)
require("briefing").close()                      -- close window
require("briefing").reset()                      -- clear buffer
```

## Syntax Highlighting

Tokens in the briefing buffer are highlighted:

| Pattern              | Highlight Group              | Default Link       |
| -------------------- | ---------------------------- | ------------------ |
| `#context`           | `BriefingContext`            | `@keyword`         |
| `:suboption` suffix  | `BriefingContextSuboption`   | `@comment` dimmed  |
| `@path`              | `BriefingResource`           | `@string`          |
| `http(s)://url`      | `BriefingUrl`                | `@markup.link.url` |

Override these highlight groups in your colorscheme to customize appearance.

## Development

`:checkhealth briefing` reports the Neovim version, whether snacks.nvim is available for the picker, the configured adapter (and whether tmux is available for the terminal adapter's pane transport, or sidekick.nvim is installed for the opt-in sidekick adapter), and whether git is available for `#diff`.

```bash
just test   # headless specs (single plain script, no dependencies)
just check  # format check (stylua), lint (luacheck), tests
just types  # EmmyLua type-check
```

## Acknowledgements

briefing.nvim draws inspiration from several projects:

- codecompanion.nvim — editor context system
- CopilotChat.nvim — context variables and chat UX
- sidekick.nvim — prompts, context, and agent integration
- avante.nvim — mentions and context triggers
- opencode.nvim — context system
- Cursor — `@` references and context model

MIT — see [LICENSE](LICENSE).
