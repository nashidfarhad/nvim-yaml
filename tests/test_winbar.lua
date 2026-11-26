local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child)

local EXPR = "%{%v:lua.require'nvim-yaml.ui.winbar'.render()%}"

local function render()
	return child.lua_get("require('nvim-yaml.ui.winbar').render()")
end

local function winbar_text()
	-- Text of the first screen line (the winbar), trimmed.
	return vim.trim(
		child.lua_get(
			"vim.fn.join(vim.tbl_map(function(c) return vim.fn.screenstring(1, c) end, vim.fn.range(1, vim.o.columns)), '')"
		)
	)
end

T["is set for YAML buffers only"] = function()
	child.open("basic.yaml")
	eq(child.wo.winbar, EXPR)
	child.cmd("enew")
	eq(child.wo.winbar, "")
	child.cmd("buffer #")
	eq(child.wo.winbar, EXPR)
end

T["shows the path at the cursor"] = function()
	child.open("basic.yaml")
	child.api.nvim_win_set_cursor(0, { 7, 6 })
	eq(render(), " %<%#NvimYamlWinbarPath#a.list[1].q%*")
end

T["shows the document label in multi-document files"] = function()
	child.open("multidoc.yaml")
	child.api.nvim_win_set_cursor(0, { 5, 4 })
	eq(render(), " %#NvimYamlWinbarDoc#doc 2/3%* %#NvimYamlWinbarSep#│%* %<%#NvimYamlWinbarPath#[1].k%*")
end

T["marks approximate paths"] = function()
	child.open("broken.yaml")
	child.api.nvim_win_set_cursor(0, { 3, 8 })
	eq(render(), " %<%#NvimYamlWinbarPath#a.c%*%#NvimYamlWinbarApprox# (approx.)%*")
end

T["escapes % in keys"] = function()
	child.yaml({ "100%: done" })
	eq(render(), " %<%#NvimYamlWinbarPath#100%%%*")
end

T["updates on the screen as the cursor moves"] = function()
	child.open("multidoc.yaml")
	child.api.nvim_win_set_cursor(0, { 2, 0 })
	child.type_keys("<Ignore>") -- let the CursorMoved autocmd run
	eq(winbar_text(), "doc 1/3 │ first")
	child.type_keys("9G")
	eq(winbar_text(), "doc 3/3 │ name")
	child.type_keys("j", "j")
	eq(winbar_text(), "doc 3/3 │ nested.deep")
end

T["looks right"] = function()
	child.open("multidoc.yaml")
	child.type_keys("11G", "4|")
	MiniTest.expect.reference_screenshot(child.get_screenshot())
end

T["can be turned off"] = function()
	child.lua("require('nvim-yaml').setup({ path = { winbar = false } })")
	child.open("basic.yaml")
	eq(child.wo.winbar, "")
end

T["is removed when the filetype changes"] = function()
	child.open("basic.yaml")
	child.bo.filetype = "text"
	eq(child.wo.winbar, "")
	eq(child.b.nvim_yaml_attached, vim.NIL)
	child.bo.filetype = "yaml"
	eq(child.wo.winbar, EXPR)
end

T["lualine components"] = function()
	child.open("multidoc.yaml")
	child.api.nvim_win_set_cursor(0, { 5, 4 })
	eq(child.lua_get("require('nvim-yaml.integrations.lualine').path()"), "[1].k")
	eq(child.lua_get("require('nvim-yaml.integrations.lualine').doc()"), "doc 2/3")
	child.cmd("enew")
	eq(child.lua_get("require('nvim-yaml.integrations.lualine').path()"), "")
end

return T
