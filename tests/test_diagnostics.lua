local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child)

---Lint `lines` and return "line:col code" strings (1-based line, 0-based col).
local function lint(lines, codes)
	child.yaml(lines)
	local items = child.lua_get("require('nvim-yaml.diagnostics').lint(0)")
	local out = {}
	for _, d in ipairs(items) do
		if not codes or vim.tbl_contains(codes, d.code) then
			out[#out + 1] = ("%d:%d %s"):format(d.lnum + 1, d.col, d.code)
		end
	end
	return out, items
end

local function messages_of(lines, code)
	local _, items = lint(lines)
	local out = {}
	for _, d in ipairs(items) do
		if d.code == code then
			out[#out + 1] = d.message
		end
	end
	return out
end

T["fixtures are clean"] = function()
	for _, f in ipairs({ "basic.yaml", "multidoc.yaml", "edge.yaml" }) do
		child.open(f)
		eq(child.lua_get("require('nvim-yaml.diagnostics').lint(0)"), {})
	end
end

T["rules"] = MiniTest.new_set()

T["rules"]["syntax"] = function()
	eq(lint({ "a:", "  b: [1, 2", "c: 3" }, { "syntax" }), { "2:5 syntax" })
end

T["rules"]["syntax errors are placed after the comments above them"] = function()
	local out = lint({ "# about the server", "server:", "\thost: x", "  port: 1" }, { "syntax" })
	eq(#out >= 1, true)
	eq(out[1]:match("^(%d+):") ~= "1", true)
end

T["rules"]["duplicate_keys"] = function()
	eq(messages_of({ "a: 1", "b:", "  x: 1", "  x: 2", "a: 3", "f: {k: 1, k: 2}" }, "duplicate_keys"), {
		"Duplicate key `x` (first on line 3)",
		"Duplicate key `a` (first on line 1)",
		"Duplicate key `k` (first on line 6)",
	})
	eq(lint({ "<<: *a", "<<: *b" }, { "duplicate_keys" }), {})
end

T["rules"]["tabs"] = function()
	eq(lint({ "a:", "\tb: 1" }, { "tabs" }), { "2:0 tabs" })
	eq(lint({ "a: |", "  \tcontent tab" }, { "tabs" }), {})
end

T["rules"]["indentation"] = function()
	local lines = { "a:", "  b: 1", "c:", "    d: 1", "e:", "  f:", "    g: 1", "list:", "- x", "seq:", "  - y" }
	eq(messages_of(lines, "indentation"), { "Indented by 4; the rest of the file uses 2" })
	eq(lint(lines, { "indentation" }), { "4:4 indentation" })
end

T["rules"]["norway"] = function()
	eq(
		lint({ "country: no", "flag: Yes", "on: push", "real: true", "tagged: !!str no", "quoted: 'no'" }, { "norway" }),
		{
			"1:9 norway",
			"2:6 norway",
		}
	)
	eq(messages_of({ "country: NO" }, "norway"), {
		"`NO` is the boolean false in YAML 1.1 (and to many tools); quote it if you mean the text",
	})
end

T["rules"]["numbers"] = function()
	eq(messages_of({ "v: 3.10", "m: 0755", "e: 1e3", "t: 1:30", "id: 0899", "ok: 3.14", "n: 10" }, "numbers"), {
		"`3.10` is the number 3.1; quote it if it's a version or needs its zeros",
		"`0755` is octal (493) in YAML 1.1 and 755 in YAML 1.2; write `0o755` or quote it",
		"`1e3` is the number 1000 in YAML 1.2 (and text in 1.1); quote it if it's text",
		"`1:30` is the number 90 in YAML 1.1 (base 60); quote it if it's a time",
		"`0899` has a leading zero, which some tools drop; quote it if it's an ID or code",
	})
end

T["rules"]["colon_space"] = function()
	eq(
		lint({ "list:", "  - image:nginx", "  - http://x", "  - C:\\x", "  - img: nginx:1.2", "  - 12:30" }, {
			"colon_space",
		}),
		{ "2:4 colon_space" }
	)
end

T["rules"]["anchors"] = function()
	eq(lint({ "a: &x 1", "b: *x", "c: *nope", "d: &x 2", "e: &unused 3", "f: *x" }), {
		"3:3 undefined_alias",
		"4:3 duplicate_anchor",
		"5:3 unused_anchor",
	})
end

T["rules"]["trailing_space"] = function()
	eq(
		lint({ "a: 1  ", "b: |", "  keep  ", "c: 2\t" }, { "trailing_space" }),
		{ "1:4 trailing_space", "4:4 trailing_space" }
	)
end

T["rules"]["final_newline"] = function()
	child.yaml({ "a: 1" })
	child.bo.fixeol = false
	child.bo.eol = false
	eq(child.lua_get("vim.tbl_map(function(d) return d.code end, require('nvim-yaml.diagnostics').lint(0))"), {
		"final_newline",
	})
	child.bo.fixeol = true
	eq(child.lua_get("require('nvim-yaml.diagnostics').lint(0)"), {})
end

T["config"] = MiniTest.new_set()

T["config"]["rules can be turned off or given another severity"] = function()
	child.lua("require('nvim-yaml').setup({ diagnostics = { rules = { norway = false, numbers = 'error' } } })")
	local _, items = lint({ "a: no", "v: 3.10" })
	eq(#items, 1)
	eq(items[1].code, "numbers")
	eq(items[1].severity, vim.diagnostic.severity.ERROR)
end

T["config"]["unknown rules warn and bad severities are rejected"] = function()
	child.lua("require('nvim-yaml').setup({ diagnostics = { rules = { nope = true } } })")
	eq(child.messages():find("unknown diagnostics rule 'nope'", 1, true) ~= nil, true)
	local err =
		child.lua_get("select(2, pcall(require('nvim-yaml').setup, { diagnostics = { rules = { norway = 'loud' } } }))")
	eq(err:find("diagnostics.rules.norway", 1, true) ~= nil, true)
end

T["publishing"] = MiniTest.new_set()

local function published()
	return child.lua_get([[vim.tbl_map(function(d) return (d.lnum + 1) .. ' ' .. d.code end,
		vim.diagnostic.get(0, { namespace = require('nvim-yaml.diagnostics').ns }))]])
end

T["publishing"]["runs when a buffer opens and after edits"] = function()
	child.yaml({ "a: no" })
	vim.uv.sleep(100)
	eq(published(), { "1 norway" })
	child.type_keys("gg$", "ciw", "false", "<Esc>")
	vim.uv.sleep(350)
	eq(published(), {})
end

T["publishing"]["can be turned off"] = function()
	child.lua("require('nvim-yaml').setup({ diagnostics = { enabled = false } })")
	child.yaml({ "a: no" })
	vim.uv.sleep(300)
	eq(published(), {})
end

T["publishing"]["skips files over max_filesize"] = function()
	child.lua("require('nvim-yaml').setup({ max_filesize = 10 })")
	child.yaml({ "a: no", "b: no", "c: no" })
	vim.uv.sleep(300)
	eq(published(), {})
end

T["publishing"]["is cleared when the filetype changes"] = function()
	child.yaml({ "a: no" })
	vim.uv.sleep(100)
	child.bo.filetype = "text"
	eq(published(), {})
end

T["publishing"][":YamlLint fills the location list"] = function()
	child.yaml({ "a: no", "b: 3.10" })
	child.cmd("YamlLint")
	eq(#child.fn.getloclist(0), 2)
	child.yaml({ "a: fine" })
	child.cmd("YamlLint")
	eq(child.messages():find("no problems found", 1, true) ~= nil, true)
end

T["yamlls"] = MiniTest.new_set()

T["yamlls"]["leaves overlapping checks to yamlls while it's attached"] = function()
	child.yaml({ "a: 1", "a: no", "b: *nope" })
	eq(lint({ "a: 1", "a: no", "b: *nope" }), { "2:0 duplicate_keys", "2:3 norway", "3:3 undefined_alias" })
	child.lua("require('tests.fake_yamlls').start()")
	child.lua("vim.wait(1000, function() return #vim.lsp.get_clients({ bufnr = 0, name = 'yamlls' }) > 0 end)")
	local items = child.lua_get("vim.tbl_map(function(d) return d.code end, require('nvim-yaml.diagnostics').lint(0))")
	eq(items, { "norway" })
end

T["yamlls"]["defer_to_yamlls = false keeps them"] = function()
	child.lua("require('nvim-yaml').setup({ diagnostics = { defer_to_yamlls = false } })")
	child.yaml({ "a: 1", "a: 2" })
	child.lua("require('tests.fake_yamlls').start()")
	child.lua("vim.wait(1000, function() return #vim.lsp.get_clients({ bufnr = 0, name = 'yamlls' }) > 0 end)")
	eq(child.lua_get("#require('nvim-yaml.diagnostics').lint(0)"), 1)
end

return T
