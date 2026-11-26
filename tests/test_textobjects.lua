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

---Select `obj` in Visual mode from (line, col) and describe the selection:
---"L<from>-<to>" when linewise, else the selected text with newlines as ⏎.
local function sel(line, col, obj)
	at(line, col)
	child.type_keys("v", obj, "<Esc>")
	local mode = child.fn.visualmode()
	local s, e = child.fn.getpos("'<"), child.fn.getpos("'>")
	if mode == "V" then
		return ("L%d-%d"):format(s[2], e[2])
	end
	local text = child.api.nvim_buf_get_text(0, s[2] - 1, s[3] - 1, e[2] - 1, e[3], {})
	return table.concat(text, "⏎")
end

-- { line, col, object, expected } on tests/fixtures/basic.yaml
T["selection"] = MiniTest.new_set({
	parametrize = {
		-- keys
		{ 3, 5, "ik", "b" },
		{ 3, 5, "ak", "b:" },
		{ 4, 8, "ik", '"c.d"' },
		{ 12, 4, "ak", "complex⏎  :" }, -- explicit `? key`: through its `:` line
		-- values
		{ 3, 2, "iv", "1" },
		{ 3, 2, "av", " 1" },
		{ 8, 6, "iv", "3" },
		{ 8, 6, "av", " &anc 3" }, -- includes the anchor
		{ 11, 3, "iv", "{x: 1, y: [1, 2]}" },
		{ 15, 2, "iv", "L16-17" }, -- block scalar: its content lines
		{ 15, 2, "av", " |⏎    text⏎    more" }, -- and the indicator
		{ 5, 2, "iv", "L6-10" }, -- block sequence below its key
		{ 5, 2, "av", "L6-10" },
		{ 7, 4, "iv", "q: 2⏎      r: &anc 3" }, -- item value starting after the dash
		-- pairs
		{ 3, 5, "iy", "L3-3" },
		{ 5, 2, "iy", "L5-10" },
		{ 7, 6, "iy", "q: 2" }, -- shares its line with a dash: charwise
		{ 11, 12, "iy", "x: 1" },
		{ 11, 12, "ay", "x: 1, " }, -- flow: with the comma after it
		{ 11, 20, "ay", ", y: [1, 2]" }, -- last in flow: with the comma before it
		-- items
		{ 6, 6, "ii", "p" },
		{ 6, 6, "ai", "L6-6" },
		{ 7, 4, "ai", "L7-8" },
		{ 10, 8, "ii", "nested" },
		{ 11, 19, "ii", "1" },
		{ 11, 19, "ai", "1, " },
		{ 11, 22, "ai", ", 2" },
		-- collections
		{ 3, 2, "im", "L3-17" },
		{ 3, 2, "am", "L2-17" }, -- with the key line that owns it
		{ 6, 6, "im", "L6-10" },
		{ 6, 6, "2im", "L3-17" }, -- a count goes up levels
		{ 11, 12, "im", "x: 1, y: [1, 2]" },
		{ 11, 12, "am", "{x: 1, y: [1, 2]}" },
		{ 11, 19, "im", "1, 2" },
		{ 18, 0, "im", "L2-18" }, -- top level
	},
})
T["selection"]["selects the object"] = function(line, col, obj, expected)
	child.open("basic.yaml")
	eq(sel(line, col, obj), expected)
end

T["comments"] = MiniTest.new_set()

T["comments"]["ay includes the comment lines above"] = function()
	child.yaml({ "a:", "  # about b", "  # more", "  b: 1", "  c: 2" })
	eq(sel(4, 2, "ay"), "L2-4")
	eq(sel(4, 2, "iy"), "L4-4")
end

T["comments"]["iy keeps trailing comments on its last line"] = function()
	child.yaml({ "a: 1  # note", "b: 2" })
	eq(sel(1, 0, "iy"), "L1-1")
end

T["operators"] = MiniTest.new_set()

T["operators"]["day deletes a key with everything under it"] = function()
	child.yaml({ "a:", "  b:", "    c: 1", "    d: 2", "  e: 3" })
	at(2, 2)
	child.type_keys("day")
	eq(buf_lines(), { "a:", "  e: 3" })
end

T["operators"]["civ changes inside quotes"] = function()
	child.yaml({ 'name: "old value"' })
	at(1, 0)
	child.type_keys("civ", "new", "<Esc>")
	eq(buf_lines(), { 'name: "new"' })
end

T["operators"]["dav leaves the key"] = function()
	child.yaml({ "a: &x 1", "b: 2" })
	at(1, 0)
	child.type_keys("dav")
	eq(buf_lines(), { "a:", "b: 2" })
end

T["operators"]["dai removes a list item and repeats with ."] = function()
	child.yaml({ "list:", "  - one", "  - two", "  - three" })
	at(2, 4)
	child.type_keys("dai")
	eq(buf_lines(), { "list:", "  - two", "  - three" })
	child.type_keys(".")
	eq(buf_lines(), { "list:", "  - three" })
end

T["operators"]["dai in a flow list keeps the commas right"] = function()
	child.yaml({ "tags: [a, b, c]" })
	at(1, 10)
	child.type_keys("dai")
	eq(buf_lines(), { "tags: [a, c]" })
	at(1, 10)
	child.type_keys("dai")
	eq(buf_lines(), { "tags: [a]" })
end

T["operators"]["yik yanks the key"] = function()
	child.yaml({ "  some_key: value" })
	at(1, 12)
	child.type_keys("yik")
	eq(child.fn.getreg('"'), "some_key")
end

T["operators"]["no match cancels the operator"] = function()
	child.yaml({ "a:", "b: 2" })
	at(1, 0)
	child.type_keys("civ") -- `a` has no value
	eq(child.api.nvim_get_mode().mode, "n")
	eq(buf_lines(), { "a:", "b: 2" })
end

T["operators"]["no match keeps the visual selection"] = function()
	child.yaml({ "a:", "b: 2" })
	at(1, 0)
	child.type_keys("v", "iv")
	eq(child.api.nvim_get_mode().mode, "v")
end

T["config"] = MiniTest.new_set()

T["config"]["letters can be changed or removed"] = function()
	child.lua("require('nvim-yaml').setup({ keymaps = { textobjects = { pair = 'p', item = false } } })")
	child.open("basic.yaml")
	eq(sel(3, 5, "ip"), "L3-3")
	eq(child.fn.maparg("ii", "o"), "")
	eq(child.fn.maparg("iy", "o"), "")
	eq(child.fn.maparg("ik", "o") ~= "", true)
end

T["config"]["textobjects = false removes them all"] = function()
	child.lua("require('nvim-yaml').setup({ keymaps = { textobjects = false } })")
	child.open("basic.yaml")
	for _, lhs in ipairs({ "ik", "av", "iy", "ai", "im" }) do
		eq(child.fn.maparg(lhs, "x"), "")
	end
	eq(child.fn.maparg("]k", "n") ~= "", true)
end

T["config"]["invalid letters are rejected"] = function()
	local err =
		child.lua_get("select(2, pcall(require('nvim-yaml').setup, { keymaps = { textobjects = { key = 'kk' } } }))")
	eq(err:find("keymaps.textobjects.key", 1, true) ~= nil, true)
end

return T
