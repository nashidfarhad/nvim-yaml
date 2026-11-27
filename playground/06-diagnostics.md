# 6. Diagnostics

File: `playground/files/lint.yaml`. Each line with a rule name in its comment trips that check.

```bash
nvim playground/files/lint.yaml
```

These checks are built in. They don't need yaml-language-server, and they run when the file opens and again shortly after each edit.

## See them

The signs column shows `E`, `W` or `H` (error, warning, hint) next to the lines. To read a message:

- `<C-w>d` shows the message on the current line in a float.
- `]d` and `[d` jump to the next and previous problem.
- If your config shows diagnostics as virtual text (`vim.diagnostic.config({ virtual_text = true })`, which the clean config sets), the messages are already at the end of each line.

Run `:YamlLint` to put every problem in the location list. `:lopen` shows it, and `:lclose` closes it.

## What you should see

| Line | Rule | Severity | Message |
|---|---|---|---|
| 4 | `duplicate_keys` | error | ``Duplicate key `name` (first on line 3)`` |
| 5 | `norway` | warning | `` `no` is the boolean false in YAML 1.1 (and to many tools); quote it if you mean the text `` |
| 6 | `norway` | warning | `on` is the boolean true |
| 7 | `numbers` | warning | `` `3.10` is the number 3.1; quote it if it's a version or needs its zeros `` |
| 8 | `numbers` | warning | `0755` is octal (493) in YAML 1.1 |
| 9 | `numbers` | warning | `1:30` is the number 90 in YAML 1.1 (base 60) |
| 11 | `colon_space` | warning | `` `image:nginx` is one string; add a space after `image:` if it's meant to be a key `` |
| 13 | `unused_anchor` | hint | `` `&base` isn't used by any alias `` |
| 15 | `unused_anchor` | hint | `&limits` isn't used: the alias on line 18 refers to the later `&limits` on line 17 |
| 17 | `duplicate_anchor` | warning | `&limits` is defined again |
| 19 | `undefined_alias` | error | `*nowhere` has no anchor |
| 21 | `indentation` | warning | Indented by 4; the rest of the file uses 2 |
| 22 | `trailing_space` | hint | Trailing whitespace |

## Fix some

1. Go to line 5 (`5G^`) and change `no` to `"no"`. The warning goes away: quoted, it's the text `no`.
2. Go to line 7 (`7G^`) and change `3.10` to `"3.10"`.
3. Go to line 11 (`11G^`) and add the missing space: `- image: nginx`.

## Files that don't parse

1. Open `playground/files/tabs.yaml` (`:e playground/files/tabs.yaml`).

   Line 3 is indented with a tab, which YAML doesn't allow. You get the `tabs` error on line 3, and a `syntax` error where the parser got lost.

2. Open `playground/files/broken.yaml`. Line 4 is indented by 3 spaces, so the file doesn't parse, and you get a `syntax` error.

The other checks keep running in files with a syntax error, and the winbar path still works, marked `(approx.)` where it's a guess (see [tutorial 1](01-where-you-are.md#a-file-that-doesnt-parse)).

## Turn checks off or change their severity

In your nvim-yaml options:

```lua
opts = {
  diagnostics = {
    rules = {
      trailing_space = false, -- off
      numbers = "error",      -- or "warn", "info", "hint"
    },
  },
}
```

`diagnostics = { enabled = false }` turns them all off. There's one more rule, `final_newline`, for a file without a newline at the end. It only fires when Neovim won't add one when it saves.

## With yaml-language-server

When yaml-language-server is attached, it reports syntax errors, duplicate keys, tabs and undefined aliases itself, so nvim-yaml leaves those four to it and you don't see each problem twice. The others are still nvim-yaml's. Tutorial 7 sets up the server.

Next: [Schemas](07-schemas.md).
