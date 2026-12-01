# nvim-yaml

Read, navigate and edit YAML by its structure in Neovim 0.11+. It's built on the Tree-sitter `yaml` parser and works alongside yaml-language-server rather than replacing it.

> Pre-release: v0.1.0 is being prepared ([CHANGELOG.md](CHANGELOG.md)). Not the same plugin as `cuducos/yaml.nvim`.

Full documentation: `:help nvim-yaml` ([doc/nvim-yaml.txt](doc/nvim-yaml.txt)).

To try it by hand, [playground/](playground/README.md) has sample files and step-by-step tutorials for every feature.

## A quick look

The bar at the bottom of each recording names what's being shown, with the keys just pressed on the right.

**Find your way around.** The path at the cursor is in the winbar, motions move by key, parent and document, and `:YamlPeek` shows a value without moving.

![Winbar path, structural motions, document jumps and :YamlPeek](demo/gifs/navigate.gif)

**Edit by structure.** Lists continue on `<CR>`, keys move with their children, `ay` selects a whole pair, and the toggles switch styles without changing the data. `:YamlSet` creates the keys it needs.

![Smart newline, moving keys, text objects, toggles and :YamlSet](demo/gifs/edit.gif)

**Anchors and lint.** Each alias shows what it refers to. Jump to an anchor, list its aliases or rename it. The built-in checks catch values YAML 1.1 reads differently, with no LSP needed.

![Alias previews, anchor navigation and rename, built-in diagnostics](demo/gifs/anchors.gif)

**Sort and convert.** `:YamlSort` keeps comments with their keys, `:YamlToJson` expands aliases and merges, and `:YamlQuery` runs yq expressions.

![:YamlSort, :YamlToJson and :YamlQuery](demo/gifs/convert.gif)

## Features and what they need

Everything needs only the Tree-sitter `yaml` parser unless the last column says otherwise.

| Feature | Commands and keys | Also needs |
|---|---|---|
| Path at the cursor in the winbar (`a.list[1].q`, `doc 2/3`); copy it | `:YamlYankPath`, `<leader>yp` | |
| Find a path or a `---` document and jump to it | `:YamlPaths` `<leader>yf`, `:YamlDocs` `<leader>yd` | Telescope for a preview (optional) |
| Peek at the value at a path without moving | `:YamlPeek`, `<leader>yk` | |
| Motions: sibling keys, parent/child, list items, documents | `]k` `[k` `[u` `]u` `]-` `[-` `]]` `[[` | |
| Text objects: key, value, pair, list item, mapping/list | `ik ak iv av iy ay ii ai im am` | |
| Smart newline: continue `- ` lists, indent after `key:` | `o`, Insert `<CR>` | |
| Paste at the YAML level, not the copied indentation | `]p` `[p` | |
| Move a key (with its children and comments) or list item | `<M-j>` `<M-k>` | |
| Set a value by path, creating missing keys | `:YamlSet a.b[0].c value` | |
| Toggles that keep the data: `{…}` ↔ block, quotes, `\|` / `>` strings | `<leader>yt` `yq` `ym` | |
| Sort keys, keeping comments with their keys | `:YamlSort[!]`, `<leader>yS` | |
| Anchors: jump, list aliases, rename; previews after each alias | `:YamlAnchor` `<leader>ya`, `:YamlAliases` `<leader>yA`, `:YamlRenameAnchor` | |
| Diagnostics without an LSP (12 rules), and a location list of them | `:YamlLint` | |
| YAML → JSON (aliases and `<<` expanded), JSON → YAML (key order kept) | `:YamlToJson` `<leader>yj`, `:JsonToYaml` | |
| Folds by key and list item | `:YamlFoldLevel N`, `folds.enabled` | nvim-ufo (optional) |
| Pick the JSON schema for a file; show it in the statusline | `:YamlSchema[!]`, `<leader>ys` | **yaml-language-server** |
| yq expressions; view with aliases expanded; JSON through yq | `:YamlQuery[!]`, `:YamlResolved`, `:YamlToJson!` | **yq v4** (mikefarah) |
| Statusline components: path, document, schema | `require("nvim-yaml.integrations.lualine")` | lualine |

The built-in diagnostics flag: syntax errors, duplicate keys, tabs, mixed indentation steps, values YAML 1.1 reads as booleans (`country: no`), numbers that change (`3.10`, `0755`, `1e3`, `1:30`), `- image:nginx` missing its space, undefined/duplicate/unused anchors, trailing whitespace and a missing final newline. The ones yaml-language-server also checks are left to it while it's attached.

## Dependencies

`:checkhealth nvim-yaml` shows which of these it finds.

### Required

| What | Why | How to get it |
|---|---|---|
| Neovim 0.11+ | The oldest version supported and tested in CI | |
| Tree-sitter `yaml` parser | Everything: nvim-yaml reads the YAML through it. Without it, nvim-yaml warns once and stays off | See below |

Neovim doesn't ship the `yaml` parser, so it has to be installed. Any of these works, because nvim-yaml only needs a `parser/yaml.so` on `'runtimepath'`:

