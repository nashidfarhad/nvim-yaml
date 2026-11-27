# 3. Text objects

File: `playground/files/app.yaml`.

```bash
nvim playground/files/app.yaml
```

Each text object is a letter after `i` (inner) or `a` (around), used after an operator (`d`, `c`, `y`) or in Visual mode. The steps below use `v` first, so you can see the selection before doing anything with it. Press `<Esc>` after each one.

| Object | Selects |
|---|---|
| `ik` / `ak` | the key / the key and its `:` |
| `iv` / `av` | the value / the value with its quotes (and anchor or tag) |
| `iy` / `ay` | the key with its value / the same plus the comment lines above it |
| `ii` / `ai` | a list item's value / the item with its `- ` |
| `im` / `am` | the mapping or list the cursor is in / the same plus the key that owns it |

## Keys and values

1. Go to line 7 (`7G^`), `host: 0.0.0.0`.
2. `vik` selects `host`. `vak` selects `host:`.
3. `viv` selects `0.0.0.0`.
4. Go to line 3 (`3G^`), `version: "2.4.0"`, and move onto the value (`f"`).
5. `viv` selects `2.4.0`, inside the quotes. `vav` selects ` "2.4.0"`, quotes included.
6. Now change it: `civ` deletes `2.4.0` and leaves you in Insert mode between the quotes. Type `2.5.0` and press `<Esc>`. The line is `version: "2.5.0"`.

## Whole pairs

1. Go to line 12 (`12G^`), `logging:`.
2. `vay` selects lines 11–16: the `# Where the logs go` comment, the key and everything under it.
3. Press `<Esc>`, then `day`. The whole `logging` block and its comment are gone. Press `u` to bring them back.
4. Go to line 13 (`13G^`), `level: info`. `vay` selects just that line.

## List items

1. Go to line 15 (`15G^`), `- stdout`, and move onto `stdout` (`w`).
2. `vii` selects `stdout`. `vai` selects the whole line, `- ` included.
3. Go to line 20 (`20G^`), `host: db.internal` in the first database. `vai` selects lines 19–21, the whole `- name: main` item.
4. Flow lists: go to line 26 (`26G^`) and move onto `checkout` (`fk`). `vii` selects `checkout`, and `vai` selects `checkout, ` with its comma.
5. Press `<Esc>`, then `dai`. The line is now `features: [search, reviews]`, with the commas still right. Press `u`.

## Mappings and lists

1. Go to line 20 (`20G^`) again. `vim` selects the mapping the cursor is in: `name`, `host` and `port` of the first database.
2. `v2im` goes up a level: both database items, the whole list.
3. `vam` adds what owns the mapping. Here that's the list item, so you get the item with its `- `. `v2am` goes up a level: the list plus its `databases:` line.
4. In flow style: go to line 9 (`9G^`), put the cursor on `5s` (`f5`). `vim` selects `read: 5s, write: 10s`, and `vam` adds the braces.

## Block strings

1. Go to line 31 (`31G^`), `Welcome to the shop!`, inside the `banner: |` block.
2. `viv` selects lines 31–32, the text of the block.

Next: [Editing](04-editing.md).
