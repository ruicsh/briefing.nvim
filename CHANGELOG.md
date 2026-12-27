# Changelog

## [1.0.0](https://github.com/ruicsh/briefing.nvim/compare/v0.1.0...v1.0.0) (2026-12-27)


### ⚠ BREAKING CHANGES

* **adapter:** tmux sends now always open the pane picker; set adapter.terminal.pane to target a pane directly
* **adapter:** adapter.name defaults to "terminal" instead of "sidekick"; set adapter.name = "sidekick" for the previous behaviour

### Features

* #file:&lt;tab&gt; opens picker ([e63d046](https://github.com/ruicsh/briefing.nvim/commit/e63d046d8054b89cd52b23ad853405120d91d767))
* #selection feature ([b012ca0](https://github.com/ruicsh/briefing.nvim/commit/b012ca0813003ef64fff60ef62a6324d7df9f50a))
* accept a table of modes on keymaps ([45e28f9](https://github.com/ruicsh/briefing.nvim/commit/45e28f90bdfeacb65cc25f3d36d78caeec162361))
* **adapter:** discover tmux agent panes by process tree ([f70f3a9](https://github.com/ruicsh/briefing.nvim/commit/f70f3a9b352a20a276026ec1b460b63c27041b14))
* **adapter:** make terminal the default adapter ([eebf624](https://github.com/ruicsh/briefing.nvim/commit/eebf624e25e663f2ae23a33b53438d444e38cb95))
* add #buffers context variable ([c18c4fc](https://github.com/ruicsh/briefing.nvim/commit/c18c4fc0651aa19fddadf60ec269c51424882a2a))
* add #diff:buffer, remove #buffer:diff ([dc9a617](https://github.com/ruicsh/briefing.nvim/commit/dc9a617fabd21b04ad02cf1d4c60660eef4e31f5))
* add diff:hunk token ([2503d55](https://github.com/ruicsh/briefing.nvim/commit/2503d55dbd10bd8a3631bd3b1c34e4e24fe75ec2))
* add fugitive integration for #diff:* ([a509d20](https://github.com/ruicsh/briefing.nvim/commit/a509d207e3650081810bb9aee0ef9f5737e200e1))
* basic workflow, send text to agent ([b90f6da](https://github.com/ruicsh/briefing.nvim/commit/b90f6da36c079271b6256caf55cc4a3e2cbb8c7f))
* config for sidekick adapter ([c2c41ca](https://github.com/ruicsh/briefing.nvim/commit/c2c41ca87d6dc9b685b34785605628452ab72962))
* context variables (buffer, diagnostic, diff, file, qf, selection) ([39768c4](https://github.com/ruicsh/briefing.nvim/commit/39768c435013e0674fbbcd3e80ecfaf0e44e2d21))
* initial commit, readme.md ([fd08a77](https://github.com/ruicsh/briefing.nvim/commit/fd08a77f6088ba43beb70e41dd12d669796d0976))
* inline window for positional prompts ([dc15ca7](https://github.com/ruicsh/briefing.nvim/commit/dc15ca7258f279d0e858daafebc2294741b2d4c0))
* integration with blink ([956f1df](https://github.com/ruicsh/briefing.nvim/commit/956f1df073422e2c81737fb74c4038f616e4a05f))
* open file picker to #buffer:&lt;tab&gt; ([89d4c59](https://github.com/ruicsh/briefing.nvim/commit/89d4c59c8ed901105c90f87026aa92003d70236c))
* **picker:** add &lt;Tab&gt; autocomplete for # context tokens ([50d2e42](https://github.com/ruicsh/briefing.nvim/commit/50d2e42ed2162f6ed69d6c14a557b8171449bbf2))
* **picker:** add vim.ui.select fallback without snacks ([fb1a427](https://github.com/ruicsh/briefing.nvim/commit/fb1a427d263303ca9935307b100040c07c4ea4ac))
* show keymaps help on footer ([33320d8](https://github.com/ruicsh/briefing.nvim/commit/33320d8d56698d78e77553cf7d2c91bc276cd6be))
* **ui:** change reset keymap from &lt;c-x&gt; to &lt;c-c&gt; ([c377752](https://github.com/ruicsh/briefing.nvim/commit/c3777521221fb17444e768d21b376ac47dc57757))
* window and keymaps configuration ([6f093a0](https://github.com/ruicsh/briefing.nvim/commit/6f093a0f474abeb537cf21814e2f953884a400d7))


### Bug Fixes

* add shared dlog helper ([e3e14d0](https://github.com/ruicsh/briefing.nvim/commit/e3e14d0b15918e79ee8c272e43e18cd2c09360de))
* address review findings and implement documented features ([a882833](https://github.com/ruicsh/briefing.nvim/commit/a88283328d3ce9193504729eab4bf04e39060b8e))
* **context:** parse Windows paths in #file: and [@path](https://github.com/path) tokens ([c0ada03](https://github.com/ruicsh/briefing.nvim/commit/c0ada03d3701f779bf15919f4629844762441b1e))
* don't send empty prompts ([47014d0](https://github.com/ruicsh/briefing.nvim/commit/47014d04d828c6cfc5bf8541c71264bf8ac0e357))
* **file:** treat Windows drive-letter and UNC paths as absolute ([70bfecc](https://github.com/ruicsh/briefing.nvim/commit/70bfecc452e2b4856d73559fb583fd854f4ad06e))
* handle quiting the picker ([a7a120f](https://github.com/ruicsh/briefing.nvim/commit/a7a120f531cac914a71d7beeb78791de793b113d))
* remove blink integration ([4a4dadf](https://github.com/ruicsh/briefing.nvim/commit/4a4dadf5bf6f80fad6b94c807595f7409c315d53))
* **sidekick:** keep briefing open until picker resolves ([869ea72](https://github.com/ruicsh/briefing.nvim/commit/869ea72f87494fc8671de3fd42aef41c3761a226))
* use different keymap to open picker ([397ff34](https://github.com/ruicsh/briefing.nvim/commit/397ff34a5f70f92b20f9a3189fba5171547e57d9))


### Code Refactoring

* **adapter:** list tmux panes instead of discovering agents ([4452386](https://github.com/ruicsh/briefing.nvim/commit/4452386f248a4f091960f25e856ccfb581693a9e))

## Changelog
