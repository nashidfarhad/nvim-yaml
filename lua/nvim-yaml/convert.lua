---@mod nvim-yaml.convert YAML ↔ JSON without external tools
---
--- YAML → JSON walks the Tree-sitter tree. It follows the YAML 1.2 core schema (null, bool, int,
--- float; everything else is a string), expands aliases and `<<` merge keys, honours `!!str`,
--- `!!int`, `!!float`, `!!bool`, `!!null`, and ignores other tags. `.inf` / `.nan` have no JSON form
--- and become strings. Several documents become several JSON values, one after another (like yq).
---
--- JSON → YAML uses a small order-preserving JSON parser, so keys keep their order and numbers
--- keep their exact text.

local ts = require("nvim-yaml.ts")
local scalar = require("nvim-yaml.scalar")

local M = {}

M.NULL = setmetatable({}, {
	__tostring = function()
		return "null"
	end,
})

---@class NvimYamlJsonObject
---@field kind "object"
---@field keys string[]
---@field values table<string, any>

---@class NvimYamlJsonArray
---@field kind "array"
---@field items any[]

---@class NvimYamlJsonNumber
---@field kind "number"
---@field text string

local function object()
	return { kind = "object", keys = {}, values = {} }
end

local function set(obj, key, value)
	if obj.values[key] == nil then
		obj.keys[#obj.keys + 1] = key
	end
	obj.values[key] = value
end

local function number(text)
	return { kind = "number", text = text }
end

-- YAML 1.2 core schema --------------------------------------------------------------

local function normalize_float(text)
	text = text:gsub("^%+", "")
	local sign = text:match("^%-") and "-" or ""
	text = text:gsub("^%-", "")
	if text:sub(1, 1) == "." then
		text = "0" .. text
	end
	text = text:gsub("%.([eE])", ".0%1"):gsub("%.$", ".0")
	return sign .. text
end

local function normalize_int(text)
	local sign = text:match("^%-") and "-" or ""
	local digits = text:gsub("^[-+]", ""):gsub("^0+(%d)", "%1")
	return sign .. digits
end

---Resolve a plain scalar's text to a JSON value.
---@param text string
---@return any
function M.resolve_plain(text)
	if text == "" or text == "~" or text == "null" or text == "Null" or text == "NULL" then
		return M.NULL
	end
	if text == "true" or text == "True" or text == "TRUE" then
		return true
	end
	if text == "false" or text == "False" or text == "FALSE" then
		return false
	end
	if text:match("^[-+]?%d+$") then
		return number(normalize_int(text))
	end
	if text:match("^0o[0-7]+$") then
		return number(tostring(tonumber(text:sub(3), 8)))
	end
	if text:match("^0x%x+$") then
		return number(tostring(tonumber(text:sub(3), 16)))
	end
	if text:match("^[-+]?%.%d+$") or text:match("^[-+]?%d+%.%d*$") then
		return number(normalize_float(text))
	end
	if text:match("^[-+]?%.?%d+[eE][-+]?%d+$") or text:match("^[-+]?%d+%.%d*[eE][-+]?%d+$") then
		return number(normalize_float(text))
	end
	return text
end

local function apply_tag(tag, text, quoted)
	if tag == "!!str" then
		return text
	elseif tag == "!!null" then
		return M.NULL
	elseif tag == "!!bool" then
		return M.resolve_plain(text) == true
	elseif tag == "!!int" or tag == "!!float" then
		local v = M.resolve_plain(text)
		if type(v) == "table" and v.kind == "number" then
			return v
		end
		return nil
	end
	return quoted and text or M.resolve_plain(text)
end

-- YAML → value ---------------------------------------------------------------------

---Convert a YAML value node (flow_node/block_node, or nil) to a JSON value.
---@param buf integer
---@param node TSNode?
---@param seen? table<integer, boolean> anchors being expanded (cycle guard)
---@return any value, string? err
function M.from_node(buf, node, seen)
	seen = seen or {}
	if not node then
		return M.NULL
	end
	local tag
	for child in node:iter_children() do
		if child:type() == "tag" then
			tag = vim.treesitter.get_node_text(child, buf)
		end
	end
	local c = ts.content(node)
	if not c then
		return M.NULL
	end
	local t = c:type()
	if t == "alias" then
		local anchors = require("nvim-yaml.anchors")
		local r, col = c:start()
		local kind, al = anchors.at(buf, r, col)
		if kind ~= "alias" or not al.target then
			return nil, ("*%s has no anchor before it"):format(vim.treesitter.get_node_text(c, buf):sub(2))
		end
		if seen[al.target] then
			return nil, ("*%s refers to itself"):format(al.name)
		end
		seen[al.target] = true
		local an = anchors.index(buf).anchors[al.target]
		local v, err = M.from_node(buf, anchors.value_node(buf, an), seen)
		seen[al.target] = nil
		return v, err
	elseif ts.MAPPINGS[t] then
		local obj, merges = object(), {}
		for child in c:iter_children() do
			local is_pair = ts.PAIRS[child:type()]
			if is_pair or child:type() == "flow_node" then
				local knode = is_pair and child:field("key")[1] or child
				local vnode = is_pair and child:field("value")[1] or nil
				local key, err = M.from_node(buf, knode, seen)
				if err then
					return nil, err
				end
				local is_merge = knode
					and ts.content(knode)
					and ts.content(knode):type() == "plain_scalar"
					and key == "<<"
				local value
				value, err = M.from_node(buf, vnode, seen)
				if err then
					return nil, err
				end
				if is_merge then
					merges[#merges + 1] = value
				else
					set(obj, M.key_string(key), value)
				end
			end
		end
		-- `<<`: keys from merged mappings that aren't set explicitly; earlier ones win
		for _, m in ipairs(merges) do
			local list = (type(m) == "table" and m.kind == "array") and m.items or { m }
			for _, src in ipairs(list) do
				if type(src) ~= "table" or src.kind ~= "object" then
					return nil, "`<<` needs a mapping or a list of mappings"
				end
				for _, k in ipairs(src.keys) do
					if obj.values[k] == nil then
						set(obj, k, src.values[k])
					end
				end
			end
		end
		return obj
	elseif ts.SEQUENCES[t] then
		local arr = { kind = "array", items = {} }
		for _, item, v in ts.iter_items(c) do
			local value, err
			if item:type() == "flow_pair" then
				local key
				key, err = M.from_node(buf, item:field("key")[1], seen)
				if err then
					return nil, err
				end
				value, err = M.from_node(buf, item:field("value")[1], seen)
				local o = object()
				set(o, M.key_string(key), value)
				value = o
			else
				value, err = M.from_node(buf, v, seen)
			end
			if err then
				return nil, err
			end
			arr.items[#arr.items + 1] = value
		end
		return arr
	elseif t == "block_scalar" then
		local lines = vim.split(vim.treesitter.get_node_text(c, buf), "\n")
		local r = c:start()
		local l = vim.api.nvim_buf_get_lines(buf, r, r + 1, false)[1] or ""
		local text = scalar.block_value(lines, #l:match("^ *"))
		return apply_tag(tag, text, true)
	elseif t == "double_quote_scalar" or t == "single_quote_scalar" then
		return apply_tag(tag, ts.scalar_text(c, buf), true)
	elseif t == "plain_scalar" then
		local text = ts.scalar_text(c, buf)
		local v = apply_tag(tag, text, false)
		if v == nil then
			return nil, ("`%s` isn't a valid %s"):format(text, tag)
		end
		return v
	end
	return vim.treesitter.get_node_text(c, buf)
end

---JSON object keys must be strings.
function M.key_string(v)
	if type(v) == "string" then
		return v
	end
	if v == M.NULL then
		return "null"
	end
	if type(v) == "boolean" then
		return tostring(v)
	end
	if type(v) == "table" and v.kind == "number" then
		return v.text
	end
	return M.encode(v, false)
end

-- JSON encode ------------------------------------------------------------------------

local ESC =
	{ ['"'] = '\\"', ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f", ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t" }

local function json_string(s)
	return '"' .. s:gsub('[%c"\\]', function(c)
		return ESC[c] or ("\\u%04x"):format(c:byte())
	end) .. '"'
end

---Encode a JSON value. Pretty-printed with 2 spaces unless `pretty` is false.
---@param v any
---@param pretty? boolean
---@return string
function M.encode(v, pretty)
	if pretty == nil then
		pretty = true
	end
	local out = {}
	local function emit(x, indent)
		local nl = pretty and ("\n" .. ("  "):rep(indent + 1)) or ""
		local close_nl = pretty and ("\n" .. ("  "):rep(indent)) or ""
		local sep = pretty and ": " or ":"
		if x == M.NULL or x == nil then
			out[#out + 1] = "null"
		elseif type(x) == "boolean" then
			out[#out + 1] = tostring(x)
		elseif type(x) == "string" then
			out[#out + 1] = json_string(x)
		elseif x.kind == "number" then
			out[#out + 1] = x.text
		elseif x.kind == "array" then
			if #x.items == 0 then
				out[#out + 1] = "[]"
				return
			end
			out[#out + 1] = "["
			for i, item in ipairs(x.items) do
				out[#out + 1] = nl
				emit(item, indent + 1)
				if i < #x.items then
					out[#out + 1] = ","
				end
			end
			out[#out + 1] = close_nl .. "]"
		elseif x.kind == "object" then
			if #x.keys == 0 then
				out[#out + 1] = "{}"
				return
			end
			out[#out + 1] = "{"
			for i, k in ipairs(x.keys) do
				out[#out + 1] = nl .. json_string(k) .. sep
				emit(x.values[k], indent + 1)
				if i < #x.keys then
					out[#out + 1] = ","
				end
			end
			out[#out + 1] = close_nl .. "}"
		end
	end
	emit(v, 0)
	return table.concat(out)
end

---JSON text for the documents of `buf` (or of rows [r1, r2] only, de-indented).
---@param buf integer
---@return string? json, string? err
function M.yaml_to_json(buf)
	local docs = ts.documents(buf)
	local root = ts.root(buf)
	if root and root:has_error() then
		return nil, "the YAML has a syntax error"
	end
	local parts = {}
	for _, doc in ipairs(docs) do
		local v, err = M.from_node(buf, ts.document_value(doc))
		if err then
			return nil, err
		end
		parts[#parts + 1] = M.encode(v)
	end
	if #parts == 0 then
		return "null"
	end
	return table.concat(parts, "\n")
end

-- JSON decode (order-preserving) --------------------------------------------------------

---Parse JSON text. Several top-level values (as yq prints them) are allowed.
---@param text string
---@return any[]? values, string? err
function M.decode(text)
	local i, n = 1, #text
	local function pos()
		local line, col = 1, 1
		for j = 1, i - 1 do
			if text:sub(j, j) == "\n" then
				line, col = line + 1, 1
			else
				col = col + 1
			end
		end
		return ("line %d, column %d"):format(line, col)
	end
	local function fail(msg)
		error({ msg = msg .. " at " .. pos() }, 0)
	end
	local function ws()
		i = text:find("[^ \t\r\n]", i) or (n + 1)
	end
	local parse
	local function str()
		i = i + 1
		local buf = {}
		while true do
			local c = text:sub(i, i)
			if c == "" then
				fail("unterminated string")
			elseif c == '"' then
				i = i + 1
				return table.concat(buf)
			elseif c == "\\" then
				local e = text:sub(i + 1, i + 1)
				local map =
					{ ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t" }
				if map[e] then
					buf[#buf + 1] = map[e]
					i = i + 2
				elseif e == "u" then
					local hex = text:sub(i + 2, i + 5)
					local cp = tonumber(hex, 16)
					if not cp or #hex ~= 4 then
						fail("bad \\u escape")
					end
					i = i + 6
					if cp >= 0xD800 and cp <= 0xDBFF and text:sub(i, i + 1) == "\\u" then
						local lo = tonumber(text:sub(i + 2, i + 5), 16)
						if lo and lo >= 0xDC00 and lo <= 0xDFFF then
							cp = 0x10000 + (cp - 0xD800) * 0x400 + (lo - 0xDC00)
							i = i + 6
						end
					end
					buf[#buf + 1] = vim.fn.nr2char(cp)
				else
					fail("bad escape")
				end
			elseif c:byte() < 32 then
				fail("control character in string")
			else
				local j = text:find('["\\%c]', i)
				j = j or (n + 1)
				buf[#buf + 1] = text:sub(i, j - 1)
				i = j
			end
		end
	end
	function parse()
		ws()
		local c = text:sub(i, i)
		if c == "{" then
			i = i + 1
			local obj = object()
			ws()
			if text:sub(i, i) == "}" then
				i = i + 1
				return obj
			end
			while true do
				ws()
				if text:sub(i, i) ~= '"' then
					fail("expected a string key")
				end
				local k = str()
				ws()
				if text:sub(i, i) ~= ":" then
					fail("expected ':'")
				end
				i = i + 1
				set(obj, k, parse())
				ws()
				local d = text:sub(i, i)
				i = i + 1
				if d == "}" then
					return obj
				elseif d ~= "," then
					i = i - 1
					fail("expected ',' or '}'")
				end
			end
		elseif c == "[" then
			i = i + 1
			local arr = { kind = "array", items = {} }
			ws()
			if text:sub(i, i) == "]" then
				i = i + 1
				return arr
			end
			while true do
				arr.items[#arr.items + 1] = parse()
				ws()
				local d = text:sub(i, i)
				i = i + 1
				if d == "]" then
					return arr
				elseif d ~= "," then
					i = i - 1
					fail("expected ',' or ']'")
				end
			end
		elseif c == '"' then
			return str()
		elseif text:sub(i, i + 3) == "true" then
			i = i + 4
			return true
		elseif text:sub(i, i + 4) == "false" then
			i = i + 5
			return false
		elseif text:sub(i, i + 3) == "null" then
			i = i + 4
			return M.NULL
		end
		local int = text:match("^-?%d+", i)
		if int then
			local j = i + #int
			local frac = text:match("^%.%d+", j) or ""
			j = j + #frac
			local exp = text:match("^[eE][-+]?%d+", j) or ""
			j = j + #exp
			local num = text:sub(i, j - 1)
			i = j
			return number(num)
		end
		fail(c == "" and "unexpected end of input" or ("unexpected '%s'"):format(c))
	end
	local values = {}
	local ok, err = pcall(function()
		ws()
		while i <= n do
			values[#values + 1] = parse()
			local before = i
			ws()
			-- values in a stream need whitespace between them unless one ends with } ] or "
			if i <= n and i == before and not text:sub(i - 1, i - 1):match('[%]}"]') then
				fail(("unexpected '%s'"):format(text:sub(i, i)))
			end
		end
	end)
	if not ok then
		return nil, type(err) == "table" and err.msg or tostring(err)
	end
	if #values == 0 then
		return nil, "no JSON value"
	end
	return values
end

-- value → YAML ------------------------------------------------------------------------

local function is_empty(v)
	return type(v) == "table" and ((v.kind == "object" and #v.keys == 0) or (v.kind == "array" and #v.items == 0))
end

local function is_collection(v)
	return type(v) == "table" and (v.kind == "object" or v.kind == "array") and not is_empty(v)
end

---One-line YAML text for a scalar or empty collection, or nil for multi-line strings.
local function inline(v)
	if v == M.NULL then
		return "null"
	elseif type(v) == "boolean" then
		return tostring(v)
	elseif type(v) == "string" then
		return scalar.flow(v)
	elseif v.kind == "number" then
		return v.text
	elseif is_empty(v) then
		return v.kind == "object" and "{}" or "[]"
	end
end

---YAML lines for a JSON value at `indent`.
---@param v any
---@param indent integer
---@param sw integer
---@return string[]
function M.to_yaml(v, indent, sw)
	local pad = (" "):rep(indent)
	local out = {}
	local function block_string(s, prefix, content_indent)
		if type(s) == "string" and s:find("\n") then
			local header, lines = scalar.block(s, "|", content_indent)
			if header then
				out[#out + 1] = prefix .. " " .. header
				vim.list_extend(out, lines)
				return true
			end
		end
		return false
	end
	if type(v) == "table" and v.kind == "object" and not is_empty(v) then
		for _, k in ipairs(v.keys) do
			local key = scalar.flow(k)
			local val = v.values[k]
			if is_collection(val) then
				out[#out + 1] = pad .. key .. ":"
				vim.list_extend(out, M.to_yaml(val, indent + sw, sw))
			elseif not block_string(val, pad .. key .. ":", indent + sw) then
				out[#out + 1] = pad .. key .. ": " .. inline(val)
			end
		end
	elseif type(v) == "table" and v.kind == "array" and not is_empty(v) then
		for _, item in ipairs(v.items) do
			if is_collection(item) then
				local inner = M.to_yaml(item, indent + 2, sw)
				inner[1] = pad .. "- " .. vim.trim(inner[1])
				vim.list_extend(out, inner)
			elseif not block_string(item, pad .. "-", indent + 2) then
				out[#out + 1] = pad .. "- " .. inline(item)
			end
		end
	else
		if not block_string(v, pad .. "", indent + sw) then
			out[#out + 1] = pad .. inline(v)
		else
			out[1] = vim.trim(out[1])
		end
	end
	return out
end

---YAML lines for JSON text (several values become several documents).
---@param text string
---@param sw integer
---@return string[]? lines, string? err
function M.json_to_yaml(text, sw)
	local values, err = M.decode(text)
	if not values then
		return nil, err
	end
	local out = {}
	for i, v in ipairs(values) do
		if i > 1 then
			out[#out + 1] = "---"
		end
		vim.list_extend(out, M.to_yaml(v, 0, sw))
	end
	return out
end

return M
