---@mod nvim-yaml.path Paths: node -> segments, segments <-> strings, segments -> node

local ts = require("nvim-yaml.ts")
local cache = require("nvim-yaml.cache")

local M = {}

---@alias NvimYamlSegment string|integer  string = mapping key, integer = 0-based sequence index

---@class NvimYamlPathResult
---@field segments NvimYamlSegment[]
---@field approximate boolean true when computed from indentation because of a parse error

---Segments for the path from the document root down to `node`.
---@param node TSNode
---@param buf integer
---@return NvimYamlSegment[] segments, boolean in_error
function M.from_node(node, buf)
	local rev, in_error = {}, false
	local n = node
	while n do
		local t = n:type()
		if t == "document" or t == "stream" then
			break
		end
		if t == "ERROR" then
			in_error = true
		end
		if ts.PAIRS[t] then
			rev[#rev + 1] = ts.key_text(n, buf)
		end
		if ts.is_item(n) then
			rev[#rev + 1] = ts.item_index(n)
		end
		n = n:parent()
	end
	local segs = {}
	for i = #rev, 1, -1 do
		segs[#segs + 1] = rev[i]
	end
	return segs, in_error
end

-- Indentation fallback ------------------------------------------------------

local function parse_line(line)
	-- Returns indent, list of { col, kind = "item"|"key", key = string }
	local indent = #(line:match("^ *"))
	local rest = line:sub(indent + 1)
	if rest == "" or rest:sub(1, 1) == "#" then
		return indent, nil
	end
	local elems, col = {}, indent
	while true do
		local dash = rest:match("^%-%s+") or (rest == "-" and "-")
		if not dash then
			break
		end
		elems[#elems + 1] = { col = col, kind = "item" }
		col = col + #dash
		rest = rest:sub(#dash + 1)
	end
	local key = rest:match('^"(.-)"%s*:%s') or rest:match('^"(.-)"%s*:$')
	if not key then
		key = rest:match("^'(.-)'%s*:%s") or rest:match("^'(.-)'%s*:$")
		key = key and key:gsub("''", "'")
	end
	if not key and not rest:match("^[%[{#&*!|>]") then
		key = rest:match("^(.-)%s*:%s") or rest:match("^(.-)%s*:$")
	end
	if key then
		elems[#elems + 1] = { col = col, kind = "key", key = key }
	end
	return indent, elems
end

---Approximate path from indentation, for when the tree has a parse error at the cursor.
---@param buf integer
---@param row integer 0-based
---@return NvimYamlSegment[]
function M.from_indent(buf, row)
	local lines = vim.api.nvim_buf_get_lines(buf, 0, row + 1, false)
	local rev = {}
	local cur = lines[row + 1] or ""
	local limit = #(cur:match("^ *")) + 1
	if cur:match("^%s*$") then
		limit = math.huge
	end

	local function count_items(at_row, col)
		local idx = 0
		for r = at_row - 1, 1, -1 do
			local indent, elems = parse_line(lines[r])
			if elems then
				if indent < col then
					break
				end
				if indent == col and elems[1] and elems[1].kind == "item" then
					idx = idx + 1
				end
			end
			if lines[r]:match("^%-%-%-") then
				break
			end
		end
		return idx
	end

	for r = row + 1, 1, -1 do
		local line = lines[r]
		if r <= row and line:match("^%-%-%-") then
			break
		end
		local indent, elems = parse_line(line)
		if elems and indent < limit then
			for i = #elems, 1, -1 do
				local e = elems[i]
				if e.col < limit then
					if e.kind == "key" then
						rev[#rev + 1] = e.key
					else
						rev[#rev + 1] = count_items(r, e.col)
					end
					limit = e.col
				end
			end
			if limit == 0 then
				break
			end
		end
	end
	local segs = {}
	for i = #rev, 1, -1 do
		segs[#segs + 1] = rev[i]
	end
	return segs
end

---Path at a position (0-based row/col).
---@param buf integer
---@param row integer
---@param col integer
---@return NvimYamlPathResult?
function M.at(buf, row, col)
	local node = ts.node_at(buf, row, col)
	if not node then
		return nil
	end
	local segs, in_error = M.from_node(node, buf)
	if in_error then
		return { segments = M.from_indent(buf, row), approximate = true }
	end
	return { segments = segs, approximate = false }
end

---Path at the cursor of a window.
---@param win? integer
---@return NvimYamlPathResult?
function M.at_cursor(win)
	win = (win == nil or win == 0) and vim.api.nvim_get_current_win() or win
	local buf = vim.api.nvim_win_get_buf(win)
	local pos = vim.api.nvim_win_get_cursor(win)
	return M.at(buf, pos[1] - 1, pos[2])
end

-- Formatting ----------------------------------------------------------------

local function quote(s)
	return '"' .. s:gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("\n", "\\n"):gsub("\t", "\\t") .. '"'
end

local function is_ident(s)
	return s:match("^[%a_][%w_]*$") ~= nil
end

---Format segments as a string.
---  dot:     a.list[0]["c.d"]     (keys with . [ ] " or spaces are bracket-quoted)
---  jq:      .a.list[0]["c.d"]    (valid jq/yq; non-identifier keys are bracket-quoted)
---  bracket: ["a"]["list"][0]["c.d"]
---@param segs NvimYamlSegment[]
---@param fmt? "dot"|"jq"|"bracket"
---@return string
function M.format(segs, fmt)
	fmt = fmt or "dot"
	local out = {}
	for i, s in ipairs(segs) do
		if type(s) == "number" then
			out[#out + 1] = "[" .. s .. "]"
		elseif fmt == "bracket" then
			out[#out + 1] = "[" .. quote(s) .. "]"
		elseif fmt == "jq" then
			out[#out + 1] = is_ident(s) and ("." .. s) or ("[" .. quote(s) .. "]")
		else
			local plain = s ~= "" and not s:find('[%.%[%]"%s]')
			if plain then
				out[#out + 1] = (i > 1 and "." or "") .. s
			else
				out[#out + 1] = "[" .. quote(s) .. "]"
			end
		end
	end
	local str = table.concat(out)
	if fmt == "jq" then
		if str == "" then
			return "."
		end
		if str:sub(1, 1) == "[" then
			str = "." .. str
		end
	end
	return str
end

-- Parsing -------------------------------------------------------------------

---Parse a path string in any of the supported formats.
---@param str string
---@return NvimYamlSegment[]? segments, string? err
function M.parse(str)
	local segs, i, n = {}, 1, #str
	if str == "." then
		return segs
	end
	local function err(msg)
		return nil, ("invalid path %q at %d: %s"):format(str, i, msg)
	end
	local function read_quoted(q)
		-- str:sub(i, i) == q
		local buf = {}
		i = i + 1
		while i <= n do
			local c = str:sub(i, i)
			if c == "\\" and q == '"' then
				local e = str:sub(i + 1, i + 1)
				buf[#buf + 1] = ({ n = "\n", t = "\t" })[e] or e
				i = i + 2
			elseif c == q then
				if q == "'" and str:sub(i + 1, i + 1) == "'" then
					buf[#buf + 1] = "'"
					i = i + 2
				else
					i = i + 1
					return table.concat(buf)
				end
			else
				buf[#buf + 1] = c
				i = i + 1
			end
		end
		return nil
	end
	local first = true
	while i <= n do
		local c = str:sub(i, i)
		if c == "[" then
			i = i + 1
			local q = str:sub(i, i)
			if q == '"' or q == "'" then
				local key = read_quoted(q)
				if not key then
					return err("unterminated quote")
				end
				segs[#segs + 1] = key
			else
				local num = str:match("^%d+", i)
				if not num then
					return err("expected index or quoted key")
				end
				segs[#segs + 1] = tonumber(num)
				i = i + #num
			end
			if str:sub(i, i) ~= "]" then
				return err("expected ']'")
			end
			i = i + 1
		elseif c == "." then
			i = i + 1
			local q = str:sub(i, i)
			if q == '"' or q == "'" then
				local key = read_quoted(q)
				if not key then
					return err("unterminated quote")
				end
				segs[#segs + 1] = key
			elseif q ~= "[" then
				local key = str:match("^[^%.%[]+", i)
				if not key then
					return err("expected key")
				end
				segs[#segs + 1] = key
				i = i + #key
			end
		elseif first then
			local key = str:match("^[^%.%[]+", i)
			segs[#segs + 1] = key
			i = i + #key
		else
			return err("unexpected character")
		end
		first = false
	end
	return segs
end

-- Lookup --------------------------------------------------------------------

---Find the node for a path in a document.
---Returns the pair (for a key) or the item (for an index), and its value node.
---@param buf integer
---@param segs NvimYamlSegment[]
---@param doc_index? integer 1-based, default 1
---@return TSNode? target, TSNode? value
function M.find(buf, segs, doc_index)
	local doc = ts.documents(buf)[doc_index or 1]
	if not doc then
		return nil
	end
	local value = ts.document_value(doc)
	local target = doc
	for _, seg in ipairs(segs) do
		local content = ts.content(value)
		if not content then
			return nil
		end
		local found = false
		if type(seg) == "string" and content:type() == "flow_pair" then
			-- single-pair mapping inside a flow sequence: [a: 1]
			if ts.key_text(content, buf) == seg then
				target, value, found = content, content:field("value")[1], true
			end
		elseif type(seg) == "string" and ts.MAPPINGS[content:type()] then
			for pair, key, v in ts.iter_pairs(content, buf) do
				if key == seg then
					target, value, found = pair, v, true
					break
				end
			end
		elseif type(seg) == "number" and ts.SEQUENCES[content:type()] then
			for idx, item, v in ts.iter_items(content) do
				if idx == seg then
					target, value, found = item, v, true
					break
				end
			end
		end
		if not found then
			return nil
		end
	end
	return target, value
end

-- Leaf index ----------------------------------------------------------------

---@class NvimYamlLeaf
---@field segments NvimYamlSegment[]
---@field path string formatted with the configured format
---@field preview string short value preview
---@field doc integer 1-based document index
---@field row integer 0-based row of the key / item
---@field col integer 0-based col of the key / item

local function preview_of(node, buf)
	if not node then
		return ""
	end
	local content = ts.content(node)
	if not content then
		return ""
	end
	local text = vim.treesitter.get_node_text(content, buf)
	local first, rest = text:match("^([^\n]*)\n?(.*)$")
	first = vim.trim(first)
	if content:type() == "block_scalar" then
		local body = rest:match("^%s*([^\n]*)") or ""
		first = first .. " " .. vim.trim(body)
		if rest:find("\n") then
			first = first .. "…"
		end
	elseif rest ~= "" then
		first = first .. "…"
	end
	if vim.fn.strchars(first) > 60 then
		first = vim.fn.strcharpart(first, 0, 59) .. "…"
	end
	return first
end

---All leaf paths (scalars, empty values, empty collections) in the buffer. Cached per changedtick.
---@param buf integer
---@return NvimYamlLeaf[]
function M.leaves(buf)
	local fmt = require("nvim-yaml.config").get().path.format
	return cache.get(buf, "leaves:" .. fmt, function()
		local out = {}
		local segs = {}

		local function add(node, row, col, doc)
			local copy = vim.list_slice(segs)
			out[#out + 1] = {
				segments = copy,
				path = M.format(copy, fmt),
				preview = preview_of(node, buf),
				doc = doc,
				row = row,
				col = col,
			}
		end

		local function walk(value, row, col, doc)
			local content = ts.content(value)
			local t = content and content:type()
			local has_children = false
			if t and ts.MAPPINGS[t] then
				for pair, key, v in ts.iter_pairs(content, buf) do
					has_children = true
					local r, c = pair:range()
					segs[#segs + 1] = key
					walk(v, r, c, doc)
					segs[#segs] = nil
				end
			elseif t and ts.SEQUENCES[t] then
				for idx, item, v in ts.iter_items(content) do
					has_children = true
					local r, c = item:range()
					segs[#segs + 1] = idx
					if item:type() == "flow_pair" then
						local key = ts.key_text(item, buf)
						segs[#segs + 1] = key
						walk(item:field("value")[1], r, c, doc)
						segs[#segs] = nil
					else
						walk(v, r, c, doc)
					end
					segs[#segs] = nil
				end
			end
			if not has_children and #segs > 0 then
				add(value, row, col, doc)
			end
		end

		for i, doc in ipairs(ts.documents(buf)) do
			local value = ts.document_value(doc)
			local r, c = (value or doc):range()
			walk(value, r, c, i)
		end
		return out
	end)
end

return M
