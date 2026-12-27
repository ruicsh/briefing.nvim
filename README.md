# briefing.nvim

Compose prompts in Neovim, send them to your agent's terminal.

For people who run their coding agent (`opencode`, `claude`, `codex`, …) in a plain terminal — a Neovim split, `snacks.terminal`, toggleterm, or tmux pane — with no editor-integration plugin. briefing.nvim opens a floating window for prompts enriched with editor context: reference the current buffer, diagnostics, git diff, or files with `#context` variables and `@resource` references, then press `<C-s>`. Tokens resolve inline as text and are bracketed-pasted into the agent's input — no copy-pasting or typing multiline prompts into the TUI.

No other plugin is needed to send. An opt-in [sidekick.nvim](https://github.com/folke/sidekick.nvim) adapter is included if you already use it.

![Demo: composing a prompt, completing `#diff:unstaged` and picking `@src/db.lua`, closing and reopening with the draft intact, then sending with `<C-s>` to the chosen agent instance](assets/demo.gif)

## Features

- Floating markdown window for writing prompts (wrap, line breaks, no code autocompletion)
- Context variables (`#buffer`, `#buffers`, `#diagnostics`, `#diff`, `#filepath`, `#selection`, `#quickfix`, `#file`) resolved from editor state — `<Tab>` after `#` autocompletes names and suboptions
- Resource references (`@<file>`, `@<folder>`, `http(s)://url`): `@path` is shorthand for `#file:path`; both inline file contents
- File/buffer pickers — snacks.picker fuzzy picker when installed, built-in `vim.ui.select` fallback otherwise
- Terminal adapter (default): bracketed-paste into an in-Neovim terminal job, a tmux pane you pick, or a freshly spawned split; clipboard/callback and opt-in sidekick adapters included
- Reusable prompt templates

## Requirements

- Neovim >= 0.10
- [folke/snacks.nvim](https://github.com/folke/snacks.nvim) — optional picker backend (fuzzy filtering, multi-select); falls back to `vim.ui.select` without it
- git — optional, for `#diff` and fallback-picker file listing
- tmux — optional, for sending to an agent in a tmux pane outside Neovim
- [folke/sidekick.nvim](https://github.com/folke/sidekick.nvim) — optional, for the sidekick adapter
- [vim-fugitive](https://github.com/tpope/vim-fugitive) and [codediff.nvim](https://github.com/esmuellert/codediff.nvim) — optional, for opening Briefing from their buffers (see [Diff buffers](#diff-buffers))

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
      name = "terminal", -- default; or "callback", "sidekick", or a custom { send = ... } table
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

1. Open with `:Briefing`
2. Write your prompt
3. Add context with `#` variables (e.g. `#buffer`) — type `#` then `<Tab>` to autocomplete, again after `:` for suboptions
4. Reference files with `@` or `#file:<Tab>` to open a picker
5. Press `<C-s>` to resolve tokens and send

### Visual mode

Select text, then run `:Briefing`. The selection is captured for `#selection`; the buffer is pre-filled with `on file: #filepath` (when the source buffer is named) followed by `#selection`, in the smaller positional window (see [Configuration](#configuration)).

### Diff buffers

Opening Briefing from a diff buffer auto-inserts a token for the context under the cursor:

- **`filetype=git` buffer**: hunk line (`+`/`-`/space, excluding `+++`/`---`) → `#diff:hunk`; elsewhere → `#diff` (whole buffer)
- **fugitive**: diff line → `#diff:hunk`; filename line → `#diff:<path>`; `fugitive://` diff buffer → `#diff:hunk`
- **codediff.nvim** (either side): `#diff:hunk`

### Buffer lifecycle

- Content **persists** after closing with `q` — reopening shows your draft
- Auto-inserted scaffolds **append** after a blank line if a draft exists; an explicit template or `content` **replaces** the buffer (see [Lua API](#lua-api))
- `<C-c>` clears the buffer
- One buffer per tab, reused across open/close

## Context variables (`#`) and resources (`@`)

One token system, two prefixes by provenance:

- `#` = **editor state** only briefing can supply (current buffer, selection, diagnostics, git diff, quickfix, filepath), expanded inline as text
- `@<path>` = **disk content** (file or folder); `@src/db.lua` ≡ `#file:src/db.lua` — both read from disk and inline contents as fenced text. The agent gets contents, not the reference
- Bare `http(s)://url`: left untouched for the agent to fetch

Type `#` then `<Tab>` to autocomplete names; `<Tab>` after `:` autocompletes suboptions (`#diff:st<Tab>` → `#diff:staged`).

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

Autocomplete uses the insert-completion popup (`<C-n>`/`<C-p>` to move, `<CR>`/`<C-y>` to accept); typing more keeps filtering. `<Tab>` elsewhere inserts a literal tab.

Multi-select in the file picker produces separate tokens: `#file:a.lua #file:b.lua`.

With [folke/snacks.nvim](https://github.com/folke/snacks.nvim), the picker is its fuzzy picker (multi-select). Without it: built-in `vim.ui.select` — single-select, filtered only as far as your provider allows. Fallback files under cwd: `git ls-files` (tracked + untracked, honoring `.gitignore`) in a worktree, else `rg`/`fd` if available, else glob excluding hidden paths. Neither picker lists folders — type folder paths manually for `@<folder>`.

Picker paths with spaces are inserted `\ `-escaped (`#file:my\ file.lua`), decoded on resolve; type manual paths the same way.

## Templates

Templates are reusable prompts with pre-configured context variables. Each has `name` and `content`; optional `description` shows next to the name in the picker.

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

Safe defaults; override via `require("briefing").setup({ ... })`:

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

- `window.position = "smart"` (default): smaller cursor-side window for positional contexts (visual selection, fugitive/codediff buffers), centred otherwise; `"center"`/`"cursor"` force one mode. `width_positional`/`height_positional`/`border_positional` size the positional window.
- `window.config`: called with `win_config` just before opening — mutate to override. `window.wo`/`window.bo`: buffer/window-local overrides. `window.footer`: keymap-hint footer.
- Keymaps: set an entry to `false` to disable, or use a custom function instead of a built-in action.

## Adapters

Adapters deliver the resolved prompt. Tokens — including `@path` — always resolve inline as text, except on the sidekick path (below), where `#buffer`, `#buffers`, `#file:` become `@refs` for opencode when `sidekick.tool = "opencode"`.

### `terminal` (default)

For agents in a plain terminal with no editor integration. On `<C-s>` it bracketed-pastes the prompt into the agent's input (one paste, not line-by-line submits), then Enter unless `submit = false`. `pane` targets a tmux pane directly, ahead of all transports. Transports, in order:

1. **In-Neovim terminal job** — `:terminal`/`snacks.terminal`/toggleterm buffer. With `command`, the job whose buffer-name segment after the final `:` is the command name (optional args) wins (e.g. `term://…:opencode`); without, any single job qualifies. Multiple matches error, never guess. A job that no longer accepts input falls through.
2. **tmux pane list** — every pane except Neovim's own (any window/session, also when Neovim runs outside tmux), listed by id, `session:window`, path, command, title; you pick. Never guesses the agent pane, so `node …/cli.js` and wrapper launches like `mise exec opencode` need no special handling. Cancel keeps the draft open. Sent via `tmux paste-buffer -p` (bracketed paste if the TUI requested it).
3. **Spawn** — no matching job, tmux unavailable/empty, and `command` set: agent opens in a new split; prompt pasted after `spawn_delay` ms (default 1000) for its TUI to start.

```lua
require("briefing").setup({
  adapter = {
    name = "terminal", -- default; or "callback", "sidekick", or a custom { send = ... } table
    terminal = {
      command = "opencode", -- or "claude", "codex", { "opencode", "--model", "…" }
      -- pane = "%3",        -- optional: explicit tmux pane, skips the pane list
      submit = true,         -- default; false stages the prompt without submitting
    },
  },
})
```

### `callback`

Resolves tokens to plain text and passes it to your callback; no callback → copies to clipboard (`+` register; clipboard managers may sync it elsewhere). One callback covers the remaining raw-terminal setups:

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

Send through [sidekick.nvim](https://github.com/folke/sidekick.nvim) if you already use it to host agents. With `tool = "opencode"`, `#buffer`, `#buffers`, and `#file:<path>` become `@<relative-path>` refs for opencode to resolve itself; with any other tool (or `tool = nil` = active session), briefing resolves tokens inline first. A pinned tool reuses a running local session if one exists, else creates one.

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

Set `adapter.name` to a table with `send` to deliver the prompt yourself; unknown name or table without `send` falls back to `callback` with an error notification.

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

`:checkhealth briefing` reports Neovim version, snacks.nvim (picker), the configured adapter (tmux for the terminal pane list, sidekick.nvim for the sidekick adapter), and git (`#diff`).

```bash
just test   # headless specs (single plain script, no dependencies)
just check  # format check (stylua), lint (luacheck), tests
just types  # EmmyLua type-check
```

MIT — see [LICENSE](LICENSE).
