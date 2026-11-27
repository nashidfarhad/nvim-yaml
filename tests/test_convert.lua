local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child)

local convert = require("nvim-yaml.convert")

local function to_json(lines)
	child.yaml(lines)
	return child.lua_get("{ require('nvim-yaml.convert').yaml_to_json(0) }")
end

local function compact(lines)
	-- JSON without whitespace, for short assertions
	child.yaml(lines)
	return child.lua_get([[(function()
		local c = require('nvim-yaml.convert')
		local out = {}
		for _, doc in ipairs(require('nvim-yaml.ts').documents(0)) do
			local v, err = c.from_node(0, require('nvim-yaml.ts').document_value(doc))
			if err then return 'ERR: ' .. err end
			out[#out + 1] = c.encode(v, false)
		end
		return table.concat(out, ' ')
	end)()]])
end

T["YAML → JSON"] = MiniTest.new_set()

T["YAML → JSON"]["pretty-prints in document order"] = function()
	eq(to_json({ "b: 1", "a:", "  - x", "  - {k: v}" }), {
		'{\n  "b": 1,\n  "a": [\n    "x",\n    {\n      "k": "v"\n    }\n  ]\n}',
	})
end

T["YAML → JSON"]["resolves the YAML 1.2 core schema"] = function()
	eq(
		compact({ "[~, null, '', true, False, 007, 0x1F, 0o17, .5, 1., 1e3, +2, -0.25, .inf, yes, \"3\", 'x']" }),
		'[null,null,"",true,false,7,31,15,0.5,1.0,1e3,2,-0.25,".inf","yes","3","x"]'
	)
end

T["YAML → JSON"]["honours core tags"] = function()
	eq(
		compact({ "[!!str 1, !!int '2', !!float '3.5', !!bool 'true', !!null '', !custom x]" }),
		'["1",2,3.5,true,null,"x"]'
	)
	eq(compact({ "a: !!int nope" }), "ERR: `nope` isn't a valid !!int")
end

T["YAML → JSON"]["expands aliases and << merges"] = function()
	eq(
		compact({ "base: &b {cpu: 1, mem: 2}", "extra: &e {gpu: 1}", "web:", "  <<: [*b, *e]", "  cpu: 4", "copy: *b" }),
		'{"base":{"cpu":1,"mem":2},"extra":{"gpu":1},"web":{"cpu":4,"mem":2,"gpu":1},"copy":{"cpu":1,"mem":2}}'
	)
	eq(compact({ "a: *missing" }), "ERR: *missing has no anchor before it")
end

T["YAML → JSON"]["handles strings, keys and empty values"] = function()
	eq(
		compact({ "text: |", "  a", "  b", "folded: >-", "  x", "  y", '"q": "tab\\there"', "123: n", "e:" }),
		[[{"text":"a\nb\n","folded":"x y","q":"tab\there","123":"n","e":null}]]
	)
end

T["YAML → JSON"]["several documents become several values"] = function()
	eq(compact({ "a: 1", "---", "- 2" }), '{"a":1} [2]')
end

T["YAML → JSON"]["refuses YAML with a syntax error"] = function()
	eq(to_json({ "a: [1, 2" }), { vim.NIL, "the YAML has a syntax error" })
end

T["JSON → YAML"] = MiniTest.new_set()

T["JSON → YAML"]["keeps key order and number text"] = function()
	eq(convert.json_to_yaml('{"z": 1.50, "a": {"list": [1, {"k": "v", "n": [true, null]}], "e": {}, "f": []}}', 2), {
		"z: 1.50",
		"a:",
		"  list:",
		"    - 1",
		"    - k: v",
		'      "n":', -- `n` is a boolean in YAML 1.1, so it's quoted
		"        - true",
		"        - null",
		"  e: {}",
		"  f: []",
	})
end

T["JSON → YAML"]["quotes strings that would change type, and keys too"] = function()
	eq(convert.json_to_yaml('{"on": "yes", "port": "8080", "s": "plain text", "c": "a: b", "": 1}', 2), {
		'"on": "yes"',
		'port: "8080"',
		"s: plain text",
		'c: "a: b"',
		'"": 1',
	})
end

T["JSON → YAML"]["writes multi-line strings as block scalars"] = function()
	eq(convert.json_to_yaml('{"msg": "line 1\\nline 2\\n", "list": ["a\\nb"]}', 2), {
		"msg: |",
		"  line 1",
		"  line 2",
		"list:",
		"  - |-",
		"    a",
		"    b",
	})
end

T["JSON → YAML"]["several values become documents"] = function()
	eq(convert.json_to_yaml('{"a": 1}\n{"b": 2}', 2), { "a: 1", "---", "b: 2" })
end

T["JSON → YAML"]["decodes escapes, including surrogate pairs"] = function()
	local values = convert.decode('["\\u00e9", "\\ud83d\\ude00", "a\\/b"]')
	eq(values[1].items, { "é", "😀", "a/b" })
end

T["JSON → YAML"]["reports invalid JSON with its position"] = function()
	eq({ convert.decode('{"a": 1,\n "b" 2}') }, { nil, "expected ':' at line 2, column 6" })
	eq({ convert.decode("[1, 2") }, { nil, "expected ',' or ']' at line 1, column 6" })
	eq({ convert.decode("1-2") }, { nil, "unexpected '-' at line 1, column 2" })
end

T["round trip"] = function()
	local json =
		'{\n  "name": "app",\n  "replicas": 3,\n  "ports": [\n    80,\n    443\n  ],\n  "env": {\n    "MODE": "prod",\n    "DEBUG": "false"\n  }\n}'
	child.yaml({ "" })
	child.api.nvim_buf_set_lines(0, 0, -1, false, vim.split(json, "\n"))
	child.cmd("JsonToYaml")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), {
		"name: app",
		"replicas: 3",
		"ports:",
		"  - 80",
		"  - 443",
		"env:",
		"  MODE: prod",
		'  DEBUG: "false"',
	})
	eq(child.lua_get("require('nvim-yaml.convert').yaml_to_json(0)"), json)
end

T["commands"] = MiniTest.new_set()

T["commands"][":YamlToJson shows JSON in a scratch split"] = function()
	child.yaml({ "a: 1" })
	child.cmd("YamlToJson")
	eq(child.api.nvim_buf_get_name(0):match("nvim%-yaml://json$") ~= nil, true)
	eq(child.bo.filetype, "json")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "{", '  "a": 1', "}" })
end

T["commands"][":YamlToJson on a range converts just that part"] = function()
	child.yaml({ "top:", "  inner:", "    k: v", "other: 1" })
	child.cmd("2,3YamlToJson")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "{", '  "inner": {', '    "k": "v"', "  }", "}" })
end

T["commands"][":JsonToYaml on a range keeps its indentation"] = function()
	child.yaml({ "config:", '  {"a": 1, "b": [2]}' })
	child.cmd("2JsonToYaml")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { "config:", "  a: 1", "  b:", "    - 2" })
end

T["commands"][":JsonToYaml reports bad JSON and changes nothing"] = function()
	child.yaml({ '{"a": }' })
	MiniTest.expect.error(function()
		child.cmd("JsonToYaml")
	end, "invalid JSON")
	eq(child.api.nvim_buf_get_lines(0, 0, -1, false), { '{"a": }' })
end

return T
