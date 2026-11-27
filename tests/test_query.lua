-- yq commands, each run with a yq stub and with yq missing.
local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child, false)

local STUB = vim.fn.fnamemodify("tests/bin/yq-echo", ":p")

local function setup(with_yq)
	child.lua(
		"require('nvim-yaml').setup(...)",
		{ { yq = { cmd = with_yq and STUB or "definitely-not-yq", timeout_ms = 2000 } } }
	)
end

local function wait(cond)
	eq(child.lua_get("vim.wait(2000, function() return " .. cond .. " end, 20)"), true)
end

local function scratch(name)
	return child.lua_get(
		"(function(n) local b = vim.fn.bufnr(n); return b ~= -1 and vim.api.nvim_buf_get_lines(b, 0, -1, false) or nil end)(...)",
		{ name }
	)
end

local function has_msg(text)
	return child.messages():find(text, 1, true) ~= nil
end

-- (command, scratch buffer or nil, expected first line from the stub)
local CASES = {
	{ "YamlQuery .spec", "nvim-yaml://query", "# yq eval .spec -" },
	{ "YamlResolved", "nvim-yaml://resolved", "# yq eval explode(.) -" },
	{ "YamlToJson!", "nvim-yaml://json", "# yq eval -o=json . -" },
}

T["with yq"] = MiniTest.new_set({ parametrize = CASES })
T["with yq"]["runs yq and shows the result"] = function(cmd, name, first)
	setup(true)
	child.yaml({ "spec: 1" })
	child.cmd(cmd)
	wait(("vim.fn.bufnr(%q) ~= -1"):format(name))
	eq(scratch(name), { first, "spec: 1" })
end

T["without yq"] = MiniTest.new_set({ parametrize = CASES })
T["without yq"]["shows one clear error and does nothing"] = function(cmd, name)
	setup(false)
	child.yaml({ "spec: 1" })
	local feature = ":" .. cmd:match("^(%S+)")
	MiniTest.expect.error(function()
		child.cmd(cmd)
	end, vim.pesc(("nvim-yaml: %s needs yq v4 (https://github.com/mikefarah/yq). Install: "):format(feature)))
	vim.uv.sleep(100)
	eq(scratch(name), vim.NIL)
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "spec: 1" })
end

T[":YamlQuery"] = MiniTest.new_set()

T[":YamlQuery"]["! replaces the buffer, or a range"] = function()
	setup(true)
	child.yaml({ "a: 1", "b:", "  c: 2" })
	child.cmd("3YamlQuery! .c")
	wait("vim.api.nvim_buf_line_count(0) == 4")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "a: 1", "b:", "# yq eval .c -", "c: 2" })
end

T[":YamlQuery"]["reports yq errors"] = function()
	setup(true)
	child.yaml({ "a: 1" })
	child.lua("_G.errors = {}; vim.notify = function(m, l) table.insert(_G.errors, m) end")
	child.cmd("YamlQuery fail")
	wait("#_G.errors > 0")
	eq(child.lua_get("_G.errors[1]"), "nvim-yaml: :YamlQuery: yq failed: Error: bad expression")
end

T[":YamlQuery"]["remembers expressions for completion and the prompt"] = function()
	setup(true)
	child.yaml({ "a: 1" })
	child.cmd("YamlQuery .a")
	child.cmd("YamlQuery .b")
	child.cmd("YamlQuery .a")
	eq(child.fn.getcompletion("YamlQuery .", "cmdline"), { ".a", ".b" })
	child.lua("vim.ui.input = function(opts, cb) _G.default = opts.default; cb(nil) end")
	child.cmd("YamlQuery")
	eq(child.lua_get("_G.default"), ".a")
end

T[":YamlResolved is read-only"] = function()
	setup(true)
	child.yaml({ "a: 1" })
	child.cmd("YamlResolved")
	wait("vim.fn.bufnr('nvim-yaml://resolved') ~= -1")
	eq(child.lua_get("vim.bo[vim.fn.bufnr('nvim-yaml://resolved')].modifiable"), false)
end

T["health lists the yq commands"] = function()
	setup(true)
	child.cmd("checkhealth nvim-yaml")
	local out = table.concat(child.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
	eq(out:find("Enables: :YamlQuery, :YamlResolved, :YamlToJson!", 1, true) ~= nil, true)
	eq(has_msg("error"), false)
end

return T
