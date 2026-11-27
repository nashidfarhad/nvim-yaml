# 5. Sort and anchors

File: `playground/files/compose.yaml`. Two services take their shared settings from `&defaults` with `<<: *defaults`, and `worker` reuses `&env`.

```bash
nvim playground/files/compose.yaml
```

## What each alias refers to

Look at lines 12, 16 and 18. After each alias, dimmed text shows what it refers to:

```
    <<: *defaults  *defaults → {restart: unless-stopped, logging: {…},…}
    environment: *env  *env → {TZ: UTC, LOG_LEVEL: info}
```

Edit line 7 to `TZ: Europe/London`. The preview on line 18 follows within a moment. Press `u`.

## Jump between anchors and aliases

1. Go to line 12 (`12G^`) and press `<leader>ya` (`:YamlAnchor`). The cursor jumps to `&defaults` on line 2.
2. Press `<leader>yA` (`:YamlAliases`). The quickfix list opens with the two aliases of `&defaults`, on lines 12 and 16. Press Enter on one to go there, and `:cclose` to close the list.
3. Go to line 6 (`6G^`), move onto `&env` (`f&`), and press `<leader>yA`. One alias, line 18.

## Rename an anchor

1. Go to line 2 (`2G^`) and move onto `&defaults` (`f&`).
2. Run `:YamlRenameAnchor common`. The message says `renamed &defaults to &common (2 aliases)`, and lines 2, 12 and 16 all change. It's one undo step: press `u`.

Without a name, `:YamlRenameAnchor` asks for one. It refuses names YAML doesn't allow (with spaces or `,[]{}`), and a new name that would change what any alias refers to.

## Sort keys

1. `:e!`. Go to line 11 (`11G^`), `web:`, and run `:YamlSort` (or `<leader>yS`).

   The keys of `services` are sorted: `db`, `web`, `worker`. The `# the database keeps its own settings` comment moves with `db`, because comment lines directly above a key belong to it.

2. Press `u`, then run `:YamlSort!` from the same line. `!` also sorts the mappings inside, so in `worker`, `environment` moves above `image`. `<<` merge keys always stay first.
3. `:e!`. Go to line 1 (`1G^`), the comment above everything, and run `:YamlSort`.

   Nothing changes, and the message explains why: sorting the top level would put `services`, with its `*defaults`, above `x-defaults`, where `&defaults` is defined. An alias has to come after its anchor, so the sort is undone.

4. Sort just some keys: select lines 3–8 (`3G^V8G`) and press `<leader>yS`. The keys of `x-defaults` are sorted: `environment`, `logging`, `restart`. `:3,8YamlSort` does the same.

Next: [Diagnostics](06-diagnostics.md).
