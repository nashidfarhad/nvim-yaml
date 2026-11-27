local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child)

local function at(line, col)
	child.api.nvim_win_set_cursor(0, { line, col })
end

local function buf_lines()
	return child.api.nvim_buf_get_lines(0, 0, -1, false)
end

local function has_msg(text)
	return child.messages():find(text, 1, true) ~= nil
end

T["sorts the mapping the cursor is in, keys move with their children"] = function()
	child.yaml({ "c: 3", "a:", "  z: 1", "  y: 2", "b: 2" })
	at(1, 0)
	child.cmd("YamlSort")
	eq(buf_lines(), { "a:", "  z: 1", "  y: 2", "b: 2", "c: 3" })
end

T["keeps comments with their keys and blank lines in place"] = function()
	child.yaml({ "# about c", "c: 3", "", "# about a", "a: 1", "# trailing", "b: 2" })
	at(2, 0)
	child.cmd("YamlSort")
	eq(buf_lines(), { "# about a", "a: 1", "", "# trailing", "b: 2", "# about c", "c: 3" })
end

T["sorts the top-level mapping from a comment above the first key"] = function()
	child.yaml({ "# about c", "c: 3", "a: 1" })
	at(1, 0)
	child.cmd("YamlSort")
	eq(buf_lines(), { "a: 1", "# about c", "c: 3" })
end

T["from a comment, sorts the mapping of the document below it"] = function()
	child.yaml({ "b: 1", "a: 2", "---", "# second", "d: 1", "c: 2" })
	at(4, 0)
	child.cmd("YamlSort")
	eq(buf_lines(), { "b: 1", "a: 2", "---", "c: 2", "# second", "d: 1" })
end

T["a top-level list is still not a mapping"] = function()
	child.yaml({ "# list", "- b", "- a" })
	at(1, 0)
	child.cmd("YamlSort")
	eq(buf_lines(), { "# list", "- b", "- a" })
	eq(has_msg("no mapping at the cursor"), true)
end

T["sorts a nested mapping from inside it"] = function()
	child.yaml({ "top:", "  b: 1", "  a: 2", "other: 0" })
	at(2, 2)
	child.cmd("YamlSort")
	eq(buf_lines(), { "top:", "  a: 2", "  b: 1", "other: 0" })
end

T["! sorts nested mappings too"] = function()
	child.yaml({ "b:", "  y: 1", "  x:", "    q: 1", "    p: 2", "a: 0" })
	at(1, 0)
	child.cmd("YamlSort!")
	eq(buf_lines(), { "a: 0", "b:", "  x:", "    p: 2", "    q: 1", "  y: 1" })
end

T["keeps << merge keys first"] = function()
	child.yaml({ "base: &b", "  k: 1", "x:", "  z: 1", "  <<: *b", "  a: 2" })
	at(4, 2)
	child.cmd("YamlSort")
	eq(buf_lines(), { "base: &b", "  k: 1", "x:", "  <<: *b", "  a: 2", "  z: 1" })
end

T["sorts mappings inside list items"] = function()
	child.yaml({ "- name: b", "  image: x", "  env: 1" })
	at(1, 2)
	child.cmd("YamlSort")
	eq(buf_lines(), { "- env: 1", "  image: x", "  name: b" })
	eq(child.lua_get("require('nvim-yaml.ts').root(0):has_error()"), false)
end

T["sorts flow mappings"] = function()
	child.yaml({ "a: {z: 1, b: [2], a: 3}" })
	at(1, 4)
	child.cmd("YamlSort")
	eq(buf_lines(), { "a: {a: 3, b: [2], z: 1}" })
end

T["a range sorts only those keys"] = function()
	child.yaml({ "z: 1", "c: 1", "b: 1", "a: 1", "y: 1" })
	child.cmd("2,4YamlSort")
	eq(buf_lines(), { "z: 1", "a: 1", "b: 1", "c: 1", "y: 1" })
end

T["visual mode sorts the selected keys"] = function()
	child.g.mapleader = " "
	child.yaml({ "z: 1", "c: 1", "b: 1", "a: 1", "y: 1" })
	at(2, 0)
	child.type_keys("Vjj", " yS")
	eq(buf_lines(), { "z: 1", "a: 1", "b: 1", "c: 1", "y: 1" })
	eq(child.api.nvim_get_mode().mode, "n")
end

T["is one undo step, even with !"] = function()
	local lines = { "b:", "  y: 1", "  x: 2", "a: 0" }
	child.yaml(lines)
	at(1, 0)
	child.cmd("YamlSort!")
	child.type_keys("u")
	eq(buf_lines(), lines)
end

T["says when there's nothing to do"] = function()
	child.yaml({ "a: 1", "b: 2" })
	child.cmd("YamlSort")
	eq(has_msg("already sorted"), true)
end

T["anchors"] = MiniTest.new_set()

T["anchors"]["refuses to put an alias before its anchor"] = function()
	local lines = { "zeta: &z 1", "alpha: *z" }
	child.yaml(lines)
	child.cmd("YamlSort")
	eq(buf_lines(), lines)
	eq(has_msg("would put an alias before its anchor"), true)
end

T["anchors"]["allows sorting inside an anchored value"] = function()
	child.yaml({ "base: &b", "  z: 1", "  a: 2", "use: *b" })
	at(2, 2)
	child.cmd("YamlSort")
	eq(buf_lines(), { "base: &b", "  a: 2", "  z: 1", "use: *b" })
	child.yaml({ "base: &b", "  z: 1", "  a: 2", "use: *b" })
	at(1, 0)
	child.cmd("YamlSort!")
	eq(buf_lines(), { "base: &b", "  a: 2", "  z: 1", "use: *b" })
end

T["anchors"]["refuses a parse error"] = function()
	child.yaml({ "a:", "  c: [1, 2", "  b: 1" })
	at(3, 2)
	child.cmd("YamlSort")
	eq(buf_lines(), { "a:", "  c: [1, 2", "  b: 1" })
	eq(has_msg("parse error"), true)
end

return T
