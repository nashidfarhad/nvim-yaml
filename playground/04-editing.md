# 4. Editing

File: `playground/files/app.yaml`. Each section starts from the original file, so press `:e!` between sections to throw away the previous one's changes.

```bash
nvim playground/files/app.yaml
```

## Smart newline

1. Go to line 16 (`16G^`), `- file`, and press `A` then `<CR>`.

   The new line already starts with `    - `, lined up with the list. Type `console`.

2. Press `<CR>` again, and once more on the empty `- `.

   The second `<CR>` removes the `- ` and moves back to the indentation of `outputs`, like ending a list in Markdown. Type `retention: 7d` and press `<Esc>`. `retention` is a new key of `logging`.

3. `:e!`. Go to line 24 (`24G^`), `port: 6379` in the second database, and press `o`.

   The new line lines up with `port`, another key of the same item. Type `timeout: 3s` and press `<Esc>`.

4. `:e!`. Go to line 6 (`6G^`), `server:`, and press `o`.

   The new line is indented one level, ready for a child of `server`. Type `workers: 4` and press `<Esc>`.

`<CR>` in the middle of a line, in comments and inside `|` blocks works as usual.

## Moving keys and list items

1. Go to line 13 (`13G^`), `level: info`, and press `<M-j>` (Alt-j).

   `level` swaps with `outputs`, and `outputs` brings its two list items with it. Press `<M-k>` to move it back.

2. Go to line 12 (`12G^`), `logging:`, and press `<M-k>`.

   The whole `logging` block, with the `# Where the logs go` comment above it, moves above `server`.

3. `:e!`. Go to line 19 (`19G^`), the `-` of `- name: main`, and press `<M-j>`. The two database items swap.
4. Go to line 26 (`26G^`), move onto `checkout` (`fk`), and press `<M-j>`. The line becomes `features: [search, reviews, checkout]`.

Each move is one undo step, and takes a count (`3<M-j>`).

## Pasting at the YAML level

`]p` and `[p` paste whole lines re-indented to fit where they land, instead of keeping the indentation they were copied with.

1. `:e!`. Go to line 12 (`12G^`), `logging:`, and copy it with `yay` (the pair text object: the comment, the key and everything under it).
2. Go to line 20 (`20G^`), `host: db.internal`, and press `]p`.

   The block is pasted inside the first database item, indented to line up with `host`, and its own nesting is kept.

3. `:e!`. Go to line 22 (`22G^`), the `-` of `- name: cache`, and copy the item with `yai`.
4. Go to line 24 (`24G^`), `port: 6379`, the item's last line, and press `]p`.

   You get a third item, lined up with the other two. `[p` pastes above the line at the same level.

## Setting a value by path

1. `:e!`. Run `:YamlSet server.tls.enabled true`.

   `tls:` and `enabled: true` are added at the end of `server`, before the blank line and comment that come after it. The cursor goes to the new line.

2. Run `:YamlSet databases[1].port 6380`. Line 24 becomes `port: 6380`.
3. Run `:YamlSet databases[2].name archive`. A third item, `- name: archive`, is added to the list.

Paths complete with `<Tab>`, and the value is written as you type it: `:YamlSet version "3.0"` keeps the quotes.

## Toggles

Each toggle changes how the YAML is written, never what it means, and is one undo step.

**Flow and block style, `<leader>yt`:**

1. `:e!`. Go to line 9 (`9G^`), `timeouts: {read: 5s, write: 10s}`, and press `<leader>yt`. It becomes:

   ```yaml
     timeouts:
       read: 5s
       write: 10s
   ```

2. Press `<leader>yt` again and it's back to `{read: 5s, write: 10s}`.
3. Go to line 14 (`14G^`), `outputs:`, and press `<leader>yt`. The list becomes `outputs: [stdout, file]`.

**Quotes, `<leader>yq`:** put the cursor on the value, not the key.

1. Go to line 28 (`28G^`), `description:`, and move onto the value (`w` twice).
2. Press `<leader>yq` three times: `"The storefront…"`, then `'The storefront…'`, then plain again.
3. Go to line 3 (`3G^`), `version: "2.4.0"`, move onto the value (`f"`), and press `<leader>yq`: `'2.4.0'`, then `2.4.0`, then `"2.4.0"`. Plain is offered because `2.4.0` is still a string without quotes. A value like `"8080"` skips plain, because unquoted it would become a number.

**Block strings, `<leader>ym`:** again on the value. On a key it says keys can't be block strings.

1. Go back to line 28, on the value, and press `<leader>ym`. It becomes a `|-` block:

   ```yaml
   description: |-
     The storefront that customers see first
   ```

2. Press `<leader>ym` again for a folded `>-` block, and once more to get the one-line string back.
3. Go to line 30 (`30G^`), `banner: |`, move onto the `|` (`f|`), and press `<leader>ym` twice. You get `>` and then the double-quoted string `"Welcome to the shop!\nFree delivery over $50.\n"`, the same text with its newlines written out.

Next: [Sort and anchors](05-sort-and-anchors.md).
