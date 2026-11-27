# 2. Motions

File: `playground/files/k8s.yaml`. Keep an eye on the winbar: it shows where each motion lands.

```bash
nvim playground/files/k8s.yaml
```

All motions take a count (`3]k`), add to the jumplist (`<C-o>` goes back), and work with operators and in Visual mode (`d]k`, `v]]`). When there's nowhere to go, the cursor stays put.

## Sibling keys: `]k` and `[k`

1. Go to line 2 (`2G^`), `apiVersion`.
2. Press `]k`. The cursor goes to `kind` (line 3).
3. Press `]k` again: `metadata` (line 4). It skips `name` and `labels`, which are inside `metadata`.
4. Press `]k` again: `spec` (line 9), the last top-level key. Another `]k` does nothing.
5. Press `[k` to go back a key at a time, or go to line 2 and press `2]k` to jump two keys at once, to `metadata`.

## Up and down a level: `[u` and `]u`

1. Go to line 21 (`21G^`), `image`.
2. Press `[u`. The cursor goes to the `-` on line 20: `image` belongs to that list item. The winbar shows `spec.template.spec.containers[0]`.
3. Press `[u` again: `containers` (line 19).
4. Keep pressing `[u` to climb: `spec` (18), `template` (14), `spec` (9).
5. Now press `]u` to go down: first child each time. From `spec` (line 9), `]u` goes to `replicas` (line 10).

## List items: `]-` and `[-`

1. Go to line 20 (`20G^`), the first container, `- name: web`.
2. Press `]-`. The cursor goes to the second container, `- name: sidecar` (line 32). It skips everything inside the first one.
3. Press `[-` to go back.
4. Go to line 26 (`26G^`), the first `env` item, and press `]-`. The cursor goes to line 28, the next item of the same list.
5. Flow lists work too. Go to line 34 (`34G^`), put the cursor on `sh` (`f[` then `l`), and press `]-` twice: `-c`, then `"tail -f /dev/null"`.

## Documents: `]]` and `[[`

1. Go to line 10 (`10G^`).
2. Press `]]`. The cursor goes to the `---` on line 35, the start of the Service. The winbar says `doc 2/3`.
3. Press `]]` again: line 46, the ConfigMap, `doc 3/3`.
4. Press `[[`: back to line 35. Press `[[` again: line 2, the start of the first document.

## With operators

The motions are real motions, so operators and Visual mode use them:

1. Go to line 5 (`5G^`), `name: web` under `metadata`.
2. Press `d]k`. It deletes from `name` up to the next key, so line 5 is now `  labels:`.
3. Press `u` to undo.
4. Go to line 20 (`20G^`) and press `v]-`. The selection runs from the first container to the start of the second. Press `<Esc>`.

Next: [Text objects](03-text-objects.md).
