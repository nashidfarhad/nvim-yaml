# nvim-yaml

Read, navigate and edit YAML by its structure in Neovim 0.11+. It's built on the Tree-sitter `yaml` parser and works alongside `yaml-language-server`.

> Early development: milestones 0–6 of [PLAN.md](PLAN.md) are done. Not the same plugin as `cuducos/yaml.nvim`.

## What works now

- **Path at the cursor in the winbar:** `a.list[1].q`, plus `doc 2/3` in files with several `---` documents. If there's a parse error at the cursor, the path is worked out from indentation and marked `(approx.)`.
- **`:YamlYankPath [dot|jq|bracket]`** copies the path to the `+` register.
- **`]]` / `[[`** jump to the next / previous document. They take a count and work in visual and operator-pending modes.
- **`:YamlPaths`** fuzzy-finds every value path (`spec.replicas = 3`) and jumps to it. **`:YamlDocs`** does the same for documents. Both use Telescope, with a preview, when it's installed, and `vim.ui.select` otherwise.
- **Motions:** `]k` / `[k` sibling keys, `[u` / `]u` parent / first child, `]-` / `[-` list items. They take a count and work with operators and in Visual mode.
- **Text objects:** `ik`/`ak` key, `iv`/`av` value, `iy`/`ay` key–value pair, `ii`/`ai` list item, `im`/`am` enclosing mapping or sequence (a count goes up levels). Examples: `day` deletes a key with everything under it, `civ` changes inside quotes, `dai` removes a list item.
- **Smart newline:** `o` and Insert-mode `<CR>` continue `- ` lists, indent after `key:`, line up with `key` after `- key: value`, and on an empty `- ` remove the marker. While they're on, `<:>` is taken out of 'indentkeys' so Vim's YAML indent doesn't undo them when you type `:`.
- **`]p` / `[p`** paste a linewise register at the YAML level instead of its original indentation.
- **`<M-j>` / `<M-k>`** move the key (with its children and comments) or list item down / up.
- **`:YamlSet a.b[0].c value`** sets a value by path, creating missing keys at the right indentation.
- **Toggles:** `<leader>yt` inline `{…}` ↔ block style, `<leader>yq` quote style, `<leader>ym` `|` / `>` multiline strings (also `:YamlToggleFlow`, `:YamlCycleQuote`, `:YamlCycleMultiline`). They never change the data: when a style can't hold the value they say why and leave it.
- **`:YamlSort[!]`** (`<leader>yS`, also on a Visual selection) sorts keys, keeping comments with their keys and `<<` first. With `!` it sorts nested mappings too. It won't put an alias before its anchor.
- **Anchors:** `<leader>ya` (`:YamlAnchor`) jumps from `*alias` to `&anchor`, `<leader>yA` (`:YamlAliases`) lists an anchor's aliases in the quickfix list, and `:YamlRenameAnchor` renames an anchor with its aliases. Each alias shows what it refers to at the end of its line: `*defaults → {cpu: 100m, mem: 1Gi}`.
- **Diagnostics without an LSP:** syntax errors, duplicate keys, tabs, mixed indentation steps, values YAML 1.1 reads as booleans (`country: no`), numbers that change (`3.10`, `0755`, `1e3`, `1:30`), `- image:nginx` missing its space, undefined/duplicate/unused anchors, trailing whitespace. `:YamlLint` lists them. Checks yaml-language-server also makes are left to it while it's attached.
- **`:YamlSchema`** (`<leader>ys`) picks the JSON schema yaml-language-server uses for this file, from its SchemaStore list plus your own. `:YamlSchema!` writes it into the file as a `# yaml-language-server: $schema=` modeline.
- **`:YamlPeek a.b[0]`** (`<leader>yk`) shows the value at a path in a float, without moving.
- **JSON:** `:YamlToJson` (`<leader>yj`) shows the YAML as JSON, expanding aliases and `<<` merges. `:JsonToYaml` turns JSON in the buffer (or a range) into YAML, keeping key order.
- **yq** (optional): `:YamlQuery {expr}` runs a yq expression and shows the result (`!` replaces the buffer or range), `:YamlResolved` shows the file with aliases expanded, and `:YamlToJson!` converts through yq. Without yq, each says what's missing and how to install it.
- **Folding** by key and list item: `folds = { enabled = true }`, or the nvim-ufo provider `require("nvim-yaml.integrations.ufo").provider`. `:YamlFoldLevel N` folds to N levels either way.
- **lualine:** `require("nvim-yaml.integrations.lualine").path`, `.doc` and `.schema`.
- **`:checkhealth nvim-yaml`** checks the parser, the config, yq, yamlls and keymap clashes.

