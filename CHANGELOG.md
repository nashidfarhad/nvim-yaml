# Changelog

All notable changes to nvim-yaml are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/). Until 1.0, a minor version may change options or default keymaps; each such change is listed under **Changed**.

## [0.1.0] - 2026-12-01

The first release. It needs Neovim 0.11+ and the Tree-sitter `yaml` parser. yaml-language-server and yq are optional; `:help nvim-yaml-dependencies` lists what needs them.

### Added

- **Orientation**
  - The path at the cursor in the winbar (`a.list[1].q`, in `dot`, `jq` or `bracket` format). In a file with several `---` documents, the winbar also shows `doc N/M` or a label from `docs.label`.
  - `:YamlYankPath` (`<leader>yp`) copies the path.
  - `:YamlPaths` (`<leader>yf`) and `:YamlDocs` (`<leader>yd`) find a path or document and jump to it. They use Telescope with a preview when it's installed, and `vim.ui.select` otherwise.
  - `:YamlPeek` (`<leader>yk`) shows the value at a path in a float without moving.
  - Statusline components for lualine: path, document and schema.
- **Motions and text objects**
  - `]k` / `[k` sibling keys, `[u` / `]u` parent and first child, `]-` / `[-` list items, `]]` / `[[` documents.
  - `ik ak` key, `iv av` value, `iy ay` pair, `ii ai` list item, `im am` mapping or list.
- **Editing**
  - Smart `o` and Insert `<CR>`: continue `- ` lists, line up with the item's keys, indent after `key:`, and end a list on an empty `- `.
  - `]p` / `[p` paste at the YAML level, re-indented to fit.
  - `<M-j>` / `<M-k>` move a key, with its children and comments, or a list item.
  - `:YamlSet a.b[0].c value` sets a value by path and creates missing keys.
  - Toggles that keep the data the same: flow ↔ block (`<leader>yt`), quote style (`<leader>yq`), and `|` / `>` strings (`<leader>ym`). A toggle that would break the document is undone.
  - `:YamlSort[!]` (`<leader>yS`) sorts keys and keeps comments with their keys. It won't move an alias above its anchor.
- **Anchors and aliases**
  - Virtual text after each alias showing what it refers to.
  - `:YamlAnchor` (`<leader>ya`) jumps from an alias to its anchor.
  - `:YamlAliases` (`<leader>yA`) lists an anchor's aliases in the quickfix list.
  - `:YamlRenameAnchor` renames an anchor and its aliases.
- **Diagnostics without an LSP.** 12 rules: syntax errors, duplicate keys, tabs, mixed indentation, YAML 1.1 booleans (`country: no`), numbers that change (`3.10`, `0755`), `- key:value` missing its space, undefined, duplicate and unused anchors, trailing whitespace and a missing final newline. Each rule can be turned off or given its own severity. While yaml-language-server is attached, the rules it also checks are left to it. `:YamlLint` lists the problems in the location list.
- **Schemas (needs yaml-language-server).**
  - `:YamlSchema` (`<leader>ys`) picks the JSON schema for the buffer, and the statusline shows its name.
  - `:YamlSchema!` writes a `# yaml-language-server: $schema=` modeline instead, which also works without the server attached.
- **Conversion**
  - `:YamlToJson` (`<leader>yj`) expands aliases and `<<` merges, following the YAML 1.2 core schema.
  - `:JsonToYaml` keeps key order. It works from any buffer.
- **yq (needs mikefarah yq v4)**
  - `:YamlQuery[!]` runs an expression; with `!` it replaces the buffer or the selected range with the result.
  - `:YamlResolved` shows the document with aliases expanded.
  - `:YamlToJson!` converts through yq.
  - Without yq, these commands say what's missing and change nothing.
- **Folding.** Folds by key and list item (`folds.enabled`), `:YamlFoldLevel N`, and a provider for nvim-ufo.
- **Setup and docs**
  - Keymaps are on by default and buffer-local to YAML buffers, under a configurable `<leader>y` prefix. Any of them can be changed or turned off, and `keymaps = false` turns them all off.
  - `:checkhealth nvim-yaml` reports the parser, yaml-language-server and yq.
  - `:help nvim-yaml` documents every command, keymap, option, rule and highlight group.

[0.1.0]: https://github.com/nashidfarhad/nvim-yaml/releases/tag/v0.1.0
