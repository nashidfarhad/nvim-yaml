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

local function buf_lines()
	return child.api.nvim_buf_get_lines(0, 0, -1, false)
end

local function has_msg(text)
	return child.messages():find(text, 1, true) ~= nil
end

local SAMPLE = {
	"defaults: &defaults",
	"  cpu: 100m",
	"  mem: 1Gi",
	"web:",
	"  <<: *defaults",
	"  port: 80",
	"worker:",
	"  resources: *defaults",
	"tags: [&t1 a, *t1]",
}

T["index"] = MiniTest.new_set()

T["index"]["resolves aliases to the closest anchor before them"] = function()
	child.yaml({ "a: &x 1", "b: *x", "c: &x 2", "d: *x", "e: *nope" })
	local targets = child.lua_get([[vim.tbl_map(function(al)
		local a = al.target and require('nvim-yaml.anchors').index(0).anchors[al.target]
		return al.name .. '@' .. (a and (a.row + 1) or 'none')
	end, require('nvim-yaml.anchors').index(0).aliases)]])
	eq(targets, { "x@1", "x@3", "nope@none" })
end

T["index"]["anchors don't cross documents"] = function()
	child.yaml({ "a: &x 1", "---", "b: *x" })
	eq(child.lua_get("require('nvim-yaml.anchors').index(0).aliases[1].target"), vim.NIL)
end

T["jump"] = MiniTest.new_set()

T["jump"]["goes from an alias to its anchor"] = function()
	child.g.mapleader = " "
	child.yaml(SAMPLE)
	at(8, 14)
	child.type_keys("<Space>ya")
	eq(pos(), { 1, 10 })
	child.type_keys("<C-o>")
	eq(pos(), { 8, 14 })
end

T["jump"]["finds the alias on the line when the cursor isn't on it"] = function()
	child.yaml(SAMPLE)
	at(5, 0)
	child.cmd("YamlAnchor")
	eq(pos(), { 1, 10 })
end

T["jump"]["works inside flow style"] = function()
	child.yaml(SAMPLE)
	at(9, 15)
	child.cmd("YamlAnchor")
	eq(pos(), { 1 + 8, 7 })
end

T["jump"]["explains undefined aliases"] = function()
	child.yaml({ "a: *missing" })
	at(1, 4)
	child.cmd("YamlAnchor")
	eq(has_msg("*missing has no anchor before it"), true)
end

T["aliases list"] = MiniTest.new_set()

T["aliases list"]["fills the quickfix list"] = function()
	child.yaml(SAMPLE)
	at(1, 12)
	child.cmd("YamlAliases")
	local qf = child.lua_get("vim.tbl_map(function(i) return { i.lnum, i.col, i.text } end, vim.fn.getqflist())")
	eq(qf, { { 5, 7, "<<: *defaults" }, { 8, 14, "resources: *defaults" } })
	eq(child.lua_get("vim.fn.getqflist({ title = 1 }).title"), "Aliases of &defaults")
end

