local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child, false)

local function setup_error(opts)
	return child.lua_get(
		"(function(o) local ok, err = pcall(require('nvim-yaml').setup, o); return ok and '' or err end)(...)",
		{ opts }
	)
end

T["defaults"] = function()
	child.lua("require('nvim-yaml').setup()")
	eq(child.lua_get("require('nvim-yaml.config').get().path.format"), "dot")
	eq(child.lua_get("require('nvim-yaml.config').get().keymaps.prefix"), "<leader>y")
end

T["merges user options"] = function()
	child.lua("require('nvim-yaml').setup({ path = { format = 'jq' } })")
	eq(child.lua_get("require('nvim-yaml.config').get().path.format"), "jq")
	eq(child.lua_get("require('nvim-yaml.config').get().path.winbar"), true)
end

T["rejects invalid values with a clear error"] = function()
	local cases = {
		{ { path = { format = "xml" } }, "path.format" },
		{ { path = { winbar = "yes" } }, "path.winbar" },
		{ { picker = "fzf" }, "picker" },
		{ { yq = { timeout_ms = "5" } }, "yq.timeout_ms" },
		{ { keymaps = true }, "keymaps" },
		{ { keymaps = { yank_path = 1 } }, "keymaps.yank_path" },
		{ { docs = { label = "x" } }, "docs.label" },
	}
	for _, case in ipairs(cases) do
		local err = setup_error(case[1])
		eq(err:find("^nvim%-yaml: setup: ") ~= nil, true)
		eq(err:find(case[2], 1, true) ~= nil, true)
	end
end

T["keeps the previous config when setup fails"] = function()
	child.lua("require('nvim-yaml').setup({ path = { format = 'jq' } })")
	setup_error({ path = { format = "xml" } })
	eq(child.lua_get("require('nvim-yaml.config').get().path.format"), "jq")
end

T["warns about unknown options"] = function()
	child.lua("require('nvim-yaml').setup({ pth = {}, path = { fromat = 'dot' }, docs = { label = function() end } })")
	local msgs = child.messages()
	eq(msgs:find("unknown option 'pth'", 1, true) ~= nil, true)
	eq(msgs:find("unknown option 'path.fromat'", 1, true) ~= nil, true)
	eq(msgs:find("docs.label", 1, true), nil)
end

return T
