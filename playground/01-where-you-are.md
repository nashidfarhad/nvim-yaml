# 1. Where you are

File: `playground/files/k8s.yaml`, three Kubernetes documents separated by `---`.

```bash
nvim playground/files/k8s.yaml
```

## The path in the winbar

1. Go to line 21 (`21G^`), the `image: nginx:1.27` line.

   The winbar at the top of the window shows `doc 1/3 │ spec.template.spec.containers[0].image`: the first of three documents, then the path to the key under the cursor.

2. Move around with `j` and `k`. The path follows the cursor. Try these lines:

   | Line | Winbar path |
   |---|---|
   | 5 | `metadata.name` |
   | 8 | `metadata.labels["app.kubernetes.io/part-of"]`. The key has dots in it, so it's quoted |
   | 10 | `spec.replicas` |
   | 24 | `spec.template.spec.containers[0].ports[0].name` |
   | 27 | `spec.template.spec.containers[0].env[0].value` |
   | 34 | `spec.template.spec.containers[1].args` |

3. Go to line 40 (`40G^`). The winbar now starts with `doc 2/3`, the Service.

> **Labels instead of `doc 2/3`.** The `docs.label` option can name each document. The [README](../README.md#options) has one that shows `Deployment/web`, `Service/web` and so on.

## Copy the path

1. Go back to line 21 (`21G^`) and press `<leader>yp` (or run `:YamlYankPath`).

   The message line says `Copied: spec.template.spec.containers[0].image`, and the path is on your clipboard.

2. Run `:YamlYankPath jq`. You get `.spec.template.spec.containers[0].image`, which works in `yq` and `jq`.

3. Run `:YamlYankPath bracket`. You get `["spec"]["template"]["spec"]["containers"][0]["image"]`.

> To show every path in another format, set `path = { format = "jq" }` in your options.

## Find a path

1. Press `<leader>yf` (or `:YamlPaths`).

   A picker lists every value in the file with its path and value, like `[1] spec.replicas = 3`. The `[1]` is the document. With Telescope you also get a preview.

2. Type `region` and pick `[3] data.region = eu-west-1`. The cursor jumps to line 55, in the third document.

## Find a document

1. Press `<leader>yd` (or `:YamlDocs`).
2. Pick the second document. The cursor jumps to the `---` on line 35, where the Service starts.

## Peek at a value without moving

1. Go to line 10 (`10G^`).
2. Press `<leader>yk`. It types `:YamlPeek ` on the command line for you.
3. Type `spec.template.spec.containers[0].env` and press Enter. `<Tab>` completes the path as you type.

   A float opens next to the cursor:

   ```yaml
   # spec.template.spec.containers[0].env  (line 25)
   env:
     - name: LOG_LEVEL
       value: info
     - name: REGION
       value: eu-west-1
   ```

   The cursor is still on line 10. Move it and the float closes.

4. Peek works within the current document. Go to line 40 (the Service) and run `:YamlPeek spec.template`. It says `` `spec.template` isn't in this document ``.

## A file that doesn't parse

1. Open `playground/files/broken.yaml` (`:e playground/files/broken.yaml`). Line 4 is indented by 3 spaces instead of 2.
2. Go to line 6 (`6G^`). The winbar shows `server.tls.enabled (approx.)`. Tree-sitter can't make sense of the file, so the path is worked out from indentation instead, and marked as a guess.
3. Fix line 4 (`4G0x` deletes one space). The `(approx.)` goes away.

Next: [Motions](02-motions.md).
