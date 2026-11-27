-- Against the real yq and yaml-language-server (the other tests use stand-ins).
-- `make tools` fetches them into deps/tools; NVIM_YAML_YQ / NVIM_YAML_YAMLLS override the paths.
-- Each set is skipped when its tool isn't there, or when NVIM_YAML_NO_TOOLS=1.
local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child, false)

local root = vim.fn.getcwd()

local function find(env, local_path, exe)
	local p = vim.env[env]
	if p and p ~= "" and vim.fn.executable(p) == 1 then
		return p
	end
	if vim.fn.executable(root .. "/" .. local_path) == 1 then
		return root .. "/" .. local_path
	end
	if vim.fn.executable(exe) == 1 then
		return vim.fn.exepath(exe)
	end
end

local YQ = find("NVIM_YAML_YQ", "deps/tools/bin/yq", "yq")
if YQ then
	local out = vim.fn.system({ YQ, "--version" })
	if not out:find("mikefarah", 1, true) then
		YQ = nil -- the Python yq doesn't count
	end
end
local YAMLLS = find("NVIM_YAML_YAMLLS", "deps/tools/node_modules/.bin/yaml-language-server", "yaml-language-server")
if vim.env.NVIM_YAML_NO_TOOLS == "1" then
	YQ, YAMLLS = nil, nil
end

local function wait(cond, ms)
	eq(child.lua_get(("vim.wait(%d, function() return %s end, 20)"):format(ms or 5000, cond)), true)
end

local SAMPLE = {
	"base: &b {cpu: 1, mem: 2}",
	"extra: &e {gpu: 1}",
	"web:",
	"  <<: [*b, *e]",
	"  cpu: 4",
	"nums: [007, 0x1F, 0o17, .5, 1., 1e3, +2, -0.25, ~, yes, '3', true]",
	"tags: [!!str 1, !!int '2', !!float '3.5']",
	"text: |",
	"  a",
	"  b",
	"folded: >-",
	"  x",
	"  y",
	"'q': \"tab\\there\"",
	"123: n",
	"e:",
}

-- yq ------------------------------------------------------------------------------

T["yq"] = MiniTest.new_set({
	hooks = {
		pre_case = function()
			if not YQ then
				MiniTest.skip("mikefarah yq not found (run `make tools`)")
			end
			child.lua("require('nvim-yaml').setup({ yq = { cmd = ... } })", { YQ })
		end,
	},
})

local function scratch(name)
	return child.lua_get("vim.api.nvim_buf_get_lines(vim.fn.bufnr(...), 0, -1, false)", { name })
end

T["yq"]["is detected as v4"] = function()
	local info = child.lua_get("require('nvim-yaml.yq').detect(true)")
	eq(info.kind, "mikefarah")
	eq(info.available, true)
end

T["yq"][":YamlQuery shows the result"] = function()
	child.yaml(SAMPLE)
	child.cmd("YamlQuery .web.cpu")
	wait("vim.fn.bufnr('nvim-yaml://query') ~= -1")
	eq(scratch("nvim-yaml://query"), { "4" })
end

T["yq"][":YamlQuery! replaces a range"] = function()
	child.yaml({ "a:", "  b: 1", "  c: 2" })
	child.cmd("2,3YamlQuery! .c = 3")
	wait("vim.api.nvim_buf_get_lines(0, 2, 3, false)[1] == 'c: 3'")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "a:", "b: 1", "c: 3" })
end

T["yq"][":YamlQuery reports a bad expression"] = function()
	child.yaml({ "a: 1" })
	child.lua("_G.errors = {}; vim.notify = function(m) table.insert(_G.errors, m) end")
	child.cmd("YamlQuery .a |||")
	wait("#_G.errors > 0")
	eq(child.lua_get("_G.errors[1]"):find("^nvim%-yaml: :YamlQuery: yq failed: ") ~= nil, true)
end

T["yq"][":YamlResolved expands aliases and merges"] = function()
	child.yaml(SAMPLE)
	child.cmd("YamlResolved")
	wait("vim.fn.bufnr('nvim-yaml://resolved') ~= -1")
	local text = table.concat(scratch("nvim-yaml://resolved"), "\n")
	eq(text:find("*b", 1, true), nil)
	eq(text:find("gpu: 1", 1, true) ~= nil, true)
end

T["yq"]["the built-in :YamlToJson agrees with :YamlToJson!"] = function()
	child.yaml(SAMPLE)
	local src = child.api.nvim_get_current_buf()
	child.cmd("YamlToJson!")
	wait(
		"vim.fn.bufnr('nvim-yaml://json') ~= -1 and #vim.api.nvim_buf_get_lines(vim.fn.bufnr('nvim-yaml://json'), 0, -1, false) > 3"
	)
	local from_yq = table.concat(scratch("nvim-yaml://json"), "\n")
	child.api.nvim_set_current_buf(src)
	local ours = child.lua_get("require('nvim-yaml.convert').yaml_to_json(0)")
	-- compare as data: yq orders merged keys differently
	eq(vim.json.decode(ours), vim.json.decode(from_yq))
