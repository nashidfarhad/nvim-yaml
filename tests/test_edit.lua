local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child)

local function at(line, col)
	child.api.nvim_win_set_cursor(0, { line, col })
end

local function buf_lines()
	return child.api.nvim_buf_get_lines(0, 0, -1, false)
end

local function pos()
	return child.api.nvim_win_get_cursor(0)
end

local function messages()
	return child.messages()
end

local function has_error()
	return child.lua_get("require('nvim-yaml.ts').root(0):has_error()")
end

-- Smart newline -------------------------------------------------------------------

T["newline"] = MiniTest.new_set()

-- { lines, cursor line (1-based), typed after `o`/`A<CR>`, expected new line }
T["newline"]["cases"] = MiniTest.new_set({
	parametrize = {
		{ { "list:", "  - one" }, 2, "two", "  - two" },
		{ { "list:", "  - one  # note" }, 2, "two", "  - two" },
		{ { "a:" }, 1, "b: 1", "  b: 1" },
		{ { "  a:" }, 1, "b: 1", "    b: 1" },
		{ { "text: |" }, 1, "hello", "  hello" },
		{ { "text: >-" }, 1, "hello", "  hello" },
		{ { "base: &defaults" }, 1, "x: 1", "  x: 1" },
		{ { "items:", "  - name: a" }, 2, "value: 1", "    value: 1" },
		{ { "items:", "  - name:" }, 2, "first: 1", "      first: 1" },
		{ { "- - a" }, 1, "b", "  - b" },
		{ { "a: 1" }, 1, "b: 2", "b: 2" }, -- plain pair: unchanged behaviour
	},
})
T["newline"]["cases"]["o"] = function(lines, line, typed, expected)
	child.yaml(lines)
	at(line, 0)
	child.type_keys("o", typed, "<Esc>")
	eq(buf_lines()[line + 1], expected)
end
T["newline"]["cases"]["insert <CR>"] = function(lines, line, typed, expected)
	child.yaml(lines)
	at(line, 0)
	child.type_keys("A", "<CR>", typed, "<Esc>")
	eq(buf_lines()[line + 1], expected)
end

T["newline"]["<CR> on an empty dash removes it and dedents"] = function()
	child.yaml({ "list:", "  - one", "  - " })
	at(3, 0)
	child.type_keys("A", "<CR>", "next: 1", "<Esc>")
	eq(buf_lines(), { "list:", "  - one", "next: 1" })
end

T["newline"]["<CR> mid-line splits as usual"] = function()
	child.yaml({ "- one two" })
	at(1, 5)
	child.type_keys("i", "<CR>", "<Esc>")
	eq(buf_lines(), { "- one", "two" })
end

T["newline"]["is left alone in comments and block scalars"] = function()
	child.yaml({ "# - a comment", "text: |", "  - not a list" })
	at(1, 0)
	child.type_keys("o", "x", "<Esc>")
	eq(buf_lines()[2]:match("%- "), nil)
	at(4, 0)
	child.type_keys("o", "y", "<Esc>")
	eq(buf_lines()[5], "  y")
end

T["newline"]["stops Vim's YAML indent re-indenting on `:`, and restores it on detach"] = function()
	child.yaml({ "a:" })
	child.bo.indentkeys = "!^F,o,O,0#,0},0],<:>,0-"
	child.type_keys("A", "<Esc>")
	eq(child.bo.indentkeys:find("<:>", 1, true), nil)
	child.lua("require('nvim-yaml').detach(0)")
	eq(child.bo.indentkeys, "!^F,o,O,0#,0},0],<:>,0-")
end

T["newline"]["can be turned off"] = function()
	child.lua("require('nvim-yaml').setup({ keymaps = { open_below = false, insert_newline = false } })")
	child.yaml({ "list:", "  - one" })
	eq(child.fn.maparg("o", "n"), "")
	eq(child.fn.maparg("<CR>", "i"), "")
end

-- Reindent paste -------------------------------------------------------------------

T["paste"] = MiniTest.new_set()

local function paste(lines, line, reg, keys)
	child.yaml(lines)
	child.fn.setreg("a", reg, "V")
	at(line, 0)
	child.type_keys('"a', keys)
	return buf_lines()
end

T["paste"]["]p under key: goes one level in"] = function()
	eq(paste({ "spec:", "other: 1" }, 1, { "      replicas: 3", "      image: x" }, "]p"), {
		"spec:",
		"  replicas: 3",
		"  image: x",
		"other: 1",
	})
end

