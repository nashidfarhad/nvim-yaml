local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child)

local function float_lines()
	return child.lua_get([[(function()
		for _, w in ipairs(vim.api.nvim_list_wins()) do
			if vim.api.nvim_win_get_config(w).relative ~= '' then
				return vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, -1, false)
			end
		end
	end)()]])
end

T[":YamlPeek"] = MiniTest.new_set()

T[":YamlPeek"]["shows the value at a path without moving"] = function()
	child.open("basic.yaml")
	child.api.nvim_win_set_cursor(0, { 18, 0 })
	child.cmd("YamlPeek a.list[1]")
	eq(float_lines(), { "# a.list[1]  (line 7)", "- q: 2", "  r: &anc 3" })
	eq(child.api.nvim_win_get_cursor(0), { 18, 0 })
end

T[":YamlPeek"]["shows a key with its block"] = function()
	child.open("basic.yaml")
	child.cmd("YamlPeek a.flow")
	eq(float_lines(), { "# a.flow  (line 11)", "flow: {x: 1, y: [1, 2]}" })
	child.cmd("YamlPeek a.blk")
	eq(float_lines(), { "# a.blk  (line 15)", "blk: |", "  text", "  more" })
end

T[":YamlPeek"]["uses the document at the cursor"] = function()
	child.open("multidoc.yaml")
	child.api.nvim_win_set_cursor(0, { 9, 0 })
	child.cmd("YamlPeek nested.deep")
	eq(float_lines(), { "# nested.deep  (line 11)", "deep: true" })
end

T[":YamlPeek"]["says when the path isn't there"] = function()
	child.open("basic.yaml")
	child.cmd("YamlPeek a.nope")
	eq(float_lines(), vim.NIL)
	eq(child.messages():find("`a.nope` isn't in this document", 1, true) ~= nil, true)
end

T[":YamlPeek"]["completes paths, and the keymap starts the command"] = function()
	child.open("basic.yaml")
	eq(
		child.fn.getcompletion("YamlPeek a.l", "cmdline"),
		{ "a.list", "a.list[0]", "a.list[1]", "a.list[1].q", "a.list[1].r", "a.list[2]", "a.list[2][0]" }
	)
	child.g.mapleader = " "
	child.lua("require('nvim-yaml').setup({})")
	child.type_keys(" yk")
	eq(child.fn.getcmdline(), "YamlPeek ")
	child.type_keys("<Esc>")
end

T["folds"] = MiniTest.new_set()

T["folds"]["one per multi-line key or item, keeping the key line visible"] = function()
	child.open("basic.yaml")
	eq(child.lua_get("require('nvim-yaml.folds').ranges(0)"), {
		{ 1, 16 }, -- a:
		{ 4, 9 }, -- list:
		{ 6, 7 }, -- - q: 2 / r: (item and its first key share a line: one fold)
		{ 8, 9 }, -- -  / - nested
		{ 11, 12 }, -- ? complex / : val
		{ 14, 16 }, -- blk: |
	})
	local levels = child.lua_get("require('nvim-yaml.folds').levels(0)")
	eq(levels, { 0, 0, 1, 1, 1, 2, 2, 3, 2, 3, 1, 1, 2, 1, 1, 2, 2, 0 })
end

T["folds"][":YamlFoldLevel folds deeper levels"] = function()
	child.open("basic.yaml")
	child.cmd("YamlFoldLevel 1")
	eq(child.wo.foldmethod, "expr")
	eq(child.fn.foldclosed(6), 6) -- list's items are folded
	eq(child.fn.foldclosed(3), -1) -- a's keys are visible
	child.cmd("YamlFoldLevel 0")
	eq(child.fn.foldclosed(3), 3)
end

T["folds"]["folds.enabled sets foldexpr in YAML windows only"] = function()
	child.lua("require('nvim-yaml').setup({ folds = { enabled = true } })")
	child.open("basic.yaml")
	eq(child.wo.foldexpr, "v:lua.require'nvim-yaml.folds'.foldexpr(v:lnum)")
	child.cmd("enew")
	eq(child.wo.foldmethod, "manual")
end

T["folds"]["are off by default"] = function()
	child.open("basic.yaml")
	eq(child.wo.foldmethod, "manual")
end

T["folds"]["ufo provider returns LSP-style ranges"] = function()
	child.open("multidoc.yaml")
	eq(child.lua_get("require('nvim-yaml.integrations.ufo').provider(0)"), { { startLine = 9, endLine = 10 } })
end

return T
