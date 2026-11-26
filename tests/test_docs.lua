local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child)

local function cursor_line()
	return child.api.nvim_win_get_cursor(0)[1]
end

T["list()"] = function()
	child.open("multidoc.yaml")
	local docs = child.lua_get([[vim.tbl_map(function(d)
		return { d.index, d.count, d.start_row, d.end_row }
	end, require('nvim-yaml.docs').list(0))]])
	-- doc 1 starts after the stream-level comment; doc 2 ends at its `...` line
	eq(docs, { { 1, 3, 1, 1 }, { 2, 3, 2, 5 }, { 3, 3, 6, 10 } })
end

T["at() puts lines before the first document in it"] = function()
	child.open("multidoc.yaml")
	eq(child.lua_get("require('nvim-yaml.docs').at(0, 0).index"), 1)
	eq(child.lua_get("require('nvim-yaml.docs').at(0, 4).index"), 2)
	eq(child.lua_get("require('nvim-yaml.docs').at(0, 10).index"), 3)
end

T["label()"] = MiniTest.new_set()

T["label()"]["defaults to doc N/M"] = function()
	child.open("multidoc.yaml")
	eq(child.lua_get("require('nvim-yaml.docs').label(require('nvim-yaml.docs').list(0)[2])"), "doc 2/3")
end

T["label()"]["uses the docs.label hook, falling back on nil or errors"] = function()
	child.lua([[require('nvim-yaml').setup({ docs = { label = function(d)
		if d.index == 1 then return 'first!' end
		if d.index == 2 then return nil end
		error('boom')
	end } })]])
	child.open("multidoc.yaml")
	local labels = child.lua_get([[vim.tbl_map(require('nvim-yaml.docs').label, require('nvim-yaml.docs').list(0))]])
	eq(labels, { "first!", "doc 2/3", "doc 3/3" })
end

T["]] and [["] = MiniTest.new_set()

T["]] and [["]["move between documents"] = function()
	child.open("multidoc.yaml")
	child.type_keys("gg")
	child.type_keys("]]")
	eq(cursor_line(), 2)
	child.type_keys("]]")
	eq(cursor_line(), 3)
	child.type_keys("]]")
	eq(cursor_line(), 7)
	child.type_keys("]]") -- no next document: stays
	eq(cursor_line(), 7)
	child.type_keys("[[")
	eq(cursor_line(), 3)
end

T["]] and [["]["[[ goes to the start of the current document first"] = function()
	child.open("multidoc.yaml")
	child.api.nvim_win_set_cursor(0, { 10, 0 })
	child.type_keys("[[")
	eq(cursor_line(), 7)
end

T["]] and [["]["take a count"] = function()
	child.open("multidoc.yaml")
	child.type_keys("gg", "2]]")
	eq(cursor_line(), 3)
	child.type_keys("G", "5[[") -- more than there are: goes as far as possible
	eq(cursor_line(), 2)
end

T["]] and [["]["add to the jumplist"] = function()
	child.open("multidoc.yaml")
	child.type_keys("gg", "]]", "]]")
	child.type_keys("<C-o>")
	eq(cursor_line(), 2)
end

T["]] and [["]["work in visual and operator-pending mode"] = function()
	child.open("multidoc.yaml")
	child.api.nvim_win_set_cursor(0, { 3, 0 })
	child.type_keys("V", "]]", "<Esc>")
	eq(child.fn.line("'<"), 3)
	eq(child.fn.line("'>"), 7)

	child.api.nvim_win_set_cursor(0, { 3, 0 })
	child.type_keys("d]]")
	eq(child.api.nvim_buf_get_lines(0, 2, 3, false)[1], "---")
	eq(child.api.nvim_buf_get_lines(0, 3, 4, false)[1], "# comment in doc 3")
end

T["picker"] = function()
	child.lua([[require('nvim-yaml').setup({ picker = 'select' })]])
	child.open("multidoc.yaml")
	child.lua([[
		_G.shown = nil
		vim.ui.select = function(items, opts, cb)
			_G.shown = vim.tbl_map(opts.format_item, items)
			cb(items[3])
		end
	]])
	child.cmd("YamlDocs")
	eq(child.lua_get("_G.shown"), {
		"doc 1/3    first: 1",
		"doc 2/3    - top",
		"doc 3/3    name: three",
	})
	eq(cursor_line(), 7)
end

return T