T["paste"]["]p keeps relative indentation"] = function()
	eq(paste({ "a:", "  b: 1" }, 2, { "c:", "    d: 1", "    e:", "        f: 2" }, "]p"), {
		"a:",
		"  b: 1",
		"  c:",
		"      d: 1",
		"      e:",
		"          f: 2",
	})
end

T["paste"]["]p after - key: value lines up with the key, or the dash for an item"] = function()
	eq(paste({ "env:", "  - name: A" }, 2, { "value: x" }, "]p"), { "env:", "  - name: A", "    value: x" })
	eq(paste({ "env:", "  - name: A" }, 2, { "- name: B" }, "]p"), { "env:", "  - name: A", "  - name: B" })
end

T["paste"]["]p of a list item below an item's last line adds the next item"] = function()
	child.yaml({ "dbs:", "  - name: a", "    port: 1", "  - name: b", "    port: 2", "z: 0" })
	child.fn.setreg('"', { "- name: c", "  port: 3" }, "V")
	at(3, 4)
	child.type_keys("]p")
	eq(
		buf_lines(),
		{ "dbs:", "  - name: a", "    port: 1", "  - name: c", "    port: 3", "  - name: b", "    port: 2", "z: 0" }
	)
	eq(has_error(), false)
	-- a mapping pasted there still lines up with the line (another key of the item)
	child.fn.setreg('"', { "host: x" }, "V")
	at(7, 4)
	child.type_keys("]p")
	eq(child.api.nvim_buf_get_lines(0, 7, 8, false), { "    host: x" })
end

T["paste"]["[p pastes at the current level"] = function()
	eq(paste({ "a:", "  b: 1" }, 2, { "x: 0" }, "[p"), { "a:", "  x: 0", "  b: 1" })
end

T["paste"]["converts tabs and takes a count"] = function()
	eq(paste({ "a:" }, 1, { "\tb: 1" }, "2]p"), { "a:", "  b: 1", "  b: 1" })
end

T["paste"]["charwise registers paste as usual"] = function()
	child.yaml({ "a: 1" })
	child.fn.setreg("a", "xyz", "v")
	at(1, 3)
	child.type_keys('"a', "]p")
	eq(buf_lines(), { "a: 1xyz" })
end

-- Move ----------------------------------------------------------------------------

T["move"] = MiniTest.new_set()

T["move"]["swaps a key with everything under it and its comments"] = function()
	child.yaml({ "# about a", "a:", "  x: 1", "", "# about b", "b: 2", "c: 3" })
	at(2, 0)
	child.type_keys("<M-j>")
	eq(buf_lines(), { "# about b", "b: 2", "", "# about a", "a:", "  x: 1", "c: 3" })
	eq(pos(), { 5, 0 })
	child.type_keys("<M-k>")
	eq(buf_lines(), { "# about a", "a:", "  x: 1", "", "# about b", "b: 2", "c: 3" })
	eq(pos(), { 2, 0 })
end

T["move"]["swaps list items (from the dash or a lone key on its line)"] = function()
	child.yaml({ "- one", "- two:", "    deep: 1", "- three" })
	at(2, 2)
	child.type_keys("<M-j>")
	eq(buf_lines(), { "- one", "- three", "- two:", "    deep: 1" })
	eq(pos(), { 3, 2 })
	at(3, 0)
	child.type_keys("<M-k>", "<M-k>")
	eq(buf_lines(), { "- two:", "    deep: 1", "- one", "- three" })
end

T["move"]["re-indents keys that share a line with a dash"] = function()
	child.yaml({ "- q: 1", "  r:", "    s: 2" })
	at(1, 2)
	child.type_keys("<M-j>")
	eq(buf_lines(), { "- r:", "    s: 2", "  q: 1" })
	eq(has_error(), false)
end

T["move"]["swaps flow elements"] = function()
	child.yaml({ "tags: [a, bb, c]" })
	at(1, 7)
	child.type_keys("<M-j>")
	eq(buf_lines(), { "tags: [bb, a, c]" })
	eq(pos(), { 1, 11 })
end

T["move"]["stops at the ends and takes a count"] = function()
	child.yaml({ "a: 1", "b: 2", "c: 3" })
	at(1, 0)
	child.type_keys("5<M-j>")
	eq(buf_lines(), { "b: 2", "c: 3", "a: 1" })
	eq(pos(), { 3, 0 })
end

T["move"]["is one undo step"] = function()
	child.yaml({ "a: 1", "b: 2" })
	at(1, 0)
	child.type_keys("<M-j>", "u")
	eq(buf_lines(), { "a: 1", "b: 2" })
end

-- :YamlSet ------------------------------------------------------------------------

T[":YamlSet"] = MiniTest.new_set()

