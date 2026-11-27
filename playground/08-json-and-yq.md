# 8. JSON and yq

The first half is built in. The second half needs [yq](https://github.com/mikefarah/yq) v4 (`brew install yq`); `:checkhealth nvim-yaml` says whether it's found.

## YAML to JSON

1. Open `compose.yaml`:

   ```bash
   nvim playground/files/compose.yaml
   ```

2. Press `<leader>yj` (`:YamlToJson`). A split opens with the file as JSON.

   Aliases and merges are expanded. `web` gets the `restart`, `logging` and `environment` it takes from `<<: *defaults`, after its own `image` and `ports`:

   ```json
       "web": {
         "image": "nginx:1.27",
         "ports": [
           "8080:80"
         ],
         "restart": "unless-stopped",
         "logging": {
           "driver": "json-file"
         },
   ```

3. Close the split with `:q`.
4. Convert only part of the file: select lines 20–22, the `db` service (`20G^V22G`), and run `:'<,'>YamlToJson`. You get `{"db": …}` on its own.

Values convert the YAML 1.2 way: `on` and `no` stay strings, `0755` is the number 755, and `3.10` is the number 3.1. Those are the cases the `norway` and `numbers` checks warn about in [tutorial 6](06-diagnostics.md).

## JSON to YAML

1. Open `data.json`:

   ```bash
   nvim playground/files/data.json
   ```

2. Run `:JsonToYaml`. The buffer becomes:

   ```yaml
   name: shop-web
   port: "8080"
   debug: "on"
   price: 1.50
   tags:
     - web
     - shop
   notes: |-
     line one
     line two
   owner:
     team: web
     oncall: null
   ```

   The key order is kept, and so is `1.50`. `"8080"` and `"on"` stay quoted, because unquoted YAML would read them as a number and a boolean. The string with `\n` in it becomes a `|-` block.

3. It indents by `shiftwidth`. If your JSON buffers use 4 or 8, `:set sw=2` first.
4. The buffer still has the `.json` name. Save it under a new one with `:saveas /tmp/data.yaml`, or press `u` to get the JSON back.

`:JsonToYaml` works in any buffer, with a range too: select a JSON block pasted into a YAML file and run `:'<,'>JsonToYaml`.

## With yq

1. Open `compose.yaml` again and run:

   ```vim
   :YamlQuery .services | keys
   ```

   A split shows `- web`, `- worker` and `- db`. yq keeps comments, so the `# the database…` comment comes along.

2. Close it (`:q`), then run `:YamlQuery explode(.) | .services.worker`. `explode` expands the aliases first, so you see all of `worker`'s settings.
3. `:YamlQuery` with nothing after it asks for an expression, starting from the last one. `<Tab>` completes from your last 50.
4. `:YamlResolved` shows the whole file with every alias and merge expanded, read-only.
5. `:YamlToJson!` converts to JSON with yq instead of the built-in converter.

**Changing the file with yq:** `!` replaces the buffer, or a range, with the result.

1. Run `:YamlQuery! .services.web.image = "nginx:1.28"`. `web`'s image becomes `nginx:1.28`.

   yq writes the whole file back out, and it drops blank lines as it does, so the two blank lines in `compose.yaml` are gone too. Comments and key order are kept. Use a range (`:'<,'>YamlQuery! …`) to limit what's rewritten.

2. Press `u`. One undo puts the whole file back.

## Without yq

`:YamlQuery`, `:YamlResolved` and `:YamlToJson!` each print one message saying yq isn't installed and how to get it, and change nothing. Everything else in this tutorial still works: `:YamlToJson` also expands aliases, and `:YamlPaths` and `:YamlPeek` find values.

If `yq` on your `$PATH` is the Python one (`pip install yq`), `:checkhealth nvim-yaml` says so. Point the `yq.cmd` option at mikefarah's.

Next: [Folding](09-folding.md).
