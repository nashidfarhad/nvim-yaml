local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child, false)

local function use(stub)
	local cmd = stub and vim.fn.fnamemodify("tests/bin/yq-" .. stub, ":p") or "definitely-not-yq"
	child.lua("require('nvim-yaml').setup({ yq = { cmd = ..., timeout_ms = 300 } })", { cmd })
end

local function detect()
	return child.lua_get(
		"(function() local i = require('nvim-yaml.yq').detect(true); return { i.kind, i.available, i.version } end)()"
	)
end

T["detect()"] = MiniTest.new_set()

T["detect()"]["finds mikefarah yq v4"] = function()
	use("mikefarah")
	eq(detect(), { "mikefarah", true, "4.44.3" })
end

T["detect()"]["rejects mikefarah yq older than v4"] = function()
	use("old")
	eq(detect(), { "mikefarah", false, "3.4.1" })
end

T["detect()"]["recognises the Python yq"] = function()
	use("python")
	eq(detect(), { "python", false, "3.4.3" })
end

T["detect()"]["handles other programs and a missing yq"] = function()
	use("other")
	eq(detect()[1], "unknown")
	use(nil)
	eq(detect(), { "missing", false })
end

T["require()"] = MiniTest.new_set()

T["require()"]["shows one clear error when yq is missing"] = function()
	use(nil)
	eq(child.lua_get("require('nvim-yaml.yq').require(':YamlQuery')"), false)
	local msg = child.messages()
	eq(msg:find("nvim-yaml: :YamlQuery needs yq v4 (https://github.com/mikefarah/yq). Install: ", 1, true) ~= nil, true)
	eq(msg:find("stack traceback", 1, true), nil)
end

T["require()"]["names the Python yq problem"] = function()
	use("python")
	child.lua_get("require('nvim-yaml.yq').require(':YamlQuery')")
	eq(child.messages():find("is the Python yq, a different tool", 1, true) ~= nil, true)
end

T["require()"]["passes with yq v4"] = function()
	use("mikefarah")
	eq(child.lua_get("require('nvim-yaml.yq').require(':YamlQuery')"), true)
end

T["run()"] = MiniTest.new_set()

local function run(args, input)
	child.lua(
		[[
		_G.result = nil
		local args, input = ...
		require('nvim-yaml.yq').run(':Test', args, input, function(ok, out) _G.result = { ok, out } end)
	]],
		{ args, input }
	)
	local done = child.lua_get("vim.wait(2000, function() return _G.result ~= nil end, 10)")
	eq(done, true)
	return child.lua_get("_G.result")
end

T["run()"]["passes stdin and returns stdout"] = function()
	use("mikefarah")
	eq(run({ "." }, "a: 1\n"), { true, "a: 1\n" })
end

T["run()"]["reports yq errors"] = function()
	use("mikefarah")
	eq(run({ "fail" }, ""), { false, "nvim-yaml: :Test: yq failed: Error: bad expression" })
end

T["run()"]["times out"] = function()
	use("mikefarah")
	eq(run({ "sleep" }, ""), { false, "nvim-yaml: :Test: yq timed out after 300 ms" })
end

T["run()"]["does nothing (but explain) when yq is missing"] = function()
	use(nil)
	child.lua([[
		_G.called = false
		require('nvim-yaml.yq').run(':Test', { '.' }, '', function() _G.called = true end)
	]])
	child.lua("vim.wait(100)")
	eq(child.lua_get("_G.called"), false)
	eq(child.messages():find(":Test needs yq v4", 1, true) ~= nil, true)
end

return T