- **nvim-treesitter, `main` branch (the default).** `:TSInstall yaml`. This branch compiles parsers itself, so it needs Neovim 0.12+, the [tree-sitter CLI](https://github.com/tree-sitter/tree-sitter/blob/master/crates/cli/README.md) 0.26.1 or later, a C compiler, `tar` and `curl`. On macOS:

  ```bash
  brew install tree-sitter-cli
  ```

  Use the package manager, not npm, for the CLI, as nvim-treesitter asks. A C compiler comes with `xcode-select --install`.
- **nvim-treesitter, `master` branch** (frozen, but works on Neovim 0.11). `:TSInstall yaml` needs only a C compiler and `git` or `curl`.
- **Without nvim-treesitter.** Build the grammar yourself, the way `make deps` does for the tests:

  ```bash
  git clone --depth 1 --branch v0.7.2 https://github.com/tree-sitter-grammars/tree-sitter-yaml /tmp/tree-sitter-yaml
  ```

  ```bash
  mkdir -p ~/.local/share/nvim/site/parser && cc -shared -fPIC -O2 -I /tmp/tree-sitter-yaml/src /tmp/tree-sitter-yaml/src/parser.c /tmp/tree-sitter-yaml/src/scanner.c -o ~/.local/share/nvim/site/parser/yaml.so
  ```

### Optional

Each one adds features. Without it, those features say what's missing and change nothing, and everything else works.

| Tool | Adds | How to get it |
|---|---|---|
| [yaml-language-server](https://github.com/redhat-developer/yaml-language-server) | `:YamlSchema` and the schema statusline component, plus the server's own validation and completion. While it's attached, nvim-yaml leaves the checks it also does to it | `:MasonInstall yaml-language-server`, or `npm install -g yaml-language-server` (needs Node.js). Then enable `yamlls`, e.g. `vim.lsp.enable("yamlls")` with nvim-lspconfig |
| [yq](https://github.com/mikefarah/yq) v4 (mikefarah) | `:YamlQuery`, `:YamlResolved`, `:YamlToJson!` | `brew install yq`. The Python `yq` from pip is a different tool and won't work; the health check says so, and the `yq.cmd` option can point at the right one |
| [Telescope](https://github.com/nvim-telescope/telescope.nvim) | A preview in `:YamlPaths` and `:YamlDocs` | Your plugin manager. Without it they use `vim.ui.select` |
| [nvim-ufo](https://github.com/kevinhwang91/nvim-ufo) | Folding with nvim-yaml's ranges through ufo | Your plugin manager, then the `provider_selector` [below](#options) |
| [lualine](https://github.com/nvim-lualine/lualine.nvim) | Statusline components: path, document, schema | Your plugin manager |
| [which-key](https://github.com/folke/which-key.nvim) | A label for the `<leader>y` group | Your plugin manager. Picked up automatically |

Without yaml-language-server, `:YamlSchema!` still works: it writes a `# yaml-language-server: $schema=` modeline from your own `schema.schemas` list, for when the server is attached later or for other editors.

### For development only

`make deps` needs `git` and a C compiler, `make tools` needs `curl` and `npm`, `make lint` needs [stylua](https://github.com/JohnnyMorganz/StyLua), and `make demo` needs [vhs](https://github.com/charmbracelet/vhs) (`brew install vhs`, which brings `ttyd` and `ffmpeg`).

## Install

Install the parser first (see [Dependencies](#dependencies)).

With lazy.nvim:

```lua
{
  "nashidfarhad/nvim-yaml",
  ft = "yaml",
  opts = {},
}
```

To work on a local checkout instead, replace the first line with `dir = "/path/to/nvim-yaml"`. lazy.nvim then loads the plugin from that folder, so changes there take effect the next time Neovim starts.

## Keymaps

All buffer-local to YAML buffers, on by default:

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

Change the prefix with `keymaps = { prefix = "<localleader>" }`, change one with `keymaps = { move_down = "<C-j>" }`, remove one with `false`, or remove them all with `keymaps = false`. Text objects use one letter each: `keymaps = { textobjects = { pair = "p", item = false } }`. The action names are in `:help nvim-yaml-keymaps`.

## Options

The most common ones; `:help nvim-yaml-options` has them all.

```lua
opts = {
  path = { format = "dot", winbar = true },  -- format: dot | jq | bracket
  anchors = { virtual_text = true },         -- show what each alias refers to
  diagnostics = {
    rules = { trailing_space = false, numbers = "error" }, -- true | false | severity
  },
  schema = { schemas = { { name = "My service", uri = "https://example.com/schema.json" } } },
  folds = { enabled = false },               -- true sets 'foldexpr' in YAML windows
  yq = { cmd = "yq" },
  keymaps = { prefix = "<leader>y" },
}
```

Kubernetes-style document labels in the winbar (`Deployment/web` instead of `doc 2/3`):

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

nvim-ufo users can fold with the plugin's ranges:

```lua
require("ufo").setup({
  provider_selector = function(_, filetype)
    if filetype == "yaml" then
      return require("nvim-yaml.integrations.ufo").provider
    end
  end,
})
```

## Development

```bash
make deps        # mini.nvim, Telescope, plenary and the yaml parser, into deps/
make test        # all tests, each in a child Neovim (mini.test)
make test_file FILE=tests/test_path.lua
make tools       # real yq and yaml-language-server into deps/tools (needs curl and npm)
make test_tools  # just the tests against those real tools
make lint        # stylua --check
make demo        # re-record the README GIFs (needs vhs)
```

The tests against real yq and yaml-language-server are skipped when the tools aren't there (or with `NVIM_YAML_NO_TOOLS=1`). CI runs everything on Neovim 0.11, stable and nightly, with and without the tools.