T[":YamlSet"]["replaces an existing value"] = function()
	child.yaml({ "a:", "  b: 1", "  c: 2" })
	child.cmd("YamlSet a.b 42")
	eq(buf_lines(), { "a:", "  b: 42", "  c: 2" })
end

T[":YamlSet"]["replaces a block value"] = function()
	child.yaml({ "a:", "  b:", "    x: 1", "  c: 2" })
	child.cmd("YamlSet a.b none")
	eq(buf_lines(), { "a:", "  b: none", "  c: 2" })
end

T[":YamlSet"]["fills an empty value"] = function()
	child.yaml({ "a:", "b: 2" })
	child.cmd("YamlSet a hello")
	eq(buf_lines(), { "a: hello", "b: 2" })
end

T[":YamlSet"]["creates missing keys at the right indentation"] = function()
	child.yaml({ "a:", "  b: 1", "z: 0" })
	child.cmd("YamlSet a.c.d.e true")
	eq(buf_lines(), { "a:", "  b: 1", "  c:", "    d:", "      e: true", "z: 0" })
	eq(pos(), { 5, 6 })
end

T[":YamlSet"]["adds keys before the comment and blank lines that follow a mapping"] = function()
	child.yaml({ "a:", "  b: 1", "", "# about z", "z:", "  y: 2" })
	child.cmd("YamlSet a.c 3")
	eq(buf_lines(), { "a:", "  b: 1", "  c: 3", "", "# about z", "z:", "  y: 2" })
	child.cmd("YamlSet a.d.e 4")
	eq(buf_lines(), { "a:", "  b: 1", "  c: 3", "  d:", "    e: 4", "", "# about z", "z:", "  y: 2" })
end

T[":YamlSet"]["creates under an empty key"] = function()
	child.yaml({ "a:", "b: 2" })
	child.cmd("YamlSet a.x 1")
	eq(buf_lines(), { "a:", "  x: 1", "b: 2" })
end

T[":YamlSet"]["appends list items, including mappings"] = function()
	child.yaml({ "env:", "  - name: A", "    value: x" })
	child.cmd("YamlSet env[1].name B")
	eq(buf_lines(), { "env:", "  - name: A", "    value: x", "  - name: B" })
	child.cmd("YamlSet env[0].extra yes")
	eq(buf_lines(), { "env:", "  - name: A", "    value: x", "    extra: yes", "  - name: B" })
end

T[":YamlSet"]["quotes keys that need it"] = function()
	child.yaml({ "a: 1" })
	child.cmd('YamlSet b["x: y"] 2')
	eq(buf_lines(), { "a: 1", "b:", '  "x: y": 2' })
	child.cmd('YamlSet b["x.y"] 3') -- dots are fine in plain keys
	eq(buf_lines(), { "a: 1", "b:", '  "x: y": 2', "  x.y: 3" })
end

T[":YamlSet"]["works in an empty buffer"] = function()
	child.yaml({ "" })
	child.cmd("YamlSet a.b[0] x")
	eq(buf_lines(), { "a:", "  b:", "    - x" })
end

T[":YamlSet"]["edits the document at the cursor"] = function()
	child.yaml({ "a: 1", "---", "a: 2" })
	at(3, 0)
	child.cmd("YamlSet a 3")
	eq(buf_lines(), { "a: 1", "---", "a: 3" })
end

T[":YamlSet"]["explains what it can't do"] = function()
	local cases = {
		{ "a.b.c 1", "`a.b` is a scalar" },
		{ "list[5] x", "has 1 item; to add one use index [1]" },
		{ "flow.x 1", "flow style" },
		{ "a[0] 1", "is a mapping, not a list" },
		{ "a.", "invalid path" },
	}
	for _, case in ipairs(cases) do
		child.yaml({ "a:", "  b: 1", "list:", "  - one", "flow: {x: 1}" })
		MiniTest.expect.error(function()
			child.cmd("YamlSet " .. case[1])
		end, vim.pesc(case[2]))
		eq(buf_lines(), { "a:", "  b: 1", "list:", "  - one", "flow: {x: 1}" })
	end
end

T[":YamlSet"]["completes existing paths"] = function()
	child.yaml({ "spec:", "  replicas: 1", "  template:", "    name: x" })
	eq(child.fn.getcompletion("YamlSet spec.t", "cmdline"), { "spec.template", "spec.template.name" })
end

-- Flow ↔ block -----------------------------------------------------------------

T["flow/block"] = MiniTest.new_set()

local function toggle_flow(lines, line, col)
	child.yaml(lines)
	at(line, col)
	child.cmd("YamlToggleFlow")
	return buf_lines()
