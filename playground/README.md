# nvim-yaml playground

Sample files and short tutorials for trying every feature by hand. Each tutorial takes 5–10 minutes and says what you should see after each step.

## Before you start

1. **Install the plugin and the parser.** See [Dependencies](../README.md#dependencies). `:checkhealth nvim-yaml` should say the `yaml` parser is found.
2. **Open the files from the root of your nvim-yaml checkout**, so the paths below work. If a plugin manager installed it, `:lua print(vim.api.nvim_get_runtime_file("playground", false)[1])` prints where the playground is.

   ```bash
   cd path/to/nvim-yaml
   ```

   ```bash
   nvim playground/files/k8s.yaml
   ```

   To rule out your own config, use the playground's clean one instead. It loads only nvim-yaml and the options the tutorials expect:

   ```bash
   nvim --clean -u playground/init.lua playground/files/k8s.yaml
   ```

3. **Going to a line.** The steps say `21G^`: `21G` goes to line 21 and `^` to its first character. Neovim keeps the cursor's column on `G` unless `startofline` is set, so the `^` matters. The clean config sets it.
4. **Keys.** `<leader>` is your leader key, `\` unless your config sets `mapleader` (often to Space). So with Space, `<leader>yp` means Space, then `y`, then `p`. The clean config uses Space. `<M-j>` is Alt-j (Option-j on a Mac; your terminal must send Option as Meta).
5. **Starting over.** The tutorials edit the sample files. `:e!` throws away unsaved changes, and this puts every file back the way it was:

   ```bash
   git checkout -- playground/files
   ```

## Tutorials

| # | Tutorial | Features | Needs |
|---|---|---|---|
| 1 | [Where you are](01-where-you-are.md) | Winbar path, path formats, copy a path, find a path or document, `:YamlPeek` | |
| 2 | [Motions](02-motions.md) | `]k [k [u ]u ]- [- ]] [[` | |
| 3 | [Text objects](03-text-objects.md) | `ik ak iv av iy ay ii ai im am` | |
| 4 | [Editing](04-editing.md) | Smart newline, move, paste, `:YamlSet`, toggles | |
| 5 | [Sort and anchors](05-sort-and-anchors.md) | `:YamlSort`, alias previews, jump, list, rename | |
| 6 | [Diagnostics](06-diagnostics.md) | The 12 built-in checks, `:YamlLint`, parse errors | |
| 7 | [Schemas](07-schemas.md) | `:YamlSchema`, `:YamlSchema!` | yaml-language-server for most of it |
| 8 | [JSON and yq](08-json-and-yq.md) | `:YamlToJson`, `:JsonToYaml`, `:YamlQuery`, `:YamlResolved` | yq for the second half |
| 9 | [Folding](09-folding.md) | `:YamlFoldLevel`, nvim-ufo | |

## The sample files

All in [files/](files/):

| File | What it's for |
|---|---|
| `k8s.yaml` | Three Kubernetes documents (`---`): paths, documents, motions, folding |
| `app.yaml` | An app config with nested mappings, lists, flow style and strings: text objects and editing |
| `compose.yaml` | Services sharing settings through `&anchors`, `*aliases` and `<<` merges |
| `lint.yaml` | One problem per line for the built-in checks |
| `broken.yaml`, `tabs.yaml` | Files that don't parse |
| `data.json` | JSON to turn into YAML |
| `schema/` | A JSON schema and two files to check against it |

If something doesn't do what a tutorial says, `:messages` shows what nvim-yaml reported.
