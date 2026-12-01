# 7. Schemas

Files: `playground/files/schema/`. `service.schema.json` is a small JSON schema, and `service.yaml` breaks most of its rules.

A schema tells yaml-language-server (yamlls) what a file may contain. The server then reports wrong types and unknown keys, and completes keys. nvim-yaml adds a picker for the schema and shows its name in the statusline. Steps 1–3 need yamlls; `:YamlSchema!` (step 4) works without it.

## 1. Set up yaml-language-server

Install the server, then enable it. Pick the way that matches your setup:

- **mason.nvim with mason-lspconfig.** Add `"yamlls"` to `ensure_installed`. mason-lspconfig enables the servers it installs:

  ```lua
  require("mason-lspconfig").setup({ ensure_installed = { "yamlls" } })
  ```

- **nvim-lspconfig on its own.** Install the server (`npm install -g yaml-language-server`), then:

  ```lua
  vim.lsp.enable("yamlls")
  ```

- **Neither.** Install the server, then define it yourself:

  ```lua
  vim.lsp.config("yamlls", {
    cmd = { "yaml-language-server", "--stdio" },
    filetypes = { "yaml" },
    root_markers = { ".git" },
  })
  vim.lsp.enable("yamlls")
  ```

If you use nvim-cmp or blink.cmp, pass their capabilities in `vim.lsp.config("yamlls", { capabilities = … })` as you do for your other servers.

Restart Neovim, open a YAML file, and run `:checkhealth vim.lsp`. `yamlls` should be listed as attached.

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
        uri = vim.uri_from_fname("/path/to/nvim-yaml/playground/files/schema/service.schema.json"),
      },
    },
  },
}
```

Replace `/path/to/nvim-yaml` with where nvim-yaml is: the [playground README](README.md#before-you-start) shows how to find it. The clean config already has the schema.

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
   # yaml-language-server: $schema=file:///path/to/nvim-yaml/playground/files/schema/service.schema.json
   ```

2. Run `:YamlSchema!` again and pick `(remove the schema modeline)` to take it out.

`with-modeline.yaml` already has one, using a path relative to the file: `$schema=./service.schema.json`. Open it with yamlls running, and you get `name` missing and `replicas: 0` below the minimum of 1, without picking anything.

## Without yaml-language-server

`<leader>ys` says yamlls isn't attached and suggests `:YamlSchema!`. The built-in checks from [tutorial 6](06-diagnostics.md) still run.

Next: [JSON and yq](08-json-and-yq.md).
