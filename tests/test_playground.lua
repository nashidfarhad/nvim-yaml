-- Runs the steps of the playground tutorials (playground/*.md) against playground/files/, so
-- the tutorials keep saying what the plugin really does. Each case names its tutorial.
local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local root = vim.fn.getcwd()
local SCHEMA = vim.uri_from_fname(root .. "/playground/files/schema/service.schema.json")

local T = MiniTest.new_set({
	hooks = {
		pre_case = function()
			child.setup({ schema = { schemas = { { name = "Playground service", uri = SCHEMA } } } })
			child.o.lines, child.o.columns = 40, 160
			child.g.mapleader = " "
			child.o.shiftwidth = 2
			child.o.expandtab = true
			child.lua("_G.notes = {}; vim.notify = function(m) table.insert(_G.notes, m) end")
		end,
		post_once = child.stop,
	},
})

local function open(name)
	child.cmd("edit " .. root .. "/playground/files/" .. name)
end

local function keys(k)
	child.type_keys(k)
end

local function line(n)
	return child.api.nvim_buf_get_lines(0, n - 1, n, false)[1]
end

local function lines(a, b)
	return child.api.nvim_buf_get_lines(0, a - 1, b, false)
end

local function cursor()
	return child.api.nvim_win_get_cursor(0)
end

local function path(fmt)
	return child.lua_get("require('nvim-yaml').get_path(...)", { fmt })
end

local function winbar()
	return child.lua_get("vim.api.nvim_eval_statusline(vim.wo.winbar, { use_winbar = true }).str")
end

local function last_note()
	return child.lua_get("_G.notes[#_G.notes]")
end

local function reset()
	child.cmd("silent edit!")
end

local function wait(cond, ms)
	eq(child.lua_get(("vim.wait(%d, function() return %s end, 20)"):format(ms or 3000, cond)), true)
end

-- What `y` plus a text object takes, without moving the cursor for the next one.
local function yanked(at, obj)
	keys("<Esc>" .. at .. "y" .. obj)
	return child.fn.getreg('"')
end

-- vim.ui.select that records the items and picks the one whose text matches `pick`.
local function stub_select(pick)
	child.lua(
		[[
		local pick = ...
		vim.ui.select = function(items, opts, cb)
			_G.items = {}
			local chosen
			for i, it in ipairs(items) do
				local text = opts and opts.format_item and opts.format_item(it) or tostring(it)
				_G.items[i] = text
				if not chosen and type(pick) == "string" and text:find(pick, 1, true) then
					chosen = it
				elseif type(pick) == "number" and i == pick then
					chosen = it
				end
			end
			cb(chosen)
		end
	]],
		{ pick }
	)
end

local function find_exe(local_path, exe)
	if vim.env.NVIM_YAML_NO_TOOLS == "1" then
		return nil
	end
	if vim.fn.executable(root .. "/" .. local_path) == 1 then
		return root .. "/" .. local_path
	end
	if vim.fn.executable(exe) == 1 then
		return vim.fn.exepath(exe)
	end
end

local YQ = find_exe("deps/tools/bin/yq", "yq")
if YQ and not vim.fn.system({ YQ, "--version" }):find("mikefarah", 1, true) then
	YQ = nil
end
local YAMLLS = find_exe("deps/tools/node_modules/.bin/yaml-language-server", "yaml-language-server")

-- 1. Where you are ---------------------------------------------------------------------

T["01 where you are"] = MiniTest.new_set()

T["01 where you are"]["winbar paths"] = function()
	open("k8s.yaml")
	keys("21G^")
	eq(winbar():find("doc 1/3 │ spec.template.spec.containers[0].image", 1, true) ~= nil, true)
	local expected = {
		[5] = "metadata.name",
		[8] = 'metadata.labels["app.kubernetes.io/part-of"]',
		[10] = "spec.replicas",
		[24] = "spec.template.spec.containers[0].ports[0].name",
		[27] = "spec.template.spec.containers[0].env[0].value",
		[34] = "spec.template.spec.containers[1].args",
	}
	for l, p in pairs(expected) do
		keys(l .. "G^")
		eq(path(), p)
	end
	keys("40G^")
	eq(winbar():find("doc 2/3", 1, true) ~= nil, true)
end

T["01 where you are"]["copy the path in three formats"] = function()
	open("k8s.yaml")
	keys("21G^ yp")
	eq(last_note(), "Copied: spec.template.spec.containers[0].image")
	child.cmd("YamlYankPath jq")
	eq(last_note(), "Copied: .spec.template.spec.containers[0].image")
	child.cmd("YamlYankPath bracket")
	eq(last_note(), 'Copied: ["spec"]["template"]["spec"]["containers"][0]["image"]')
end

T["01 where you are"]["find a path and a document"] = function()
	child.lua("require('nvim-yaml').setup({ picker = 'select' })")
	open("k8s.yaml")
	stub_select("[3] data.region = eu-west-1")
	keys(" yf")
	eq(vim.tbl_contains(child.lua_get("_G.items"), "[1] spec.replicas = 3"), true)
	eq(cursor()[1], 55)
	stub_select(2)
	keys(" yd")
	eq(cursor()[1], 35)
end

T["01 where you are"]["peek"] = function()
	open("k8s.yaml")
	keys("10G^")
	child.cmd("YamlPeek spec.template.spec.containers[0].env")
	local float = child.lua_get([[(function()
		for _, w in ipairs(vim.api.nvim_list_wins()) do
			if vim.api.nvim_win_get_config(w).relative ~= "" then
				return vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(w), 0, -1, false)
			end
		end
	end)()]])
	eq(float, {
		"# spec.template.spec.containers[0].env  (line 25)",
		"env:",
		"  - name: LOG_LEVEL",
		"    value: info",
		"  - name: REGION",
		"    value: eu-west-1",
	})
	eq(cursor()[1], 10)
	keys("40G^")
	child.cmd("YamlPeek spec.template")
	eq(last_note(), "nvim-yaml: `spec.template` isn't in this document")
end

T["01 where you are"]["a file that doesn't parse"] = function()
	open("broken.yaml")
	keys("6G^")
	eq(winbar():find("server.tls.enabled (approx.)", 1, true) ~= nil, true)
	keys("4G0x6G^")
	eq(winbar():find("approx", 1, true), nil)
	eq(path(), "server.tls.enabled")
end

-- 2. Motions ------------------------------------------------------------------------------

T["02 motions"] = function()
	open("k8s.yaml")
	local function lands(k, l)
		keys(k)
		eq({ k, cursor()[1] }, { k, l })
	end
	keys("2G^")
	lands("]k", 3)
	lands("]k", 4)
	lands("]k", 9)
	lands("]k", 9)
	lands("2G^2]k", 4)

	keys("21G^")
	lands("[u", 20)
	eq(path(), "spec.template.spec.containers[0]")
	lands("[u", 19)
	lands("[u", 18)
	lands("[u", 14)
	lands("[u", 9)
	lands("]u", 10)

	lands("20G^]-", 32)
	lands("[-", 20)
	lands("26G^]-", 28)

	keys("34G^f[l")
	keys("]-")
	eq(child.fn.expand("<cWORD>"), "-c,")
	keys("]-")
	eq(child.api.nvim_get_current_line():sub(cursor()[2] + 1, cursor()[2] + 5), '"tail')

	lands("10G^]]", 35)
	eq(winbar():find("doc 2/3", 1, true) ~= nil, true)
	lands("]]", 46)
	lands("[[", 35)
	lands("[[", 2)

	keys("5G^d]k")
	eq(line(5), "  labels:")
	keys("u20G^v]-<Esc>")
	eq({ child.fn.line("'<"), child.fn.line("'>") }, { 20, 32 })
end

-- 3. Text objects ------------------------------------------------------------------------

T["03 text objects"] = function()
	open("app.yaml")
	eq(yanked("7G^", "ik"), "host")
	eq(yanked("7G^", "ak"), "host:")
	eq(yanked("7G^", "iv"), "0.0.0.0")
	eq(yanked('3G^f"', "iv"), "2.4.0")
	eq(yanked('3G^f"', "av"), ' "2.4.0"')
	keys('3G^f"civ2.5.0<Esc>')
	eq(line(3), 'version: "2.5.0"')
	reset()

	eq(yanked("12G^", "ay"), table.concat(lines(11, 16), "\n") .. "\n")
	keys("12G^day")
	eq({ line(11), line(12) }, { "", "databases:" })
	reset()
	eq(yanked("13G^", "ay"), "  level: info\n")

	eq(yanked("15G^w", "ii"), "stdout")
	eq(yanked("15G^w", "ai"), "    - stdout\n")
	eq(yanked("20G^", "ai"), table.concat(lines(19, 21), "\n") .. "\n")
	eq(yanked("26G^fk", "ii"), "checkout")
	eq(yanked("26G^fk", "ai"), "checkout, ")
	keys("26G^fkdai")
	eq(line(26), "features: [search, reviews]")
	reset()

	eq(yanked("20G^", "im"), "name: main\n    host: db.internal\n    port: 5432")
	eq(yanked("20G^", "2im"), table.concat(lines(19, 24), "\n") .. "\n")
	eq(yanked("20G^", "am"), table.concat(lines(19, 21), "\n") .. "\n")
	eq(yanked("20G^", "2am"), table.concat(lines(18, 24), "\n") .. "\n")
	eq(yanked("9G^f5", "im"), "read: 5s, write: 10s")
	eq(yanked("9G^f5", "am"), "{read: 5s, write: 10s}")
	eq(yanked("31G^", "iv"), table.concat(lines(31, 32), "\n") .. "\n")
end

-- 4. Editing ------------------------------------------------------------------------------

T["04 editing"] = MiniTest.new_set()

T["04 editing"]["smart newline"] = function()
	open("app.yaml")
	keys("16G^A<CR>")
	eq(line(17), "    - ")
	keys("console<CR><CR>retention: 7d<Esc>")
	eq(lines(14, 19), { "  outputs:", "    - stdout", "    - file", "    - console", "  retention: 7d", "" })
	reset()
	keys("24G^otimeout: 3s<Esc>")
	eq(line(25), "    timeout: 3s")
	reset()
	keys("6G^oworkers: 4<Esc>")
	eq(line(7), "  workers: 4")
end

T["04 editing"]["move"] = function()
	open("app.yaml")
	keys("13G^<M-j>")
	eq(lines(12, 16), { "logging:", "  outputs:", "    - stdout", "    - file", "  level: info" })
	keys("<M-k>")
	eq(lines(12, 13), { "logging:", "  level: info" })
	keys("12G^<M-k>")
	eq(lines(6, 8), { "# Where the logs go", "logging:", "  level: info" })
	eq(line(13), "server:")
	reset()
	keys("19G^<M-j>")
	eq(lines(19, 22), { "  - name: cache", "    host: redis.internal", "    port: 6379", "  - name: main" })
	keys("26G^fk<M-j>")
	eq(line(26), "features: [search, reviews, checkout]")
end

T["04 editing"]["paste at the YAML level"] = function()
	open("app.yaml")
	keys("12G^yay20G^]p")
	eq(lines(19, 28), {
		"  - name: main",
		"    host: db.internal",
		"    # Where the logs go",
		"    logging:",
		"      level: info",
		"      outputs:",
		"        - stdout",
		"        - file",
		"    port: 5432",
		"  - name: cache",
	})
	reset()
	keys("22G^yai24G^]p")
	eq(lines(22, 28), {
		"  - name: cache",
		"    host: redis.internal",
		"    port: 6379",
		"  - name: cache",
		"    host: redis.internal",
		"    port: 6379",
		"",
	})
end

T["04 editing"][":YamlSet"] = function()
	open("app.yaml")
	child.cmd("YamlSet server.tls.enabled true")
	eq(lines(9, 13), { "  timeouts: {read: 5s, write: 10s}", "  tls:", "    enabled: true", "", "# Where the logs go" })
	eq(cursor()[1], 11)
	reset()
	child.cmd("YamlSet databases[1].port 6380")
	eq(line(24), "    port: 6380")
	child.cmd("YamlSet databases[2].name archive")
	eq(line(25), "  - name: archive")
end

T["04 editing"]["toggles"] = function()
	open("app.yaml")
	keys("9G^ yt")
	eq(lines(9, 11), { "  timeouts:", "    read: 5s", "    write: 10s" })
	keys(" yt")
	eq(line(9), "  timeouts: {read: 5s, write: 10s}")
	keys("14G^ yt")
	eq(line(14), "  outputs: [stdout, file]")
	reset()

	keys("28G^ww")
	local quotes = {}
	for _ = 1, 3 do
		keys(" yq")
		quotes[#quotes + 1] = line(28)
	end
	eq(quotes, {
		'description: "The storefront that customers see first"',
		"description: 'The storefront that customers see first'",
		"description: The storefront that customers see first",
	})
	keys('3G^f"')
	quotes = {}
	for _ = 1, 3 do
		keys(" yq")
		quotes[#quotes + 1] = line(3)
	end
	eq(quotes, { "version: '2.4.0'", "version: 2.4.0", 'version: "2.4.0"' })

	keys("28G^ww ym")
	eq(lines(28, 29), { "description: |-", "  The storefront that customers see first" })
	keys(" ym")
	eq(line(28), "description: >-")
	keys(" ym")
	eq(line(28), "description: The storefront that customers see first")
	keys("30G^f| ym ym")
	eq(line(30), 'banner: "Welcome to the shop!\\nFree delivery over $50.\\n"')
end

-- 5. Sort and anchors --------------------------------------------------------------------

T["05 sort and anchors"] = MiniTest.new_set()

T["05 sort and anchors"]["alias previews follow edits"] = function()
	open("compose.yaml")
	local function preview(l)
		return child.lua_get(
			[[(function(l)
				for _, m in ipairs(vim.api.nvim_buf_get_extmarks(0, -1, { l - 1, 0 }, { l - 1, -1 }, { details = true })) do
					if m[4].virt_text then return m[4].virt_text[1][1] end
				end
			end)(...)]],
			{ l }
		)
	end
	eq(preview(12), "  *defaults → {restart: unless-stopped, logging: {…},…}")
	eq(preview(16), "  *defaults → {restart: unless-stopped, logging: {…},…}")
	eq(preview(18), "  *env → {TZ: UTC, LOG_LEVEL: info}")
	child.api.nvim_buf_set_lines(0, 6, 7, false, { "    TZ: Europe/London" })
	wait([[vim.tbl_contains(vim.tbl_map(function(m) return m[4].virt_text and m[4].virt_text[1][1] end,
		vim.api.nvim_buf_get_extmarks(0, -1, { 17, 0 }, { 17, -1 }, { details = true })),
		"  *env → {TZ: Europe/London, LOG_LEVEL: info}")]])
end

T["05 sort and anchors"]["jump, list and rename"] = function()
	open("compose.yaml")
	keys("12G^ ya")
	eq(cursor(), { 2, 12 })
	keys(" yA")
	eq(child.lua_get("vim.tbl_map(function(i) return i.lnum end, vim.fn.getqflist())"), { 12, 16 })
	child.cmd("cclose")
	keys("6G^f& yA")
	eq(child.lua_get("vim.tbl_map(function(i) return i.lnum end, vim.fn.getqflist())"), { 18 })
	child.cmd("cclose")
	keys("2G^f&")
	child.cmd("YamlRenameAnchor common")
	eq(last_note(), "nvim-yaml: renamed &defaults to &common (2 aliases)")
	eq({ line(2), line(12), line(16) }, { "x-defaults: &common", "    <<: *common", "    <<: *common" })
	keys("u")
	eq(line(2), "x-defaults: &defaults")
end

T["05 sort and anchors"]["sort"] = function()
	open("compose.yaml")
	keys("11G^")
	child.cmd("YamlSort")
	eq(lines(11, 13), { "  # the database keeps its own settings", "  db:", "    image: postgres:17" })
	eq({ line(15), line(19) }, { "  web:", "  worker:" })
	keys("u11G^")
	child.cmd("YamlSort!")
	eq(lines(19, 22), { "  worker:", "    <<: *defaults", "    environment: *env", "    image: shop/worker:2.4" })
	reset()
	keys("1G^")
	child.cmd("YamlSort")
	eq(line(2), "x-defaults: &defaults")
	eq(last_note():find("alias before its anchor", 1, true) ~= nil, true)
	keys("3G^V8G yS")
	eq({ line(3), line(6), line(8) }, { "  environment: &env", "  logging:", "  restart: unless-stopped" })
end

-- 6. Diagnostics --------------------------------------------------------------------------

local function diagnostics()
	return child.lua_get([[(function()
		local d = vim.diagnostic.get(0)
		table.sort(d, function(a, b) return a.lnum < b.lnum end)
		return vim.tbl_map(function(x) return (x.lnum + 1) .. " " .. tostring(x.code) end, d)
	end)()]])
end

T["06 diagnostics"] = function()
	open("lint.yaml")
	wait("#vim.diagnostic.get(0) >= 13")
	eq(diagnostics(), {
		"4 duplicate_keys",
		"5 norway",
		"6 norway",
		"7 numbers",
		"8 numbers",
		"9 numbers",
		"11 colon_space",
		"13 unused_anchor",
		"15 unused_anchor",
		"17 duplicate_anchor",
		"19 undefined_alias",
		"21 indentation",
		"22 trailing_space",
	})
	child.cmd("YamlLint")
	eq(#child.fn.getloclist(0), 13)
	child.cmd("lclose")
	child.api.nvim_buf_set_lines(0, 4, 5, false, { 'country: "no"' })
	child.api.nvim_buf_set_lines(0, 6, 7, false, { 'version: "3.10"' })
	child.api.nvim_buf_set_lines(0, 10, 11, false, { "  - image: nginx" })
	wait("#vim.diagnostic.get(0) == 10")

	open("tabs.yaml")
	wait("#vim.diagnostic.get(0) >= 2")
	local d = diagnostics()
	eq(vim.tbl_contains(d, "3 tabs"), true)
	eq(vim.tbl_contains(d, "1 syntax"), false)

	open("broken.yaml")
	wait("#vim.diagnostic.get(0) >= 1")
	eq(diagnostics()[1]:match("syntax$") ~= nil, true)
end

-- 7. Schemas ------------------------------------------------------------------------------

T["07 schemas"] = MiniTest.new_set()

T["07 schemas"]["without yamlls, and :YamlSchema!"] = function()
	open("schema/service.yaml")
	keys(" ys")
	eq(last_note():find("yaml-language-server isn't attached", 1, true) ~= nil, true)
	stub_select("Playground service")
	child.cmd("YamlSchema!")
	wait("vim.api.nvim_buf_get_lines(0, 0, 1, false)[1]:find('$schema=', 1, true) ~= nil")
	eq(line(1), "# yaml-language-server: $schema=" .. SCHEMA)
	stub_select("(remove the schema modeline)")
	child.cmd("YamlSchema!")
	wait("vim.api.nvim_buf_get_lines(0, 0, 1, false)[1]:find('$schema=', 1, true) == nil")
	eq(line(1):match("^# Pick the schema") ~= nil, true)
end

local function start_yamlls()
	child.lua(
		[[_G.yamlls = vim.lsp.start({ name = "yamlls", cmd = { ..., "--stdio" }, root_dir = vim.fn.getcwd(),
			settings = { yaml = { schemaStore = { enable = false }, validate = true }, redhat = { telemetry = { enabled = false } } } })]],
		{ YAMLLS }
	)
	wait("vim.lsp.get_client_by_id(_G.yamlls) and vim.lsp.get_client_by_id(_G.yamlls).initialized", 15000)
end

local function yamlls_problems()
	return child.lua_get([[(function()
		local out = {}
		for _, d in ipairs(vim.diagnostic.get(0)) do
			if d.source ~= "nvim-yaml" then out[#out + 1] = (d.lnum + 1) .. " " .. d.message end
		end
		table.sort(out)
		return out
	end)()]])
end

T["07 schemas"]["with yamlls"] = function()
	if not YAMLLS then
		MiniTest.skip("yaml-language-server not found (run `make tools`)")
	end
	open("schema/service.yaml")
	start_yamlls()
	stub_select("Playground service")
	child.cmd("YamlSchema")
	wait("#vim.tbl_filter(function(d) return d.source ~= 'nvim-yaml' end, vim.diagnostic.get(0)) >= 5", 15000)
	local text = table.concat(yamlls_problems(), "\n")
	for _, want in ipairs({
		'Missing property "image"',
		'Expected "integer"',
		"above the maximum of 65535",
		'Expected "string"',
		"Property colour is not allowed",
	}) do
		eq({ want, text:find(want, 1, true) ~= nil }, { want, true })
	end
	local by_line = vim.tbl_map(function(s)
		return tonumber(s:match("^(%d+)"))
	end, yamlls_problems())
	table.sort(by_line)
	eq(by_line, { 2, 3, 4, 7, 8 })

	open("schema/with-modeline.yaml")
	start_yamlls() -- attaches the running server to this buffer too
	wait("#vim.tbl_filter(function(d) return d.source ~= 'nvim-yaml' end, vim.diagnostic.get(0)) >= 2", 15000)
	text = table.concat(yamlls_problems(), "\n")
	eq(text:find('Missing property "name"', 1, true) ~= nil, true)
	eq(text:find("minimum", 1, true) ~= nil, true)
end

-- 8. JSON and yq --------------------------------------------------------------------------

local function scratch(name)
	return child.lua_get("vim.api.nvim_buf_get_lines(vim.fn.bufnr(...), 0, -1, false)", { name })
end

T["08 json and yq"] = MiniTest.new_set()

T["08 json and yq"]["built in"] = function()
	open("compose.yaml")
	keys(" yj")
	local json = vim.json.decode(table.concat(scratch("nvim-yaml://json"), "\n"))
	eq(json.services.web.restart, "unless-stopped")
	eq(json.services.web.logging, { driver = "json-file" })
	local text = table.concat(scratch("nvim-yaml://json"), "\n")
	eq(
		text:find('"image": "nginx:1.27",\n      "ports": [\n        "8080:80"\n      ],\n      "restart"', 1, true)
			~= nil,
		true
	)
	child.cmd("q")
	child.cmd("20,22YamlToJson")
	eq(vim.json.decode(table.concat(scratch("nvim-yaml://json"), "\n")), {
		db = { image = "postgres:17", restart = "always" },
	})
	child.cmd("q")

	open("data.json")
	child.cmd("JsonToYaml")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), {
		"name: shop-web",
		'port: "8080"',
		'debug: "on"',
		"price: 1.50",
		"tags:",
		"  - web",
		"  - shop",
		"notes: |-",
		"  line one",
		"  line two",
		"owner:",
		"  team: web",
		"  oncall: null",
	})
end

T["08 json and yq"]["with yq"] = function()
	if not YQ then
		MiniTest.skip("mikefarah yq not found (run `make tools`)")
	end
	child.lua("require('nvim-yaml').setup({ yq = { cmd = ... } })", { YQ })
	open("compose.yaml")
	child.cmd("YamlQuery .services | keys")
	wait(
		"vim.fn.bufnr('nvim-yaml://query') ~= -1 and #vim.api.nvim_buf_get_lines(vim.fn.bufnr('nvim-yaml://query'), 0, -1, false) > 1"
	)
	local out = scratch("nvim-yaml://query")
	eq({ out[1], out[2], out[#out] }, { "- web", "- worker", "- db" })
	child.cmd("q")
	child.cmd("YamlQuery explode(.) | .services.worker")
	wait("vim.api.nvim_buf_get_lines(vim.fn.bufnr('nvim-yaml://query'), 0, 1, false)[1] == 'restart: unless-stopped'")
	child.cmd("q")
	child.cmd("YamlResolved")
	wait("vim.fn.bufnr('nvim-yaml://resolved') ~= -1")
	eq(table.concat(scratch("nvim-yaml://resolved"), "\n"):find("*defaults", 1, true), nil)
	child.cmd("q")
	local before = child.api.nvim_buf_get_lines(0, 0, -1, false)
	child.cmd('YamlQuery! .services.web.image = "nginx:1.28"')
	wait("vim.tbl_contains(vim.api.nvim_buf_get_lines(0, 0, -1, false), '    image: nginx:1.28')")
	-- yq rewrites the whole buffer and drops its blank lines; everything else is unchanged
	local expected = vim.tbl_filter(function(l)
		return l ~= ""
	end, before)
	expected[vim.fn.index(expected, "    image: nginx:1.27") + 1] = "    image: nginx:1.28"
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), expected)
	keys("u")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), before)
end

-- 9. Folding ------------------------------------------------------------------------------

T["09 folding"] = function()
	open("k8s.yaml")
	child.cmd("YamlFoldLevel 0")
	local function closed(l)
		return child.fn.foldclosed(l)
	end
	eq({ closed(2), closed(3), closed(4), closed(5), closed(10) }, { -1, -1, -1, 5, 10 })
	child.cmd("YamlFoldLevel 1")
	eq({ closed(5), closed(6), closed(7), closed(10), closed(14), closed(15) }, { -1, -1, 7, -1, -1, 15 })
	child.cmd("YamlFoldLevel 3")
	eq({ closed(19), closed(20) }, { -1, 20 })
	keys("20G^zo")
	eq(closed(20), -1)
	keys("zc")
	eq({ closed(20), child.fn.foldclosedend(20) }, { 20, 34 })
	child.cmd("YamlFoldLevel 99")
	keys("53G^zc")
	eq({ closed(53), child.fn.foldclosedend(53) }, { 53, 54 })
end

return T
