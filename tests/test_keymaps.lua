local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = MiniTest.new_set({
	hooks = {
		pre_case = function()
			child.setup(false)
			child.g.mapleader = " "
		end,
		post_once = child.stop,
	},
})

local function rhs(lhs, mode)
	return child.lua_get("vim.fn.maparg(...).desc or ''", { lhs, mode or "n", false, true })
end

T["defaults are buffer-local in YAML buffers"] = function()
	child.lua("require('nvim-yaml').setup({})")
	child.open("basic.yaml")
	eq(rhs("]]"), "Next YAML document")
	eq(rhs("[["), "Previous YAML document")
	eq(rhs("]]", "x"), "Next YAML document")
	eq(rhs("]]", "o"), "Next YAML document")
	eq(rhs(" yp"), "Yank YAML path")
	eq(rhs(" yf"), "Find YAML path")
	eq(rhs(" yd"), "Find YAML document")
	eq(child.lua_get("vim.fn.maparg(' yp', 'n', false, true).buffer"), 1)

	child.cmd("enew")
	eq(rhs(" yp"), "")
end

T["prefix moves the shortcuts"] = function()
	child.lua("require('nvim-yaml').setup({ keymaps = { prefix = '<localleader>' } })")
	child.g.maplocalleader = "\\"
	child.open("basic.yaml")
	eq(rhs("\\p"), "Yank YAML path")
	eq(rhs(" yp"), "")
end

T["a mapping can be changed or removed"] = function()
	child.lua("require('nvim-yaml').setup({ keymaps = { yank_path = '<C-y>', docs = false } })")
	child.open("basic.yaml")
	eq(rhs("<C-Y>"), "Yank YAML path")
	eq(rhs(" yp"), "")
	eq(rhs(" yd"), "")
	eq(rhs(" yf"), "Find YAML path")
end

T["keymaps = false removes them all"] = function()
	child.lua("require('nvim-yaml').setup({ keymaps = false })")
	child.open("basic.yaml")
	eq(rhs("]]"), "")
	eq(rhs(" yp"), "")
end

T["work without calling setup()"] = function()
	child.open("basic.yaml")
	eq(rhs(" yp"), "Yank YAML path")
end

T["calling setup() later re-applies them"] = function()
	child.open("basic.yaml")
	child.lua("require('nvim-yaml').setup({ keymaps = { yank_path = '<C-y>' } })")
	eq(rhs("<C-Y>"), "Yank YAML path")
	eq(rhs(" yp"), "")
end

T["unknown keymap names warn"] = function()
	child.lua("require('nvim-yaml').setup({ keymaps = { not_a_thing = 'x' } })")
	MiniTest.expect.no_equality(child.messages():find("unknown keymap 'not_a_thing'", 1, true), nil)
end

return T