## Install (lazy.nvim)

```lua
{
  dir = "~/Documents/code/canva/git/nvim-yaml", -- local checkout
  ft = "yaml",
  opts = {},
}
```

It needs the Tree-sitter `yaml` parser: `:TSInstall yaml` with nvim-treesitter.

## Default keymaps (buffer-local, YAML only)

| Key | Action |
|---|---|
| `]]` / `[[` | next / previous document |
| `]k` / `[k` | next / previous sibling key |
| `[u` / `]u` | parent key / first child |
| `]-` / `[-` | next / previous list item |
| `ik ak iv av iy ay ii ai im am` | text objects (Visual and Operator-pending) |
| `o`, `<CR>` (Insert) | smart newline |
| `]p` / `[p` | paste at the YAML level |
| `<M-j>` / `<M-k>` | move key/item down / up |
| `<leader>yt` / `yq` / `ym` | toggle flow/block, quotes, multiline |
| `<leader>yS` | sort keys (Normal: current mapping; Visual: selection) |
| `<leader>ya` / `yA` | alias → anchor / anchor's aliases |
| `<leader>ys` | pick yamlls schema |
| `<leader>yk` | peek a path (`:YamlPeek `) |
| `<leader>yj` | show as JSON |
| `<leader>yp` | copy path |
| `<leader>yf` | find path |
| `<leader>yd` | find document |

Change the prefix with `keymaps = { prefix = "<localleader>" }`. Remove a mapping with `keymaps = { docs = false }`, or all of them with `keymaps = false`. Text objects use one letter each: `keymaps = { textobjects = { pair = "p", item = false } }` maps `ip`/`ap` and removes `ii`/`ai`; `textobjects = false` removes them all.

## Options

```lua
opts = {
  path = { format = "dot", winbar = true, register = "+" }, -- format: dot | jq | bracket
  docs = { label = nil },     -- function(doc) -> string|nil, custom label per document
  anchors = { virtual_text = true }, -- show what each alias refers to
  diagnostics = {
    enabled = true,
    defer_to_yamlls = true,
    rules = { norway = true, trailing_space = false }, -- each: true, false or "error"|"warn"|"info"|"hint"
  },
  schema = { schemas = {} },  -- extra { name = "...", uri = "..." } for :YamlSchema
  max_filesize = 1024 * 1024, -- bytes; bigger files skip diagnostics and alias previews
  picker = "auto",            -- auto | telescope | select
  yq = { cmd = "yq", timeout_ms = 5000 }, -- optional; for :YamlQuery, :YamlResolved, :YamlToJson!
  folds = { enabled = false }, -- true sets 'foldexpr' in YAML windows
  keymaps = { prefix = "<leader>y" },
}
```

Example `docs.label` for Kubernetes manifests:

```lua
docs = {
  label = function(doc)
    local lines = vim.api.nvim_buf_get_lines(doc.bufnr, doc.start_row, doc.end_row + 1, false)
    local kind, name
    for _, l in ipairs(lines) do
      kind = kind or l:match("^kind:%s*(%S+)")
      name = name or l:match("^  name:%s*(%S+)")
    end
    return kind and (kind .. "/" .. (name or "?")) or nil
  end,
},
```

## Development

```bash
make deps   # clone mini.nvim, Telescope, plenary; build the yaml parser into deps/
make test   # run all tests (mini.test, each in a child Neovim)
make test_file FILE=tests/test_path.lua
make lint   # stylua --check
```
