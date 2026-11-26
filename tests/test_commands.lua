local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
-- Use a named register so tests never touch the system clipboard.
local T = H.set(child, { path = { register = "a" }, picker = "select" })

local function stub_select(choice_index)
	child.lua(
		[[
		_G.shown = nil
		local idx = ...
		vim.ui.select = function(items, opts, cb)
			_G.shown = vim.tbl_map(opts.format_item, items)
			cb(items[idx])
		end
	]],
		{ choice_index }
	)
end

T[":YamlYankPath"] = MiniTest.new_set()

T[":YamlYankPath"]["copies the path"] = function()
	child.open("basic.yaml")
	child.api.nvim_win_set_cursor(0, { 7, 6 })
	child.cmd("YamlYankPath")
	eq(child.fn.getreg("a"), "a.list[1].q")
	eq(child.messages():find("Copied: a.list[1].q", 1, true) ~= nil, true)
end

T[":YamlYankPath"]["takes a format"] = function()
	child.open("basic.yaml")
	child.api.nvim_win_set_cursor(0, { 7, 6 })
	child.cmd("YamlYankPath jq")
	eq(child.fn.getreg("a"), ".a.list[1].q")
	child.cmd("YamlYankPath bracket")
	eq(child.fn.getreg("a"), '["a"]["list"][1]["q"]')
end

T[":YamlYankPath"]["completes formats"] = function()
	eq(child.fn.getcompletion("YamlYankPath ", "cmdline"), { "dot", "jq", "bracket" })
end

T[":YamlYankPath"]["rejects unknown formats"] = function()
	child.open("basic.yaml")
	child.fn.setreg("a", "before")
	MiniTest.expect.error(function()
		child.cmd("YamlYankPath xml")
	end, "unknown path format 'xml'")
	eq(child.fn.getreg("a"), "before")
end

T[":YamlYankPath"]["says when there's no path"] = function()
	child.open("basic.yaml")
	child.fn.setreg("a", "before")
	child.api.nvim_win_set_cursor(0, { 1, 0 })
	child.cmd("YamlYankPath")
	eq(child.fn.getreg("a"), "before")
	eq(child.messages():find("no YAML path at the cursor", 1, true) ~= nil, true)
end

T[":YamlYankPath"]["errors outside YAML buffers"] = function()
	child.cmd("enew")
	MiniTest.expect.error(function()
		child.cmd("YamlYankPath")
	end, "not a YAML buffer")
end

T[":YamlYankPath"]["works from the default keymap"] = function()
	child.g.mapleader = " "
	child.open("basic.yaml")
	child.api.nvim_win_set_cursor(0, { 3, 2 })
	child.type_keys(" yp")
	eq(child.fn.getreg("a"), "a.b")
end

T[":YamlPaths"] = MiniTest.new_set()

T[":YamlPaths"]["lists leaves and jumps to the choice"] = function()
	child.open("basic.yaml")
	stub_select(5)
	child.cmd("YamlPaths")
	local shown = child.lua_get("_G.shown")
	eq(shown[1], "a.b = 1")
	eq(shown[5], "a.list[1].r = 3")
	eq(child.api.nvim_win_get_cursor(0), { 8, 6 })
end

T[":YamlPaths"]["prefixes the document in multi-document files"] = function()
	child.open("multidoc.yaml")
	stub_select(4)
	child.cmd("YamlPaths")
	eq(
		child.lua_get("_G.shown"),
		{ "[1] first = 1", "[2] [0] = top", "[2] [1].k = v", "[3] name = three", "[3] nested.deep = true" }
	)
	eq(child.api.nvim_win_get_cursor(0), { 9, 0 })
end

T[":YamlPaths"]["cancelling leaves the cursor alone"] = function()
	child.open("basic.yaml")
	child.api.nvim_win_set_cursor(0, { 2, 0 })
	stub_select(nil)
	child.cmd("YamlPaths")
	eq(child.api.nvim_win_get_cursor(0), { 2, 0 })
end

T[":YamlPaths"]["uses the configured path format"] = function()
	child.lua("require('nvim-yaml').setup({ path = { format = 'jq' }, picker = 'select' })")
	child.open("basic.yaml")
	stub_select(nil)
	child.cmd("YamlPaths")
	eq(child.lua_get("_G.shown[1]"), ".a.b = 1")
end

return T
