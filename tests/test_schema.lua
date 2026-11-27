local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child, { picker = "select" })

local SCHEMAS = {
	{ name = "Kubernetes", uri = "https://example.com/k8s.json", description = "k8s objects", fromStore = false },
	{ name = "docker-compose", uri = "https://example.com/compose.json", fromStore = true, usedForCurrentFile = true },
	{ uri = "https://example.com/unnamed.schema.json", fromStore = true },
}

local function start_yamlls(current)
	child.lua("require('tests.fake_yamlls').start(...)", { { schemas = SCHEMAS, current = current or {} } })
	child.lua("vim.wait(1000, function() return #vim.lsp.get_clients({ bufnr = 0, name = 'yamlls' }) > 0 end)")
end

local function open_file()
	local path = child.fn.tempname() .. ".yaml"
	child.fn.writefile({ "a: 1" }, path)
	child.cmd("edit " .. path)
	return child.api.nvim_buf_get_name(0) -- resolved (e.g. /private/var on macOS)
end

local function stub_select(choice)
	child.lua(
		[[
		_G.shown = nil
		local choice = ...
		vim.ui.select = function(items, opts, cb)
			_G.shown = vim.tbl_map(opts.format_item, items)
			_G.prompt = opts.prompt
			cb(choice and items[choice] or nil)
		end
	]],
		{ choice }
	)
end

local function wait(cond)
	eq(child.lua_get("vim.wait(1500, function() return " .. cond .. " end, 20)"), true)
end

T["without yamlls it explains, and offers the modeline instead"] = function()
	open_file()
	child.cmd("YamlSchema")
	eq(child.messages():find("yaml-language-server isn't attached", 1, true) ~= nil, true)
	eq(child.messages():find("use `:YamlSchema!` to write a modeline", 1, true) ~= nil, true)
end

T["lists yamlls schemas plus configured ones, marking the current one"] = function()
	child.lua(
		"require('nvim-yaml').setup({ picker = 'select', schema = { schemas = { { name = 'Mine', uri = 'file:///mine.json' } } } })"
	)
	open_file()
	start_yamlls()
	stub_select(nil)
	child.cmd("YamlSchema")
	wait("_G.shown ~= nil")
	eq(child.lua_get("_G.shown"), {
		"  Mine",
		"● docker-compose",
		"  Kubernetes — k8s objects",
		"  unnamed",
	})
	eq(child.lua_get("_G.prompt"), "YAML schema (this session)")
end

T["applies the choice through yamlls settings, and can clear it"] = function()
	local path = open_file()
	start_yamlls()
	stub_select(2) -- sorted: docker-compose, Kubernetes, unnamed
	child.cmd("YamlSchema")
	wait("_G.fake_yamlls.settings ~= nil")
	local schemas = child.lua_get("_G.fake_yamlls.settings.yaml.schemas")
	eq(schemas, { ["https://example.com/k8s.json"] = path })

	stub_select(1) -- "(no override)"
	child.cmd("YamlSchema")
	wait("_G.shown ~= nil and _G.shown[1] == '(no override)'")
	wait("next(_G.fake_yamlls.settings.yaml.schemas) == nil")
end

T["switching schemas moves the file to the new one"] = function()
	local path = open_file()
	start_yamlls()
	stub_select(2)
	child.cmd("YamlSchema")
	wait("_G.fake_yamlls.settings ~= nil")
	stub_select(2) -- list now starts with "(no override)", so 2 = docker-compose
	child.cmd("YamlSchema")
	wait("_G.fake_yamlls.settings.yaml.schemas['https://example.com/compose.json'] ~= nil")
	eq(child.lua_get("_G.fake_yamlls.settings.yaml.schemas"), { ["https://example.com/compose.json"] = path })
end

T["! writes, replaces and removes the modeline"] = function()
	open_file()
	start_yamlls()
	stub_select(2)
	child.cmd("YamlSchema!")
	wait("vim.api.nvim_buf_get_lines(0, 0, 1, false)[1]:find('schema=') ~= nil")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), {
		"# yaml-language-server: $schema=https://example.com/k8s.json",
		"a: 1",
	})
	stub_select(3) -- "(remove…)", docker-compose, Kubernetes → Kubernetes is 3
	child.cmd("YamlSchema!")
	wait("_G.shown ~= nil and _G.shown[1] == '(remove the schema modeline)'")
	stub_select(1)
	child.cmd("YamlSchema!")
	wait("#vim.api.nvim_buf_get_lines(0, 0, -1, false) == 1")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "a: 1" })
end

T["! works without yamlls, from configured schemas"] = function()
	child.lua(
		"require('nvim-yaml').setup({ picker = 'select', schema = { schemas = { { name = 'Mine', uri = 'file:///mine.json' } } } })"
	)
	open_file()
	stub_select(1)
	child.cmd("YamlSchema!")
	eq(child.api.nvim_buf_get_lines(0, 0, 1, false), { "# yaml-language-server: $schema=file:///mine.json" })
end

T["the statusline shows the schema yamlls uses"] = function()
	open_file()
	eq(child.lua_get("require('nvim-yaml.integrations.lualine').schema()"), "")
	start_yamlls({ { uri = "https://example.com/compose.json", name = "docker-compose" } })
	wait("require('nvim-yaml.integrations.lualine').schema() == 'docker-compose'")
	-- names fall back to the file name of the URL
	child.lua("_G.fake_yamlls.current = { { uri = 'https://example.com/my-thing.schema.json' } }")
	child.lua("require('nvim-yaml.schema').refresh(0)")
	wait("require('nvim-yaml.integrations.lualine').schema() == 'my-thing'")
end

T["the keymap opens the picker"] = function()
	child.g.mapleader = " "
	open_file()
	start_yamlls()
	stub_select(nil)
	child.type_keys(" ys")
	wait("_G.shown ~= nil")
end

return T
