local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child)

local function at(line, col)
	child.api.nvim_win_set_cursor(0, { line, col })
end

local function pos()
	return child.api.nvim_win_get_cursor(0)
end

-- { start {line, col}, keys, expected {line, col} } on tests/fixtures/basic.yaml
local function cases(list)
	return MiniTest.new_set({ parametrize = list })
end

T["]k / [k"] = cases({
	{ { 3, 2 }, "]k", { 4, 2 } },
	{ { 3, 0 }, "]k", { 4, 2 } }, -- from the indentation
	{ { 3, 2 }, "3]k", { 11, 2 } },
	{ { 3, 2 }, "99]k", { 15, 2 } }, -- as far as possible
	{ { 15, 2 }, "]k", { 15, 2 } }, -- last key: stays
	{ { 4, 2 }, "[k", { 3, 2 } },
	{ { 3, 5 }, "[k", { 3, 2 } }, -- inside a pair: start of its key first
	{ { 3, 2 }, "[k", { 3, 2 } }, -- first key: stays
	{ { 7, 6 }, "]k", { 8, 6 } }, -- keys of a mapping inside a list item
	{ { 11, 9 }, "]k", { 11, 15 } }, -- flow mapping
	{ { 2, 0 }, "]k", { 18, 0 } }, -- top level
	{ { 6, 6 }, "]k", { 11, 2 } }, -- inside a list: siblings of the key that owns it
})
T["]k / [k"]["move between sibling keys"] = function(start, keys, expected)
	child.open("basic.yaml")
	at(start[1], start[2])
	child.type_keys(keys)
	eq(pos(), expected)
end

T["]- / [-"] = cases({
	{ { 6, 4 }, "]-", { 7, 4 } },
	{ { 6, 6 }, "2]-", { 9, 4 } },
	{ { 9, 4 }, "]-", { 9, 4 } }, -- last item: stays
	{ { 8, 6 }, "[-", { 7, 4 } }, -- inside an item: its dash first
	{ { 7, 4 }, "[-", { 6, 4 } },
	{ { 10, 8 }, "[-", { 10, 6 } }, -- nested list
	{ { 11, 19 }, "]-", { 11, 22 } }, -- flow sequence
	{ { 3, 2 }, "]-", { 3, 2 } }, -- not in a list: stays
})
T["]- / [-"]["move between list items"] = function(start, keys, expected)
	child.open("basic.yaml")
	at(start[1], start[2])
	child.type_keys(keys)
	eq(pos(), expected)
end

T["[u"] = cases({
	{ { 3, 5 }, "[u", { 2, 0 } },
	{ { 7, 6 }, "[u", { 5, 2 } }, -- `- q: 2`: skips its own dash on the same line
	{ { 8, 6 }, "[u", { 7, 4 } }, -- `r` belongs to the item on the line above
	{ { 10, 8 }, "[u", { 9, 4 } },
	{ { 10, 8 }, "2[u", { 5, 2 } },
	{ { 10, 8 }, "9[u", { 2, 0 } }, -- as far as possible
	{ { 11, 22 }, "[u", { 11, 15 } }, -- flow: the enclosing key
	{ { 2, 0 }, "[u", { 2, 0 } }, -- top level: stays
})
T["[u"]["goes to the parent"] = function(start, keys, expected)
	child.open("basic.yaml")
	at(start[1], start[2])
	child.type_keys(keys)
	eq(pos(), expected)
end

T["]u"] = cases({
	{ { 2, 0 }, "]u", { 3, 2 } },
	{ { 5, 2 }, "]u", { 6, 4 } }, -- into a list
	{ { 7, 4 }, "]u", { 7, 6 } }, -- from a dash to the first key on the same line
	{ { 2, 0 }, "3]u", { 3, 2 } }, -- a → b, and b has no children: stops there
	{ { 5, 2 }, "2]u", { 6, 4 } }, -- list → [0], which is a scalar
	{ { 11, 2 }, "]u", { 11, 9 } }, -- flow
	{ { 3, 2 }, "]u", { 3, 2 } }, -- scalar value: stays
})
T["]u"]["goes to the first child"] = function(start, keys, expected)
	child.open("basic.yaml")
	at(start[1], start[2])
	child.type_keys(keys)
	eq(pos(), expected)
end

T["other"] = MiniTest.new_set()

T["other"]["parent from a blank line goes to the block's key"] = function()
	child.yaml({ "a:", "  b: 1", "", "  c: 2" })
	at(3, 0)
	child.type_keys("[u")
	eq(pos(), { 1, 0 })
end

T["other"]["add to the jumplist"] = function()
	child.open("basic.yaml")
	at(3, 2)
	child.type_keys("]k", "]k")
	child.type_keys("<C-o>")
	eq(pos(), { 4, 2 })
end

T["other"]["work in visual mode"] = function()
	child.open("basic.yaml")
	at(3, 2)
	child.type_keys("v", "]k", "<Esc>")
	eq(child.fn.getpos("'<"), { 0, 3, 3, 0 })
	eq(child.fn.getpos("'>"), { 0, 4, 3, 0 })
end

T["other"]["work with operators"] = function()
	child.yaml({ "a:", "  b: 1", "  c: 2", "  d: 3" })
	at(2, 2)
	child.type_keys("d]k")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "a:", "  c: 2", "  d: 3" })
	child.type_keys(".")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "a:", "  d: 3" })
end

T["other"]["can be remapped or removed"] = function()
	child.lua("require('nvim-yaml').setup({ keymaps = { next_key = '<C-n>', prev_key = false } })")
	child.open("basic.yaml")
	at(3, 2)
	child.type_keys("<C-n>")
	eq(pos(), { 4, 2 })
	eq(child.fn.maparg("[k", "n"), "")
end

return T