end

-- yaml-language-server ---------------------------------------------------------------

local SCHEMA = "file://" .. root .. "/tests/fixtures/schema/service.schema.json"

T["yamlls"] = MiniTest.new_set({
	hooks = {
		pre_case = function()
			if not YAMLLS then
				MiniTest.skip("yaml-language-server not found (run `make tools`)")
			end
			child.lua("require('nvim-yaml').setup({ picker = 'select' })")
		end,
	},
})

local function open_with_yamlls(lines)
	local dir = child.fn.tempname()
	child.fn.mkdir(dir, "p")
	local file = dir .. "/svc.yaml"
	child.fn.writefile(lines, file)
	child.cmd("edit " .. file)
	child.lua(
		[[
		local cmd, dir = ...
		_G.yamlls = vim.lsp.start({
			name = 'yamlls',
			cmd = { cmd, '--stdio' },
			root_dir = dir,
			settings = {
				yaml = { schemaStore = { enable = false }, schemas = {}, validate = true },
				redhat = { telemetry = { enabled = false } },
			},
		})
	]],
		{ YAMLLS, dir }
	)
	wait("vim.lsp.get_client_by_id(_G.yamlls) and vim.lsp.get_client_by_id(_G.yamlls).initialized", 15000)
end

local function yamlls_messages()
	return child.lua_get([[vim.tbl_map(function(d) return d.message end,
		vim.tbl_filter(function(d) return d.source ~= 'nvim-yaml' end, vim.diagnostic.get(0)))]])
end

T["yamlls"][":YamlSchema applies a schema through settings"] = function()
	open_with_yamlls({ "replicas: many" })
	child.lua(
		"local uri = ...; vim.ui.select = function(items, _, cb) for _, it in ipairs(items) do if it.uri == uri then return cb(it) end end end",
		{ SCHEMA }
	)
	child.lua(
		"require('nvim-yaml').setup({ picker = 'select', schema = { schemas = { { name = 'Test service', uri = ... } } } })",
		{ SCHEMA }
	)
	child.cmd("YamlSchema")
	wait("#vim.tbl_filter(function(d) return d.source ~= 'nvim-yaml' end, vim.diagnostic.get(0)) >= 2", 15000)
	local msgs = table.concat(yamlls_messages(), "\n")
	eq(msgs:find('Missing property "name"', 1, true) ~= nil, true)
	eq(msgs:find('Expected "integer"', 1, true) ~= nil, true)
	wait("require('nvim-yaml.integrations.lualine').schema() == 'Test service'", 5000)
end

T["yamlls"][":YamlSchema! writes a modeline yamlls follows"] = function()
	open_with_yamlls({ "replicas: many" })
	child.lua(
		"local uri = ...; vim.ui.select = function(items, _, cb) for _, it in ipairs(items) do if it.uri == uri then return cb(it) end end end",
		{ SCHEMA }
	)
	child.lua(
		"require('nvim-yaml').setup({ picker = 'select', schema = { schemas = { { name = 'Test service', uri = ... } } } })",
		{ SCHEMA }
	)
	child.cmd("YamlSchema!")
	-- the list comes from yamlls first, so the modeline is written asynchronously
	wait("vim.api.nvim_buf_get_lines(0, 0, 1, false)[1]:find('$schema=', 1, true) ~= nil")
	eq(child.api.nvim_buf_get_lines(0, 0, 1, false)[1], "# yaml-language-server: $schema=" .. SCHEMA)
	wait("#vim.tbl_filter(function(d) return d.source ~= 'nvim-yaml' end, vim.diagnostic.get(0)) >= 2", 15000)
	eq(table.concat(yamlls_messages(), "\n"):find('Missing property "name"', 1, true) ~= nil, true)
end

T["yamlls"]["duplicate keys are reported once, by yamlls"] = function()
	open_with_yamlls({ "name: a", "name: b" })
	child.cmd("YamlLint")
	wait("#vim.tbl_filter(function(d) return d.source ~= 'nvim-yaml' end, vim.diagnostic.get(0)) >= 1", 15000)
	local ours = child.lua_get([[vim.tbl_map(function(d) return d.code end,
		vim.diagnostic.get(0, { namespace = require('nvim-yaml.diagnostics').ns }))]])
	eq(vim.tbl_contains(ours, "duplicate_keys"), false)
	eq(table.concat(yamlls_messages(), "\n"):find("unique", 1, true) ~= nil, true)
end

return T