T["aliases list"]["works from an alias too"] = function()
	child.yaml(SAMPLE)
	at(5, 8)
	child.cmd("YamlAliases")
	eq(#child.fn.getqflist(), 2)
end

T["aliases list"]["says when an anchor is unused"] = function()
	child.yaml({ "a: &lonely 1" })
	at(1, 4)
	child.cmd("YamlAliases")
	eq(has_msg("&lonely isn't used by any alias"), true)
end

T["rename"] = MiniTest.new_set()

T["rename"]["renames the anchor and its aliases in one undo step"] = function()
	child.yaml(SAMPLE)
	at(5, 8)
	child.cmd("YamlRenameAnchor base")
	eq(buf_lines()[1], "defaults: &base")
	eq(buf_lines()[5], "  <<: *base")
	eq(buf_lines()[8], "  resources: *base")
	eq(buf_lines()[9], "tags: [&t1 a, *t1]")
	child.type_keys("u")
	eq(buf_lines(), SAMPLE)
end

T["rename"]["only renames aliases of that definition"] = function()
	child.yaml({ "a: &x 1", "b: *x", "c: &x 2", "d: *x" })
	at(3, 4)
	child.cmd("YamlRenameAnchor y")
	eq(buf_lines(), { "a: &x 1", "b: *x", "c: &y 2", "d: *y" })
end

T["rename"]["refuses when it would change what an alias refers to"] = function()
	-- renaming b's &x to y would make c's *y refer to b instead of a
	child.yaml({ "a: &y 1", "b: &x 2", "c: *y" })
	at(2, 4)
	child.cmd("YamlRenameAnchor y")
	eq(buf_lines(), { "a: &y 1", "b: &x 2", "c: *y" })
	eq(has_msg("would change what *y on line 3 refers to"), true)
end

T["rename"]["allows reusing a name when no alias changes target"] = function()
	-- a's &x becomes &y; c's *y still refers to b's &y, which comes later and wins
	child.yaml({ "a: &x 1", "b: &y 2", "c: *y" })
	at(1, 4)
	child.cmd("YamlRenameAnchor y")
	eq(buf_lines(), { "a: &y 1", "b: &y 2", "c: *y" })
end

T["rename"]["rejects invalid names"] = function()
	child.yaml(SAMPLE)
	at(1, 12)
	child.cmd("YamlRenameAnchor has space")
	eq(buf_lines(), SAMPLE)
	eq(has_msg("isn't a valid anchor name"), true)
end

T["rename"]["prompts when no name is given"] = function()
	child.yaml(SAMPLE)
	child.lua("vim.ui.input = function(opts, cb) _G.prompt = opts.prompt; cb('cfg') end")
	at(1, 12)
	child.cmd("YamlRenameAnchor")
	eq(child.lua_get("_G.prompt"), "Rename &defaults to: ")
	eq(buf_lines()[1], "defaults: &cfg")
end

T["preview"] = MiniTest.new_set()

local function virt_lines()
	child.lua("require('nvim-yaml.anchors').refresh(0)")
	return child.lua_get([[(function()
		local ns = require('nvim-yaml.anchors').ns
		local out = {}
		for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, ns, 0, -1, { details = true })) do
			local text = table.concat(vim.tbl_map(function(c) return c[1] end, m[4].virt_text))
			out[#out + 1] = (m[2] + 1) .. ':' .. text
		end
		return out
	end)()]])
end

T["preview"]["shows what aliases refer to"] = function()
	child.yaml(SAMPLE)
	eq(virt_lines(), {
		"5:  *defaults → {cpu: 100m, mem: 1Gi}",
		"8:  *defaults → {cpu: 100m, mem: 1Gi}",
		"9:  *t1 → a",
	})
end

T["preview"]["flags undefined aliases and truncates long values"] = function()
	child.yaml({
		"long: &l {alpha: 1, beta: 2, gamma: 3, delta: 4, epsilon: 5, zeta: 6}",
		"x: *l",
		"y: *gone",
	})
	local v = virt_lines()
	eq(v[1], "2:  *l → {alpha: 1, beta: 2, gamma: 3, delta: 4,…}")
	eq(v[2], "3:  *gone → no anchor")
end

T["preview"]["updates after edits"] = function()
	child.yaml({ "a: &x 1", "b: *x" })
	child.lua("require('nvim-yaml.anchors').refresh(0)")
	child.type_keys("gg$", "r2")
	vim.uv.sleep(250)
	local marks = child.lua_get([[vim.tbl_map(function(m) return m[4].virt_text[1][1] end,
		vim.api.nvim_buf_get_extmarks(0, require('nvim-yaml.anchors').ns, 0, -1, { details = true }))]])
	eq(marks, { "  *x → 2" })
end

T["preview"]["can be turned off"] = function()
	child.lua("require('nvim-yaml').setup({ anchors = { virtual_text = false } })")
	child.yaml(SAMPLE)
	vim.uv.sleep(150)
	eq(#child.lua_get("vim.api.nvim_buf_get_extmarks(0, require('nvim-yaml.anchors').ns, 0, -1, {})"), 0)
end

return T
