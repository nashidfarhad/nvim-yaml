local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child)

-- Pure functions run in the test process itself.
local path = require("nvim-yaml.path")

T["format()"] = MiniTest.new_set({
	parametrize = {
		{ { "a", "b", 0, "c" }, "dot", "a.b[0].c" },
		{ { "a", "b", 0, "c" }, "jq", ".a.b[0].c" },
		{ { "a", "b", 0, "c" }, "bracket", '["a"]["b"][0]["c"]' },
		{ { 0, "k" }, "dot", "[0].k" },
		{ { 0, "k" }, "jq", ".[0].k" },
		{ {}, "dot", "" },
		{ {}, "jq", "." },
		{ { "a", "c.d" }, "dot", 'a["c.d"]' },
		{ { "c.d" }, "dot", '["c.d"]' },
		{ { "with space" }, "dot", '["with space"]' },
		{ { 'say "hi"' }, "dot", '["say \\"hi\\""]' },
		{ { "" }, "dot", '[""]' },
		{ { "kebab-case" }, "dot", "kebab-case" },
		{ { "kebab-case" }, "jq", '.["kebab-case"]' },
		{ { "123" }, "jq", '.["123"]' },
		{ { "tab\tkey" }, "jq", '.["tab\\tkey"]' },
	},
})
T["format()"]["formats segments"] = function(segs, fmt, expected)
	eq(path.format(segs, fmt), expected)
end

T["parse()"] = MiniTest.new_set({
	parametrize = {
		{ "a.b[0].c", { "a", "b", 0, "c" } },
		{ ".a.b[0].c", { "a", "b", 0, "c" } },
		{ '["a"]["b"][0]["c"]', { "a", "b", 0, "c" } },
		{ '.a["c.d"]', { "a", "c.d" } },
		{ "a['it''s']", { "a", "it's" } },
		{ '."quoted".x', { "quoted", "x" } },
		{ "[0].k", { 0, "k" } },
		{ ".[0][1]", { 0, 1 } },
		{ ".", {} },
		{ "", {} },
		{ "kebab-case.x", { "kebab-case", "x" } },
		{ '["say \\"hi\\""]', { 'say "hi"' } },
	},
})
T["parse()"]["parses paths"] = function(str, expected)
	eq(path.parse(str), expected)
end

T["parse()"]["rejects invalid paths"] = function()
	for _, bad in ipairs({ "a[", "a[x]", 'a["open', "a.", "a[0" }) do
		local res, err = path.parse(bad)
		eq(res, nil)
		eq(type(err), "string")
	end
end

T["parse()"]["round-trips format() in every format"] = function()
	local cases = {
		{ "a", "b", 0, "c" },
		{ 0, "k", 2 },
		{ "c.d", "with space", 'q"uote', "" },
		{ "kebab-case", "tab\tkey" },
	}
	for _, segs in ipairs(cases) do
		for _, fmt in ipairs({ "dot", "jq", "bracket" }) do
			eq(path.parse(path.format(segs, fmt)), segs)
		end
	end
end

-- Path at the cursor, in a real buffer. { fixture, line, col (0-based), expected dot path }
T["at cursor"] = MiniTest.new_set({
	parametrize = {
		{ "basic.yaml", 1, 0, "" }, -- comment before the document
		{ "basic.yaml", 2, 0, "a" },
		{ "basic.yaml", 3, 2, "a.b" },
		{ "basic.yaml", 3, 5, "a.b" },
		{ "basic.yaml", 3, 0, "a.b" }, -- cursor in indentation snaps to the first non-blank
		{ "basic.yaml", 4, 8, 'a["c.d"]' },
		{ "basic.yaml", 5, 3, "a.list" },
		{ "basic.yaml", 6, 4, "a.list[0]" },
		{ "basic.yaml", 6, 6, "a.list[0]" },
		{ "basic.yaml", 7, 6, "a.list[1].q" },
		{ "basic.yaml", 8, 14, "a.list[1].r" },
		{ "basic.yaml", 9, 4, "a.list[2]" },
		{ "basic.yaml", 10, 9, "a.list[2][0]" },
		{ "basic.yaml", 11, 2, "a.flow" },
		{ "basic.yaml", 11, 12, "a.flow.x" },
		{ "basic.yaml", 11, 22, "a.flow.y[1]" },
		{ "basic.yaml", 12, 5, "a.complex" },
		{ "basic.yaml", 13, 5, "a.complex" },
		{ "basic.yaml", 14, 2, "a.e" },
		{ "basic.yaml", 16, 5, "a.blk" },
		{ "basic.yaml", 18, 4, "z" },
		{ "multidoc.yaml", 2, 0, "first" },
		{ "multidoc.yaml", 4, 2, "[0]" },
		{ "multidoc.yaml", 5, 5, "[1].k" },
		{ "multidoc.yaml", 9, 0, "name" },
		{ "multidoc.yaml", 11, 4, "nested.deep" },
		{ "edge.yaml", 1, 0, '["quoted \\"key\\""]' },
		{ "edge.yaml", 2, 0, "it's" },
		{ "edge.yaml", 3, 0, '["with space"]' },
		{ "edge.yaml", 4, 0, '["tab\\tkey"]' },
		{ "edge.yaml", 5, 0, "123" },
		{ "edge.yaml", 8, 16, "seq_of_pairs[0].a" },
		{ "edge.yaml", 8, 21, "seq_of_pairs[1]" },
		{ "edge.yaml", 9, 5, '[""]' },
	},
})
T["at cursor"]["gives the path"] = function(fixture, line, col, expected)
	child.open(fixture)
	eq(child.path_at(line, col), expected)