end

T["flow/block"]["block mapping → flow and back"] = function()
	local block = { "a:", "  b: 1", "  c:", "    - x", "    - y: 2", "z: 0" }
	eq(toggle_flow(block, 1, 0), { "a: {b: 1, c: [x, {y: 2}]}", "z: 0" })
	child.cmd("YamlToggleFlow")
	eq(buf_lines(), block)
end

T["flow/block"]["a block followed by comment lines converts, and the comments stay"] = function()
	local block = { "a:", "  b: 1", "  c: 2", "", "# about z", "z: 0" }
	eq(toggle_flow(block, 1, 0), { "a: {b: 1, c: 2}", "", "# about z", "z: 0" })
	child.cmd("YamlToggleFlow")
	eq(buf_lines(), block)
	-- a comment inside the block is still kept by refusing
	eq(toggle_flow({ "a:", "  b: 1 # one", "  c: 2", "# about z", "z: 0" }, 1, 0)[2], "  b: 1 # one")
	eq(messages():find("comments inside would be lost", 1, true) ~= nil, true)
end

T["flow/block"]["cursor inside a flow collection converts that collection"] = function()
	eq(toggle_flow({ "a: {x: 1, y: 2}" }, 1, 5), { "a:", "  x: 1", "  y: 2" })
end

T["flow/block"]["list items convert compactly"] = function()
	local block = { "- a: 1", "  b: 2", "- c" }
	eq(toggle_flow({ "- {a: 1, b: 2}", "- c" }, 1, 3), block)
	child.cmd("YamlToggleFlow")
	eq(buf_lines(), { "- {a: 1, b: 2}", "- c" })
end

T["flow/block"]["the whole document"] = function()
	eq(toggle_flow({ "[1, 2, {k: v}]" }, 1, 1), { "- 1", "- 2", "- k: v" })
end

T["flow/block"]["keeps anchors and tags"] = function()
	local block = { "a: &base", "  x: 1" }
	eq(toggle_flow(block, 1, 0), { "a: &base {x: 1}" })
	child.cmd("YamlToggleFlow")
	eq(buf_lines(), block)
end

T["flow/block"]["quotes plain values that flow style can't hold"] = function()
	eq(toggle_flow({ "a:", "  b: x, y", "  c: [ok]" }, 1, 0), { 'a: {b: "x, y", c: [ok]}' })
end

T["flow/block"]["refuses to lose comments or block scalars"] = function()
	local with_comment = { "a:", "  # note", "  b: 1" }
	eq(toggle_flow(with_comment, 1, 0), with_comment)
	eq(messages():find("comments inside would be lost", 1, true) ~= nil, true)
	local with_block = { "a:", "  b: |", "    text" }
	eq(toggle_flow(with_block, 1, 0), with_block)
	eq(messages():find("block scalar", 1, true) ~= nil, true)
end

T["flow/block"]["refuses nested flow and empty collections"] = function()
	eq(toggle_flow({ "a: {x: [1, 2]}" }, 1, 11), { "a: {x: [1, 2]}" })
	eq(messages():find("inside another flow collection", 1, true) ~= nil, true)
	eq(toggle_flow({ "a: {}" }, 1, 3), { "a: {}" })
end

-- Quotes ----------------------------------------------------------------------------

T["quotes"] = MiniTest.new_set()

