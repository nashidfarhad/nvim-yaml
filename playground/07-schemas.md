# 7. Schemas

Files: `playground/files/schema/`. `service.schema.json` is a small JSON schema, and `service.yaml` breaks most of its rules.

A schema tells yaml-language-server (yamlls) what a file may contain. The server then reports wrong types and unknown keys, and completes keys. nvim-yaml adds a picker for the schema and shows its name in the statusline. Steps 1–3 need yamlls; `:YamlSchema!` (step 4) works without it.

## 1. Set up yaml-language-server

Your config installs language servers with mason-lspconfig, which also starts the ones it installs. In `lua/plugins/lsp-config.lua`:

1. Add `"yamlls"` to `ensure_installed`:

   ```lua
   mason_lspconfig.setup({
     ensure_installed = {
       "lua_ls",
       "ts_ls",
       "ruff", -- python
       "yamlls",
     },
   })
   ```

2. Give it your capabilities, next to the other `vim.lsp.config` calls:

   ```lua
   vim.lsp.config("yamlls", {
     capabilities = capabilities,
   })
   ```

3. Restart Neovim, wait for Mason to install it, then open a YAML file and run `:checkhealth vim.lsp`. `yamlls` should be listed as attached.

For the clean playground config, which has no LSP setup, start it by hand after opening a file:

```vim
:lua vim.lsp.start({ name = "yamlls", cmd = { "yaml-language-server", "--stdio" } })
```

## 2. Tell nvim-yaml about the schema

The picker lists the schemas yamlls knows (it downloads the SchemaStore catalogue, with schemas for Kubernetes, GitHub Actions, Docker Compose and many more) plus your own. Add the playground one to your nvim-yaml options:

```lua
opts = {
  schema = {
    schemas = {
      {
        name = "Playground service",
        uri = vim.uri_from_fname(vim.fn.expand("~/Documents/code/canva/git/nvim-yaml/playground/files/schema/service.schema.json")),
      },
    },
  },
}
```

The clean config already has it.

## 3. Pick it

1. Open the file:

   ```bash
   nvim playground/files/schema/service.yaml
   ```

2. Press `<leader>ys` (`:YamlSchema`) and pick **Playground service**. Type to filter: the SchemaStore list is long.

   Within a few seconds the server reports what's wrong:

   | Line | Message |
   | --- | --- |
   | 2 | `Missing property "image".` (reported on the first key) |
   | 3 | `Incorrect type. Expected "integer".` for `replicas: many` |
   | 4 | `Value is above the maximum of 65535.` for `port: 80800` |
   | 7 | `Incorrect type. Expected "string".` for `DEBUG: true` |
   | 8 | `Property colour is not allowed.` |

3. Hover over a key with `K` to see its description from the schema. In Insert mode on a new line, completion offers the keys the schema allows.
4. If you use the lualine component (`require("nvim-yaml.integrations.lualine").schema`), it now shows `Playground service`.

The choice lasts for this session. To undo it, run `<leader>ys` again and pick `(no override)`, which is at the top of the list once a schema is set.

## 4. Write it into the file

`:YamlSchema!` writes your choice into the file as a modeline instead. It lasts across sessions and works in other editors, and doesn't need yamlls running.

1. In `service.yaml`, run `:YamlSchema!` and pick **Playground service**.

   Line 1 is now:

   ```yaml
   # yaml-language-server: $schema=file:///Users/…/playground/files/schema/service.schema.json
   ```

2. Run `:YamlSchema!` again and pick `(remove the schema modeline)` to take it out.

`with-modeline.yaml` already has one, using a path relative to the file: `$schema=./service.schema.json`. Open it with yamlls running, and you get `name` missing and `replicas: 0` below the minimum of 1, without picking anything.

## Without yaml-language-server

`<leader>ys` says yamlls isn't attached and suggests `:YamlSchema!`. The built-in checks from [tutorial 6](06-diagnostics.md) still run.

Next: [JSON and yq](08-json-and-yq.md).