end

T["at cursor (other)"] = MiniTest.new_set()

T["at cursor (other)"]["uses the requested format"] = function()
	child.open("basic.yaml")
	eq(child.path_at(7, 6, "jq"), ".a.list[1].q")
	eq(child.path_at(4, 2, "bracket"), '["a"]["c.d"]')
end

T["at cursor (other)"]["follows edits"] = function()
	child.yaml({ "a:", "  b: 1" })
	eq(child.path_at(2, 2), "a.b")
	child.type_keys("gg0", "rx")
	eq(child.api.nvim_buf_get_lines(0, 0, 1, false)[1], "x:")
	eq(child.path_at(2, 2), "x.b")
end

T["parse errors"] = MiniTest.new_set()

T["parse errors"]["fall back to indentation and say so"] = function()
	child.open("broken.yaml")
	child.api.nvim_win_set_cursor(0, { 3, 8 })
	eq(child.lua_get("{ require('nvim-yaml').get_path() }"), { "a.c", true })
end

T["parse errors"]["don't affect paths outside the error"] = function()
	child.open("broken.yaml")
	child.api.nvim_win_set_cursor(0, { 6, 8 })
	eq(child.lua_get("{ require('nvim-yaml').get_path() }"), { "a.d[1].f", false })
end

T["parse errors"]["from_indent() handles keys and list items"] = function()
	child.yaml({ "root:", "  items:", "    - name: a", "    - name: b", "      sub:", "        deep: [oops" })
	local segs = child.lua_get("require('nvim-yaml.path').from_indent(0, 5)")
	eq(segs, { "root", "items", 1, "sub", "deep" })
end

T["leaves()"] = MiniTest.new_set()

T["leaves()"]["lists every leaf with a preview"] = function()
	child.open("basic.yaml")
	local leaves = child.lua_get([[vim.tbl_map(function(l)
		return l.path .. " = " .. l.preview
	end, require('nvim-yaml.path').leaves(0))]])
	eq(leaves, {
		"a.b = 1",
		'a["c.d"] = x',
		"a.list[0] = p",
		"a.list[1].q = 2",
		"a.list[1].r = 3",
		"a.list[2][0] = nested",
		"a.flow.x = 1",
		"a.flow.y[0] = 1",
		"a.flow.y[1] = 2",
		"a.complex = val",
		"a.e = ",
		"a.blk = | text…",
		"z = *anc",
	})
end

T["leaves()"]["records the document of each leaf"] = function()
	child.open("multidoc.yaml")
	local docs = child.lua_get([[vim.tbl_map(function(l)
		return l.doc .. ":" .. l.path
	end, require('nvim-yaml.path').leaves(0))]])
	eq(docs, { "1:first", "2:[0]", "2:[1].k", "3:name", "3:nested.deep" })
end

T["leaves()"]["empty collections are leaves"] = function()
	child.open("edge.yaml")
	local leaves = child.lua_get([[vim.tbl_map(function(l)
		return l.path .. " = " .. l.preview
	end, require('nvim-yaml.path').leaves(0))]])
	eq(vim.tbl_contains(leaves, "empty_map = {}"), true)
	eq(vim.tbl_contains(leaves, "empty_list = []"), true)
	eq(vim.tbl_contains(leaves, "seq_of_pairs[0].a = 1"), true)
end

T["find()"] = MiniTest.new_set()

T["find()"]["finds every leaf at its own row (round trip)"] = function()
	for _, fixture in ipairs({ "basic.yaml", "multidoc.yaml", "edge.yaml" }) do
		child.open(fixture)
		local mismatches = child.lua_get([[(function()
			local p = require('nvim-yaml.path')
			local bad = {}
			for _, l in ipairs(p.leaves(0)) do
				local node = p.find(0, l.segments, l.doc)
				local row = node and select(1, node:start())
				if row ~= l.row then bad[#bad + 1] = l.path end
			end
			return bad
		end)()]])
		eq(mismatches, {})
	end
end

T["find()"]["returns nil for missing paths"] = function()
	child.open("basic.yaml")
	eq(child.lua_get("require('nvim-yaml.path').find(0, { 'a', 'nope' }) == nil"), true)
	eq(child.lua_get("require('nvim-yaml.path').find(0, { 'a', 'list', 9 }) == nil"), true)
	eq(child.lua_get("require('nvim-yaml.path').find(0, { 'a', 'b', 'deeper' }) == nil"), true)
end

return T
