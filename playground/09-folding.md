# 9. Folding

File: `playground/files/k8s.yaml`.

nvim-yaml makes one fold per key or list item that spans several lines. The fold covers the lines under the key, so the `key:` line itself stays visible.

If you use nvim-ufo with nvim-yaml's provider (see [the README](../README.md#options)), ufo already uses these folds in YAML files. Otherwise, `:YamlFoldLevel` turns them on for the window the first time you use it.

## Fold to a level

1. Open the file:

   ```bash
   nvim playground/files/k8s.yaml
   ```

2. Run `:YamlFoldLevel 0`. Only the top-level keys of each document are left: `apiVersion`, `kind`, `metadata` and `spec`, with everything under `metadata` and `spec` folded. The same goes for the Service and the ConfigMap.
3. Run `:YamlFoldLevel 1`. Their children open too: `name`, `labels`, `replicas`, `selector` and `template` are visible, and what's under them stays folded.
4. Run `:YamlFoldLevel 3` to see down to `containers`.

## Open and close by hand

The usual fold commands work on these folds:

1. Go to line 20 (`20G^`), the first container. Its fold is the list under `containers:`, because the key line sits outside the fold it owns.
2. `zc` folds the list, so `containers: ···` is left on line 19. `zo` opens it again.
3. `zC` and `zO` do the same for every fold inside, and `za` toggles.
4. With ufo, open and close everything with `require("ufo").openAllFolds()` and `closeAllFolds()`, which ufo asks you to map to `zR` and `zM`.

## A `|` block folds too

1. Go to line 53 (`53G^`), the first line of text under `feature_flags: |`.
2. `zc` folds the two lines of the block.

## Turn folds on without ufo

Without ufo, set `folds = { enabled = true }` in your nvim-yaml options. That sets `foldmethod=expr` with nvim-yaml's `foldexpr` in YAML windows. It's off by default, so it doesn't override a folding setup you already have.

That's the last tutorial. The full reference is `:help nvim-yaml`.