local function cycle_quote(lines, line, col, n)
	child.yaml(lines)
	local out = {}
	for _ = 1, n do
		at(line, col)
		child.cmd("YamlCycleQuote")
		out[#out + 1] = buf_lines()[line]
	end
	return out
end

T["quotes"]["plain → double → single → plain"] = function()
	eq(
		cycle_quote({ "name: hello world" }, 1, 7, 3),
		{ 'name: "hello world"', "name: 'hello world'", "name: hello world" }
	)
end

T["quotes"]["escapes safely"] = function()
	eq(cycle_quote({ [[say: "it's \"x\""]] }, 1, 6, 2), { [[say: 'it''s "x"']], [[say: it's "x"]] })
end

T["quotes"]["doesn't unquote a string into a number or bool"] = function()
	eq(cycle_quote({ "port: '8080'" }, 1, 7, 1), { 'port: "8080"' })
	eq(messages():find("would no longer be a string", 1, true) ~= nil, true)
	eq(cycle_quote({ 'enabled: "no"' }, 1, 10, 1), { "enabled: 'no'" })
	eq(cycle_quote({ "enabled: 'no'" }, 1, 10, 1), { 'enabled: "no"' })
end

T["quotes"]["skips single quotes for control characters"] = function()
	eq(cycle_quote({ [[a: "x\ty"]] }, 1, 4, 1), { [[a: "x\ty"]] })
end

T["quotes"]["works on keys and inside flow style"] = function()
	eq(cycle_quote({ "key: 1" }, 1, 0, 1), { '"key": 1' })
	eq(cycle_quote({ "a: ['x,y']" }, 1, 5, 2), { 'a: ["x,y"]', "a: ['x,y']" })
end

-- Multiline strings ----------------------------------------------------------------

T["multiline"] = MiniTest.new_set()

T["multiline"]["quoted → | → > → back, keeping the value"] = function()
	child.yaml({ 'msg: "line one\\nline two\\n"', "next: 1" })
	local function value()
		return child.lua_get([[(function()
			local p = require('nvim-yaml.path')
			local _, v = p.find(0, { 'msg' })
			local c = require('nvim-yaml.ts').content(v)
			if c:type() == 'block_scalar' then
				local lines = vim.split(vim.treesitter.get_node_text(c, 0), '\n')
				return require('nvim-yaml.scalar').block_value(lines, 0)
			end
			return require('nvim-yaml.ts').scalar_text(c, 0)
		end)()]])
	end
	local original = value()
	eq(original, "line one\nline two\n")

	at(1, 6)
	child.cmd("YamlCycleMultiline")
	eq(buf_lines(), { "msg: |", "  line one", "  line two", "next: 1" })
	eq(value(), original)

	at(1, 6)
	child.cmd("YamlCycleMultiline")
	eq(buf_lines(), { "msg: >", "  line one", "", "  line two", "next: 1" })
	eq(value(), original)

	at(1, 6)
	child.cmd("YamlCycleMultiline")
	eq(buf_lines(), { 'msg: "line one\\nline two\\n"', "next: 1" })
end

T["multiline"]["chomping follows trailing newlines"] = function()
	child.yaml({ "a: hello" })
	at(1, 4)
	child.cmd("YamlCycleMultiline")
	eq(buf_lines(), { "a: |-", "  hello" })
	at(1, 3)
	child.cmd("YamlCycleMultiline")
	child.cmd("YamlCycleMultiline")
	eq(buf_lines(), { "a: hello" })
end

T["multiline"]["keeps the trailing blank lines of |+"] = function()
	child.yaml({ 'a: "x\\n\\n\\n"', "b: 1" })
	at(1, 4)
	child.cmd("YamlCycleMultiline")
	eq(buf_lines(), { "a: |+", "  x", "", "", "b: 1" })
	child.cmd("YamlCycleMultiline")
	eq(buf_lines(), { "a: >+", "  x", "", "", "b: 1" })
	child.cmd("YamlCycleMultiline")
	eq(buf_lines(), { 'a: "x\\n\\n\\n"', "b: 1" })
end

T["multiline"]["moves a trailing comment to the header"] = function()
	child.yaml({ "a: hello  # greeting" })
	at(1, 4)
	child.cmd("YamlCycleMultiline")
	eq(buf_lines(), { "a: |-  # greeting", "  hello" })
	child.cmd("YamlCycleMultiline")
	child.cmd("YamlCycleMultiline")
	eq(buf_lines(), { "a: hello  # greeting" })
end

T["multiline"]["list items indent under the dash"] = function()
	child.yaml({ '- "a\\nb"' })
	at(1, 3)
	child.cmd("YamlCycleMultiline")
	eq(buf_lines(), { "- |-", "  a", "  b" })
end

T["multiline"]["refuses keys, flow style and leading spaces"] = function()
	local cases = {
		{ { "key: 1" }, 1, 0, "keys can't be block scalars" },
		{ { "a: [x]" }, 1, 4, "inside flow style" },
		{ { 'a: "  indented"' }, 1, 4, "starts with a space" },
	}
	for _, case in ipairs(cases) do
		child.yaml(case[1])
		at(case[2], case[3])
		child.cmd("YamlCycleMultiline")
		eq(buf_lines(), case[1])
		eq(messages():find(case[4], 1, true) ~= nil, true)
	end
end

-- Keymaps -------------------------------------------------------------------------

T["keymaps"] = function()
	child.g.mapleader = " "
	child.yaml({ "a: {x: 1}" })
	at(1, 0)
	child.type_keys(" yt")
	eq(buf_lines(), { "a:", "  x: 1" })
	at(2, 5)
	child.type_keys(" yq")
	eq(buf_lines(), { "a:", '  x: "1"' })
	at(2, 6)
	child.type_keys(" ym")
	eq(buf_lines(), { "a:", "  x: |-", "    1" })
end

return T
