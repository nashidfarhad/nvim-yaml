# nvim-yaml — plan

A lightweight, general-purpose Lua plugin for Neovim (0.11+, developed on 0.12) that makes YAML easier to **read**, **navigate** and **edit**. Its core understands YAML structure through the Tree-sitter `yaml` parser. It leaves validation and completion to `yaml-language-server` (yamlls) and works alongside it instead of copying it.

## Decisions

| Topic | Decision |
|---|---|
| Name | **nvim-yaml**. Lua namespace `nvim-yaml` (`require("nvim-yaml")`), `:checkhealth nvim-yaml`, `:help nvim-yaml`. User commands use the `:Yaml*` prefix. |
| `yq` | **Optional.** Only the features listed in [Dependencies](#dependencies) use it. Each is labelled in the README and `:help`, checked by `:checkhealth`, and fails with a clear message if `yq` is missing (see [yq rules](#yq-rules)). |
| Scope | **General-purpose YAML.** Nothing specific to Kubernetes, Helm, CI or any other format in v1. Users can add format-specific behaviour through small hooks (e.g. `docs.label`). |
| Keymaps | **On by default, buffer-local, overridable.** Command shortcuts are grouped under `<leader>y`, and motions and text objects avoid built-in Neovim mappings. Set any mapping to `false` to remove it, or `keymaps = false` to remove them all. See [Default keymaps](#default-keymaps). |
| Tests | **mini.test** (from mini.nvim). Each test runs in a separate child Neovim, and screenshot tests check the winbar and virtual text. See [Testing strategy](#testing-strategy). |

## Goals and non-goals

**Goals**
- Always know where you are: the full key path at the cursor, plus which document you're in when a file has several.
- Move and select by YAML structure (keys, values, blocks, list items), not by lines.
- Make structural edits that keep indentation correct: move or sort blocks, reindent on paste, add nested paths.
- Catch common YAML mistakes as you type, without needing an LSP.
- Stay light: load only for `yaml` buffers, do nothing expensive while the cursor moves, and need nothing besides the Tree-sitter parser.

**Non-goals**
- Writing a YAML parser. The plugin uses Tree-sitter and, where it truly needs one, `yq`.
- Replacing yamlls for schema validation, completion or hover.
- Special support for particular formats (Kubernetes, Helm, docker-compose, GitHub Actions) in v1.

## Prior art (and how this differs)

| Plugin | What it does | Gap this plugin fills |
|---|---|---|
| `cuducos/yaml.nvim` | Shows the path, Telescope picker of paths | No editing, text objects, anchors or lints |
| `someone-stole-my-name/yaml-companion.nvim` | Picks the yamlls schema | Schema only; repo is mostly inactive |
| `nvim-treesitter-textobjects` | Generic text objects | No YAML-aware key/value/item objects |

The name is close to `cuducos/yaml.nvim`, so the README will say clearly how the two differ.

## Dependencies

| Needs | Features |
|---|---|
| **Tree-sitter `yaml` parser** (required) | Everything below that isn't listed in another row |
| **yamlls** (optional) | `:YamlSchema` picker, schema name in the statusline |
| **`yq` v4, mikefarah's Go version** (optional) | `:YamlQuery`, `:YamlResolved` (expanded aliases and `<<` merges), `:YamlToJson!` (exact conversion) |
| **Telescope** (optional) | Nicer pickers. Without it, `vim.ui.select` is used |
| **lualine / nvim-ufo** (optional) | Statusline component / fold provider. Without them, winbar / `foldexpr` |

### yq rules
1. **Only the three commands above use `yq`.** Nothing that runs automatically (winbar, diagnostics, motions, edits) ever calls it, so not having it costs nothing.
2. **Same behaviour without it, with one exception.** `:YamlToJson` (without `!`) uses the built-in Tree-sitter converter. It handles every common case and documents its limits (it doesn't expand merge keys and keeps tags as strings).
3. **Clear failure.** Running a `yq` command without `yq` shows one error that names the command and how to install it: `nvim-yaml: :YamlQuery needs yq v4 (https://github.com/mikefarah/yq). Install: brew install yq`. No stack trace.
4. **The right yq.** `:checkhealth nvim-yaml` runs `yq --version`. It reports OK for v4 or later from mikefarah, warns about the Python `yq` (a different tool that takes different options), and lists which commands are available.
5. **Labelled in the docs.** In the README feature list and in `:help nvim-yaml`, every `yq` feature carries a **[yq]** tag, and each has a "Without yq" note.
6. **Always async.** It runs through `vim.system()` with a timeout (5 s by default, configurable), so it never blocks the editor.

## Features

### 1. Viewing and orientation
- **Path at cursor**: `spec.template.spec.containers[0].image`, shown in the winbar or as a lualine component.
  - Formats: `dot` (default), `jq` (`.spec.containers[0]`), `bracket` (`["spec"]["containers"][0]`). Keys that contain dots or spaces are quoted.
  - `:YamlYankPath [format]` copies the path to the `+` register.
- **Multi-document awareness**: `---` separators.
  - `]]` / `[[` jump to the next or previous document.
  - The winbar shows `doc 3/7`.
  - `docs.label = function(doc) ... end` lets users show a custom label for each document. The README gives a Kubernetes `kind/name` example, but the plugin doesn't ship it.
  - `:YamlDocs` opens a picker of the documents in the file.
- **Path picker**: `:YamlPaths` lists every leaf path with a value preview, `spec.replicas = 3`, for fuzzy jump-to.
- **Folding**: one fold per key or list item that spans several lines, covering the lines under it so the `key:` line stays visible. A `- key:` item and its first key share one fold. Use them in three ways:
  - `folds.enabled = true` sets 'foldexpr' in YAML windows. It's off by default so an existing setup such as nvim-ufo stays in charge.
  - nvim-ufo: return `require("nvim-yaml.integrations.ufo").provider` from `provider_selector` for `yaml`.
  - `:YamlFoldLevel N` folds everything deeper than N levels of keys. It uses ufo's `closeFoldsWith` when ufo is attached, and otherwise turns on these folds for the window.
- **Peek**: `:YamlPeek <path>` (`<leader>yk` starts it on the command line, with path completion) shows the key or item at a path in the current document in a float, without moving the cursor. Long values are cut at 40 lines.

### 2. Navigation (motions)
All motions take a count, are added to the jumplist, and work in Visual and Operator-pending mode. Keys are listed in [Default keymaps](#default-keymaps). When there's nowhere to go, the cursor stays put.
- next / previous sibling key. Going back first goes to the start of the current key, like `b`. In a list, the siblings are those of the key that owns the list.
- parent key: one level up. For `q` in `- q: 1` that's the list's key, not its own dash. First child key: one level down.
- next / previous list item in the same sequence (block or flow)
- next / previous document

### 3. Text objects
| Object | Selects |
|---|---|
| `ik` / `ak` | key (`ak` includes the `:`) |
| `iv` / `av` | value. `iv` is inside quotes; `av` adds the quotes, anchor/tag and the space after `:`. For a block below its key (children, or a `\|` scalar's lines) both select those lines; `av` on a block scalar adds its `\|` indicator |
| `iy` / `ay` | the whole key–value pair; `ay` adds the comment lines above it, or the `, ` next to it in flow style |
| `ii` / `ai` | sequence item: `ii` is its value; `ai` includes the `- ` marker, or the `, ` next to it in flow style |
| `im` / `am` | the enclosing mapping or sequence; `am` adds the key line that owns it, or the brackets in flow style. A count goes up that many levels |

Block structures that fill whole lines are selected linewise; anything sharing a line (like `q: 2` in `- q: 2`) is charwise. With no match, a pending operator is cancelled and Visual mode is kept.

Examples: `day` deletes a key with everything under it, `civ` changes a quoted string's contents, `dai` removes a list item (also from `[a, b, c]`, keeping the commas right).

### 4. Editing helpers
- **Smart newline** (`o`, and `<CR>` in Insert mode):
  - after `- item`, starts the next line with `- `
  - after `- key: value`, lines up with `key` (another key of the same item)
  - after `key:` with no value, or with only `|`/`>`, an anchor or a tag, indents one level
  - an empty `- ` followed by `<CR>` removes the marker and dedents to the list's owner, like Markdown list continuation
  - mid-line `<CR>`, comments and block-scalar text behave as usual. `<CR>` works alongside nvim-cmp, which wraps it and still confirms when its menu is open.
  - While these keys are on, `<:>` is removed from 'indentkeys' in YAML buffers (and restored on detach). Vim's own YAML indent re-indents a line when `:` is typed, which would undo the smart indent after `key: &anchor`.
- **Reindent on paste**: in YAML buffers, `]p` / `[p` re-base a linewise register's indentation to the YAML level, keeping relative indentation and turning tabs into spaces. `]p` goes one level in under `key:`, lines up with `key` under `- key: value` (or with the dash if the paste is a list item), and otherwise matches the current line. `[p` matches the current line. Charwise registers paste as usual. This is the same idea as the built-in `]p`, made aware of YAML structure.
- **Move pair/item**: swaps the current key (with everything under it and the comment lines directly above) or list item with its next or previous sibling, re-indenting it to the slot it lands in. A lone key on a `- key:` line moves its whole item. Flow elements (`[a, b]`) swap in place. One undo step; takes a count.
- **Sort keys**: `:YamlSort` sorts the mapping the cursor is in (the keys next to the cursor's key), a `:range`, or a Visual selection (`<leader>yS`). `:YamlSort!` also sorts the mappings nested under the sorted keys. `<<` merge keys stay first; the sort is stable. Comment lines directly above a key move with it; blank lines and detached comments stay where they are. Works in block and flow mappings and in `- key:` items. One undo step; undone automatically if an alias would end up before its anchor (or point at a different definition), or on a new parse error.
- **Set by path**: `:YamlSet a.b[0].c value` sets the value at a path in the document under the cursor, replacing it (including a block below the key) if it exists. Missing keys are added at the end of their mapping at the right indentation, and a missing list index can only be the next one (append). The value is written as typed. Paths can't go through scalars or flow-style collections, and each refusal says why. Completes existing paths.
- **Toggles** (on the node at the cursor). Each one keeps the data the same, is one undo step, and is undone automatically if it would cause a parse error:
  - flow ↔ block style: `{a: 1, b: [x]}` ↔ a block mapping/list, for the value at the cursor or the collection the cursor is in. Keeps anchors and tags; quotes plain values that flow style can't hold. Refuses when comments or block scalars would be lost, and for a flow collection inside another flow collection.
  - quote cycling: plain → `"double"` → `'single'` → plain, escaping safely. Skips single quotes for control characters, and skips plain when unquoting would turn a string into a number, bool, null or date (e.g. `'8080'`, `"no"`).
  - multiline string style: quoted/plain → `|` → `>` → quoted/plain, choosing `-`/`+` chomping from the trailing newlines. A trailing comment moves to the block header and back. Refuses keys, flow style, and values whose first line starts with a space.
- **Convert**:
  - `:[range]YamlToJson` (`<leader>yj`) shows the buffer (or range) as JSON in a scratch split, using the built-in converter. It follows the YAML 1.2 core schema, expands aliases and `<<` merges, and honours `!!str`, `!!int`, `!!float`, `!!bool` and `!!null`. `.inf`/`.nan` become strings because JSON has no form for them. Several documents become several JSON values, one after another.
  - `:YamlToJson!` **[yq]** does the same through `yq -o=json`.
  - `:[range]JsonToYaml` replaces JSON in the buffer (or range) with block-style YAML, keeping a range's indentation. It uses an order-preserving JSON parser, so key order and number text (`1.50`) survive. Strings that would change type, and keys too (`"on"`, `"8080"`), are quoted; multi-line strings become `|` blocks; several JSON values become `---` documents. Errors give the line and column.

### 5. Anchors, aliases and merge keys
- An alias refers to the closest anchor with its name before it in the same document (anchors can be redefined).
- `:YamlAnchor` (`<leader>ya`) jumps from `*alias` to its `&anchor` (the alias under the cursor, else the first on the line). `:YamlAliases` (`<leader>yA`) lists the anchor's aliases in the quickfix list, from the anchor or any of its aliases.
- Virtual text after each alias shows a short preview of the value it refers to: `*defaults → {cpu: 100m, mem: 1Gi}`, or `*x → no anchor`. Updated 100 ms after edits; `anchors.virtual_text = false` turns it off.
- `:YamlRenameAnchor [name]` renames an anchor and the aliases that refer to that definition, in one undo step. It prompts when no name is given, rejects invalid names, and refuses when the new name would change what any alias refers to.
- `:YamlResolved` **[yq]** opens a read-only scratch buffer with merges and aliases expanded (`yq eval 'explode(.)'`). *Without yq:* use the jump, the virtual-text preview, or `:YamlToJson`, which also expands them.
- Diagnostics: undefined aliases, unused anchors, duplicate anchor names.

### 6. Diagnostics (built-in, LSP-free)
These run when a YAML buffer opens and 200 ms after edits (on `TextChanged` / `InsertLeave`), and appear in their own `vim.diagnostic` namespace with source `nvim-yaml` and the rule name as the code. Each rule can be turned off or given another severity (`diagnostics.rules.<name> = false | "error" | "warn" | "info" | "hint"`). `:YamlLint` runs them now and fills the location list. Files over `max_filesize` are skipped.

| Rule | Default | Flags |
|---|---|---|
| `syntax` | error | Tree-sitter parse errors and missing tokens |
| `duplicate_keys` | error | the same key twice in one mapping (block or flow); `<<` is allowed |
| `tabs` | error | tabs in indentation (not in block-scalar text) |
| `indentation` | warn | a nested mapping indented by a different step than most of the file; lists under a key may use 0 or that step |
| `norway` | warn | plain values YAML 1.1 reads as booleans: `y n yes no on off` in any case. Keys (`on:`) and tagged values (`!!str no`) are left alone |
| `numbers` | warn | `3.10` (is 3.1), `0755` (octal in 1.1, decimal in 1.2), `0899` (leading zero), `1e3` (a number in 1.2), `1:30` (base 60 in 1.1) |
| `colon_space` | warn | a list item like `- image:nginx`, one string that looks like a key missing its space. URLs, `C:\` paths and times aren't flagged |
| `undefined_alias` | error | `*x` with no `&x` before it in its document |
| `duplicate_anchor` | warn | `&x` defined twice in one document |
| `unused_anchor` | hint | `&x` that no alias uses |
| `trailing_space` | hint | trailing spaces or tabs (not in block-scalar text, where they're content) |
| `final_newline` | hint | no newline at the end of the file, only when Neovim won't add one on write (`noeol` + `nofixeol`) |

When yamlls is attached, `syntax`, `duplicate_keys`, `tabs` and `undefined_alias` are left to it (`diagnostics.defer_to_yamlls`), and the checks re-run when it attaches or detaches.

**Speed:** a single Tree-sitter query collects every node the rules need, and plain values are read straight from the line table. A full lint of a 10k-line file takes about 35–40 ms.

### 7. Schema helper (yamlls)
- `:YamlSchema` (`<leader>ys`) opens a picker built from yamlls's schema list (`yaml/get/all/jsonSchemas`: its SchemaStore catalogue and configured schemas), plus `schema.schemas` from setup(). Your own schemas come first, then the rest sorted by name; `●` marks the schema in use. The choice is sent to yamlls as settings for this file through `workspace/didChangeConfiguration`. This lasts for the session; switching schemas moves the file, and `(no override)` removes it.
- `:YamlSchema!` writes the choice into the file instead, as `# yaml-language-server: $schema=<url>` on the first line (or replaces or removes an existing modeline). This works without yamlls, from `schema.schemas`.
- The lualine component `require("nvim-yaml.integrations.lualine").schema` shows the schema yamlls uses (`yaml/get/jsonSchema`), named from the schema or from its URL's file name. It updates when yamlls attaches, on `BufEnter` and `BufWritePost`, and after a change.
- *Without yamlls:* `:YamlSchema` says yamlls isn't attached and suggests `:YamlSchema!`; nothing else changes.

### 8. Query **[yq]**
- `:[range]YamlQuery <expr>` runs `yq eval <expr>` on the buffer (or range, de-indented first) and shows the result in a scratch split. `:YamlQuery!` replaces the buffer or range with the result.
- The last 50 expressions are remembered: they complete after `:YamlQuery `, and `:YamlQuery` with no expression prompts starting from the last one.
- yq errors are shown as one message: `:YamlQuery: yq failed: …`.
- *Without yq:* not available. Use `:YamlPaths` / `:YamlPeek` to find values.

### Later (not in v1)
- Outline side panel (`:YamlOutline`)
- Highlighting the current block
- Format-specific presets (Kubernetes labels, Helm template handling), shipped as optional recipes

## Default keymaps

All mappings are buffer-local to `yaml` buffers. They're set in `after/ftplugin/yaml.lua` and can be overridden or removed. Motions and text objects avoid built-in Neovim mappings. The deliberate exceptions are `o`, Insert-mode `<CR>` and `]p` / `[p`: YAML-aware versions of the same ideas. Command shortcuts all sit under `<leader>y` (`<Space>y` when the leader is Space). If which-key is installed, the group is registered as "YAML".

| Default | Action | Why this key |
|---|---|---|
| `]k` / `[k` | next / previous sibling key | free in core |
| `[u` / `]u` | parent key / first child | "up" / "under"; `]c` is the built-in diff motion |
| `]-` / `[-` | next / previous list item | the `- ` marker; `]i` / `[i` are built in |
| `]]` / `[[` | next / previous document | sections; `]d` / `[d` are diagnostics in 0.10+ |
| `o`, `<CR>` (Insert) | smart newline | improves on the built-in |
| `]p` / `[p` | structural reindent-paste | improves on the built-in |
| `<M-j>` / `<M-k>` | move pair/item down / up | buffer-local, so it beats any global move-line maps |
| `<leader>yp` | yank path | all shortcuts grouped under `<leader>y` |
| `<leader>yf` | path picker (`:YamlPaths`) | "find" |
| `<leader>yd` | document picker (`:YamlDocs`) | |
| `<leader>ys` | schema picker (`:YamlSchema`) | |
| `<leader>yt` | flow ↔ block toggle | |
| `<leader>yq` | cycle quote style | |
| `<leader>ym` | cycle multiline string style | |
| `<leader>ya` / `<leader>yA` | alias → anchor / anchor's aliases | leaves `gd` / `gr` to the LSP |
| `<leader>yS` | sort current mapping (`:YamlSort`) | |
| `<leader>yj` | to JSON (`:YamlToJson`) | |
| `<leader>yk` | peek value at path (`:YamlPeek`) | |
| `ik ak iv av iy ay ii ai im am` | text objects | `ib` / `is` are built in, so they're not used |

The prefix is configurable with `keymaps.prefix = "<leader>y"`. Changing it moves every shortcut in this group at once.

## Architecture

```
nvim-yaml/
├── plugin/nvim-yaml.lua      -- user commands only; no heavy requires
├── after/ftplugin/yaml.lua   -- buffer-local attach: keymaps, winbar, diagnostics. In after/ so it runs
│                                after $VIMRUNTIME/ftplugin/yaml.vim and can append to b:undo_ftplugin
├── lua/nvim-yaml/
│   ├── init.lua              -- setup(opts), attach(bufnr), public API
│   ├── config.lua            -- defaults + validation (vim.validate)
│   ├── ts.lua                -- Tree-sitter core: node at cursor, key/value/pair nodes,
│   │                            parent walk, sibling iteration, document root
│   ├── path.lua              -- node → path segments; segments ↔ string (dot/jq/bracket);
│   │                            path string → node lookup
│   ├── cache.lua             -- per-buffer cache keyed on b:changedtick
│   ├── docs.lua              -- multi-document index, label hook
│   ├── motions.lua
│   ├── textobjects.lua
│   ├── keymaps.lua           -- defaults table, merge with user opts, apply/remove
│   ├── edit/
│   │   ├── newline.lua
│   │   ├── reindent.lua
│   │   ├── move.lua
│   │   ├── sort.lua
│   │   ├── set.lua
│   │   └── toggle.lua        -- flow/block, quotes, multiline styles
│   ├── anchors.lua
│   ├── diagnostics/
│   │   ├── init.lua          -- runner, debounce, namespace
│   │   └── rules/*.lua       -- one file per rule, same interface
│   ├── schema.lua            -- yamlls interaction
│   ├── convert.lua           -- yaml↔json (Tree-sitter path + yq path)
│   ├── yq.lua                -- detection, version check, async runner, error messages
│   ├── query.lua             -- :YamlQuery, built on yq.lua
│   ├── ui/
│   │   ├── winbar.lua
│   │   ├── float.lua
│   │   └── picker.lua        -- telescope adapter + vim.ui.select fallback
│   ├── integrations/
│   │   ├── lualine.lua       -- require("nvim-yaml.integrations.lualine").path / .schema
│   │   └── ufo.lua
│   └── health.lua            -- parser, yamlls, yq (version + command list), integrations
├── doc/nvim-yaml.txt         -- :help nvim-yaml, with a "Dependencies" section
├── scripts/
│   └── minimal_init.lua      -- puts the plugin + deps/ on runtimepath, sets up mini.test
├── deps/                     -- (gitignored) mini.nvim, yaml parser, and Telescope + plenary for the
│                                picker test; pinned versions cloned by `make deps`
├── Makefile                  -- make deps | test | test_file FILE=… | lint
└── tests/
    ├── fixtures/*.yaml
    ├── helpers.lua           -- child Neovim setup, load fixture, set cursor, read buffer
    ├── bin/                  -- yq stubs (mikefarah v4, old v3, Python yq, unknown) for tests/test_yq.lua
    ├── screenshots/          -- reference screenshots (committed)
    └── test_*.lua            -- mini.test sets, one per module
```

**Key design rules**
- **`ts.lua` and `path.lua` are the base layer.** Every other feature calls them, so they get the most tests. The `yaml` Tree-sitter grammar's node types to build on are `stream`, `document`, `block_mapping`, `block_mapping_pair` (fields `key`/`value`), `flow_mapping`, `flow_pair`, `block_sequence`, `block_sequence_item`, `flow_sequence`, `anchor`, `alias`, `tag`, and `plain_scalar` / `double_quote_scalar` / `single_quote_scalar` / `block_scalar`.
- **Cheap on the cursor path.** The path and winbar update on `CursorMoved`. Results are cached by `(bufnr, changedtick, node id)` and recomputed only when the cursor's node changes. Whole-file work (path index, lints) is debounced and skipped for files over a configurable size.
- **Load lazily.** `plugin/` only defines commands. Modules are required the first time a feature is used, so opening a YAML file costs only the ftplugin, `keymaps` and `winbar`.
- **One place for `yq`.** All `yq` calls go through `yq.lua`, so detection, version checks, timeouts and the missing-`yq` message are the same everywhere.

## Configuration sketch

```lua
-- lua/plugins/nvim-yaml.lua
return {
  dir = "/path/to/nvim-yaml", -- local dev; "nashidfarhad/nvim-yaml" from GitHub
  ft = "yaml",
  dependencies = { "nvim-treesitter/nvim-treesitter" },
  opts = {
    path = { format = "dot", winbar = true },
    docs = { label = nil }, -- function(doc) return "..." end
    diagnostics = {
      enabled = true,
      rules = { norway = true, numbers = "error", trailing_space = false }, -- any rule: true/false/severity
      defer_to_yamlls = true,
    },
    schema = { schemas = { { name = "My service", uri = "https://example.com/schema.json" } } },
    anchors = { virtual_text = true },
    yq = { cmd = "yq", timeout_ms = 5000 },
    folds = { enabled = false }, -- true: fold YAML windows by key/item
    max_filesize = 1024 * 1024, -- bytes; diagnostics and alias previews off above this
    keymaps = {
      prefix = "<leader>y", -- prefix for the command shortcuts
      -- defaults are on; override a key, or set it to false to remove it
      -- move_down = "<C-j>",
      -- paste_after = false,
    },
    -- keymaps = false, -- remove all default mappings
  },
}
```

```lua
-- lualine
sections = { lualine_c = { "filename", require("nvim-yaml.integrations.lualine").path } }
```

**Prerequisite in the user's config:** yamlls installed and enabled (for example through mason-lspconfig's `ensure_installed`, or `vim.lsp.enable("yamlls")`) with the SchemaStore catalogue enabled. Also make sure `yaml` is in nvim-treesitter's `ensure_installed`. To use the `yq` features: `brew install yq`.

## Milestones

**Status (2026-11-27):** M0–M7 are done. `make test` runs the full suite; `make test_tools` checks `:YamlSchema` and the yq commands against real yaml-language-server 2.0.0 and yq v4.54.2. M8 is part done: the README GIFs (`make demo`), `CHANGELOG.md` and the v0.1.0 release notes (`.github/release-notes/v0.1.0.md`) are written. What's left needs the GitHub repository: the first push, CI on GitHub (which also gives the first run on Neovim 0.11), replacing `OWNER` in the changelog link, release notes and README install snippet, the `v0.1.0` tag and release, and a clean lazy.nvim install check. A path lookup takes about 0.013 ms and the leaf index builds in about 47 ms on a 10k-line file.

| # | Milestone | Scope | Done when |
|---|---|---|---|
| 0 ✅ | **Scaffold** | Repo layout, `setup()`, config validation, `keymaps.lua`, `yq.lua` detection, `:checkhealth nvim-yaml`, mini.test harness (`scripts/minimal_init.lua`, `tests/helpers.lua`, Makefile), stylua config, lazy.nvim `dir=` dev loop | `make test` passes a smoke test in a child Neovim; health check reports the parser, yamlls and yq correctly |
| 1 ✅ | **Core + orientation (MVP)** | `ts.lua`, `path.lua`, cache, winbar/lualine path, `:YamlYankPath`, multi-doc index + `]]`/`[[`, `:YamlPaths` picker | Path is correct for every node in all fixtures; no visible lag on a 5k-line file |
| 2 ✅ | **Motions + text objects** | §2, §3 | Each object/motion has tests covering nested maps, sequences of maps, flow style, comments |
| 3 ✅ | **Editing helpers** | Smart newline, reindent-paste, move, `:YamlSet`, toggles | Round-trips: toggle twice gives the original text; move preserves comments |
| 4 ✅ | **Sort + anchors** | `:YamlSort`, anchors/aliases navigation, rename, virtual text | Sort keeps comments attached; never moves an alias above its anchor |
| 5 ✅ | **Diagnostics + schema** | Rule runner, rules in §6, `:YamlSchema`, schema statusline | No duplicates when yamlls is attached; each rule has positive and negative fixtures |
| 6 ✅ | **yq features + extras** | `:YamlQuery`, `:YamlResolved`, `:YamlToJson!`, `:YamlPeek`, folding + ufo | Each yq command works with `yq` and shows the clear error without it (both tested) |
| 7 ✅ | **Polish** | `doc/nvim-yaml.txt` (`:help nvim-yaml`) covering every command, keymap and option, with a Dependencies section and **[yq]** tags. README with a feature/dependency table and GIFs. CI workflow (GitHub Actions: stylua check + `make test` on Neovim stable and nightly, with and without `yq`). A manual pass with the real yaml-language-server and yq, which the tests only fake | `:help nvim-yaml` lists everything the plugin adds; the CI workflow passes locally; `:YamlSchema` and the yq commands work against the real tools |
| 8 | **Release** | ✅ README GIFs (`demo/*.tape`, recorded with `vhs` by `make demo`). ✅ `CHANGELOG.md`. ✅ Release notes draft. Still to do: GitHub repository and first push, CI green on GitHub, `OWNER` replaced with the real owner, tag `v0.1.0` and the GitHub release (`gh release create v0.1.0 -F .github/release-notes/v0.1.0.md`), README install snippet points at `<owner>/nvim-yaml` | Installs from GitHub with lazy.nvim in a clean config, and `:checkhealth nvim-yaml` is OK |

Milestones 1–3 give most of the day-to-day value. If time runs short, release after M3. M8 needs your decisions on where the repository lives (owner, name, visibility) before anything is pushed.

## Testing strategy

**Framework: [mini.test](https://github.com/echasnovski/mini.nvim/blob/main/readmes/mini-test.md).**
- **Isolation.** Each test set starts a clean child Neovim (`MiniTest.new_child_neovim()`) with `scripts/minimal_init.lua`. Your own config never leaks in, and a crash in one test can't affect another.
- **Real input.** Tests drive the child with `child.type_keys()` and read state back with `child.lua_get()` and `child.api`. Text objects, motions and smart newline are tested by typing real keys, not by calling functions directly.
- **Screenshots.** `child.get_screenshot()` with `MiniTest.expect.reference_screenshot()` checks the winbar, virtual text and floats. Reference screenshots live in `tests/screenshots/`. Delete one to regenerate it.
- **Parametrised cases.** `MiniTest.new_set({ parametrize = { ... } })` runs one test against many fixture/cursor/expected rows. This suits the path and text-object tables.
- **Running.**
  - `make deps` clones mini.nvim and installs the `yaml` Tree-sitter parser into `deps/`. Neovim doesn't bundle the yaml parser, so CI needs this step too.
  - `make test` runs `nvim --headless --noplugin -u scripts/minimal_init.lua -c "lua MiniTest.run()"`.
  - `make test_file FILE=tests/test_path.lua` runs one file.
  - Inside Neovim, `:lua MiniTest.run_file()` runs the current test file and shows the results.

**What's tested**
- **Unit**: `path.lua` string format and parse round-trips; `ts.lua` lookups against fixtures. Each case loads a fixture into the child, puts the cursor at a recorded position, and asserts on the result.
- **Behavioural**: text objects and edits are typed in the child with `child.type_keys()`, and the buffer is compared with an expected fixture.
- **UI**: screenshot tests for the winbar path, `doc N/M`, alias virtual text, and the peek float.
- **Keymaps**: the defaults are applied only in `yaml` buffers; `false` removes a mapping; `keymaps = false` removes all of them.
- **yq**: every `yq` command is tested twice: with a stub `yq` on the child's `PATH` and with `yq` missing (asserting the exact error message). The health check is tested against a fake mikefarah binary and a fake Python `yq`.
- **Fixtures** (general YAML only): nested mappings and sequences, a multi-document file, anchors/aliases/merge keys, flow style, block scalars (`|`, `>`, chomping), comments everywhere, and edge cases (keys with dots, quoted keys, complex `? key`, empty values, a file with parse errors).
- **Performance**: a generated 10k-line file; assert that a path lookup takes under 1 ms and a full lint run under 50 ms.

## Risks and how they're handled
| Risk | How it's handled |
|---|---|
| Templated YAML (`{{ … }}`, Jinja) produces Tree-sitter errors | No special-casing in v1. The general rule below covers it: features reduce gracefully on parse errors |
| Tree-sitter error nodes while typing | Every feature treats `ERROR` nodes calmly: it falls back to an indentation heuristic for path and motions, skips structural edits in broken regions, and never throws |
| Sorting loses comments or breaks anchors | Comments attach to the pair below them; check that every alias still comes after its anchor before writing; one undo step |
| Default keymaps clash with the user's own | Buffer-local only, chosen to avoid core maps, each removable; listed in `:help nvim-yaml-keymaps` |
| A global `<leader>y` mapping (often "yank to clipboard") gets a `timeoutlen` delay in YAML buffers | `:checkhealth` warns if `<leader>y` itself is mapped and suggests changing `keymaps.prefix` |
| Python `yq` installed instead of mikefarah's | The health check and the first `yq` call detect it and say so instead of failing with an odd error |
| Overlap with yamlls | `defer_to_yamlls` setting; the plugin never registers completion or hover |
