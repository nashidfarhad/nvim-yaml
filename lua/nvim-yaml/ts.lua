---@mod nvim-yaml.ts Tree-sitter helpers for the `yaml` grammar
---
--- Node types used (tree-sitter-grammars/tree-sitter-yaml):
---   stream > document > block_node|flow_node > block_mapping|block_sequence|flow_mapping|flow_sequence|scalar
---   block_mapping > block_mapping_pair{key, value}
---   flow_mapping > flow_pair{key, value}
---   block_sequence > block_sequence_item > block_node|flow_node
---   flow_sequence > flow_node|flow_pair
---   flow_node/block_node may start with `anchor` and/or `tag` before their content.

local M = {}

M.MAPPINGS = { block_mapping = true, flow_mapping = true }
M.SEQUENCES = { block_sequence = true, flow_sequence = true }
M.PAIRS = { block_mapping_pair = true, flow_pair = true }
M.SCALARS = {
	plain_scalar = true,
	double_quote_scalar = true,
	single_quote_scalar = true,
	block_scalar = true,
	alias = true,
}
local PROPERTIES = { anchor = true, tag = true, comment = true }

---@return boolean
function M.has_parser()
	local ok, res = pcall(vim.treesitter.language.add, "yaml")
	return ok and res ~= nil and res ~= false
end

---Parse the buffer (incrementally) and return the root node, or nil if no parser.
---@param buf integer
---@return TSNode?
function M.root(buf)
	local ok, parser = pcall(vim.treesitter.get_parser, buf, "yaml", { error = false })
	if not ok or not parser then
		return nil
	end
	local trees = parser:parse()
	return trees and trees[1] and trees[1]:root() or nil
end

---Column `col` moved to the first non-blank character if it's in the indentation.
---@param buf integer
---@param row integer 0-based
---@param col integer 0-based
---@return integer
function M.snap(buf, row, col)
	local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
	local first = line:find("%S")
	if first and col < first - 1 then
		return first - 1
	end
	return col
end

---Smallest named node at (row, col), both 0-based. If the cursor is in the
---indentation, the first non-blank character of the line is used instead.
---@param buf integer
---@param row integer
---@param col integer
---@return TSNode?
function M.node_at(buf, row, col)
	local root = M.root(buf)
	if not root then
		return nil
	end
	col = M.snap(buf, row, col)
	return root:named_descendant_for_range(row, col, row, col)
end

---The content node of a flow_node/block_node, skipping anchors and tags.
---Returns nil for a node with no content (e.g. `key: &anchor`).
---@param node TSNode?
---@return TSNode?
function M.content(node)
	if not node then
		return nil
	end
	local t = node:type()
	if t ~= "flow_node" and t ~= "block_node" then
		return node
	end
	for child in node:iter_children() do
		if child:named() and not PROPERTIES[child:type()] then
			return child
		end
	end
	return nil
end

local ESCAPES = {
	["0"] = "\0",
	a = "\a",
	b = "\b",
	t = "\t",
	["\t"] = "\t",
	n = "\n",
	v = "\v",
	f = "\f",
	r = "\r",
	e = "\27",
	[" "] = " ",
	['"'] = '"',
	["/"] = "/",
	["\\"] = "\\",
	N = "\194\133",
	_ = "\194\160",
}
local HEX_LEN = { x = 2, u = 4, U = 8 }

---Unescape the inside of a double-quoted YAML scalar.
---@param s string
---@return string
local function unescape_double(s)
	local out, i = {}, 1
	while i <= #s do
		local c = s:sub(i, i)
		if c == "\\" and i < #s then
			local e = s:sub(i + 1, i + 1)
			local hex_len = HEX_LEN[e]
			if hex_len then
				local hex = s:sub(i + 2, i + 1 + hex_len)
				local n = tonumber(hex, 16)
				if n and #hex == hex_len then
					out[#out + 1] = vim.fn.nr2char(n)
					i = i + 2 + hex_len
				else
					out[#out + 1] = "\\" .. e
					i = i + 2
				end
			else
				out[#out + 1] = ESCAPES[e] or ("\\" .. e)
				i = i + 2
			end
		else
			out[#out + 1] = c
			i = i + 1
		end
	end
	return table.concat(out)
end

---Text of a scalar node as a YAML string value (quotes removed, escapes resolved).
---Non-scalar nodes return their trimmed source text.
---@param node TSNode
---@param buf integer
---@return string
function M.scalar_text(node, buf)
	local text = vim.treesitter.get_node_text(node, buf)
	local t = node:type()
	if t == "double_quote_scalar" then
		return unescape_double(text:sub(2, -2))
	elseif t == "single_quote_scalar" then
		return (text:sub(2, -2):gsub("''", "'"))
	elseif t == "plain_scalar" then
		return (text:gsub("%s*\n%s*", " "))
	end
	return vim.trim(text)
end

---Key of a block_mapping_pair / flow_pair as a string ("" when the key is empty).
---@param pair TSNode
---@param buf integer
---@return string
function M.key_text(pair, buf)
	local key = pair:field("key")[1]
	if not key then
		return ""
	end
	local content = M.content(key)
	if not content then
		return ""
	end
	return M.scalar_text(content, buf)
end

---0-based index of `node` among the items of its parent sequence.
---@param node TSNode block_sequence_item, or a flow_node/flow_pair inside a flow_sequence
---@return integer
function M.item_index(node)
	local idx = 0
	local prev = node:prev_named_sibling()
	while prev do
		if prev:type() ~= "comment" then
			idx = idx + 1
		end
		prev = prev:prev_named_sibling()
	end
	return idx
end

---Is `node` one item of a sequence?
---@param node TSNode
---@return boolean
function M.is_item(node)
	if node:type() == "block_sequence_item" then
		return true
	end
	local parent = node:parent()
	return parent ~= nil and parent:type() == "flow_sequence" and node:type() ~= "comment"
end

---Iterate the items of a sequence node (block_sequence/flow_sequence).
---Yields (index, item_node, value_node?) where value_node is the item's flow_node/block_node.
---@param seq TSNode
function M.iter_items(seq)
	local items = {}
	for child in seq:iter_children() do
		if child:named() and child:type() ~= "comment" then
			items[#items + 1] = child
		end
	end
	local i = 0
	return function()
		i = i + 1
		local item = items[i]
		if not item then
			return nil
		end
		local value = item
		if item:type() == "block_sequence_item" then
			value = nil
			for c in item:iter_children() do
				if c:named() and c:type() ~= "comment" then
					value = c
					break
				end
			end
		end
		return i - 1, item, value
	end
end

---Iterate the pairs of a mapping node. Yields (pair, key_string, value_node?).
---@param map TSNode
---@param buf integer
function M.iter_pairs(map, buf)
	local pairs_ = {}
	for child in map:iter_children() do
		if M.PAIRS[child:type()] then
			pairs_[#pairs_ + 1] = child
		end
	end
	local i = 0
	return function()
		i = i + 1
		local pair = pairs_[i]
		if not pair then
			return nil
		end
		return pair, M.key_text(pair, buf), pair:field("value")[1]
	end
end

---The value node (flow_node/block_node) of a pair or sequence item, or nil if it has none.
---A flow-sequence item is its own value; a flow_pair item returns its pair value.
---@param node TSNode pair or item
---@return TSNode?
function M.value_of(node)
	local t = node:type()
	if M.PAIRS[t] then
		return node:field("value")[1]
	elseif t == "block_sequence_item" then
		for c in node:iter_children() do
			if c:named() and c:type() ~= "comment" then
				return c
			end
		end
		return nil
	end
	return node
end

---Is `node` a structural element: a pair or a sequence item?
---@param node TSNode
---@return boolean
function M.is_element(node)
	return M.PAIRS[node:type()] ~= nil or M.is_item(node)
end

---Is `node` a collection: a mapping or a sequence?
---@param node TSNode
---@return boolean
function M.is_collection(node)
	local t = node:type()
	return M.MAPPINGS[t] ~= nil or M.SEQUENCES[t] ~= nil
end

---Nearest ancestor-or-self of `node` that matches `pred`, stopping at the document.
---@param node TSNode?
---@param pred fun(n: TSNode): boolean
---@return TSNode?
function M.up(node, pred)
	while node do
		local t = node:type()
		if t == "document" or t == "stream" then
			return nil
		end
		if pred(node) then
			return node
		end
		node = node:parent()
	end
	return nil
end

---The elements (pairs or items) of a collection, in order.
---@param coll TSNode
---@return TSNode[]
function M.elements(coll)
	local out = {}
	for child in coll:iter_children() do
		if child:named() and child:type() ~= "comment" and (M.PAIRS[child:type()] or M.is_item(child)) then
			out[#out + 1] = child
		end
	end
	return out
end

---First anonymous child of `node` with type `t` (e.g. ":" in a pair, "-" in an item).
---@param node TSNode
---@param t string
---@return TSNode?
function M.token(node, t)
	for child in node:iter_children() do
		if not child:named() and child:type() == t then
			return child
		end
	end
	return nil
end

---The document nodes of the stream, in order.
---@param buf integer
---@return TSNode[]
function M.documents(buf)
	local root = M.root(buf)
	local docs = {}
	if not root then
		return docs
	end
	for child in root:iter_children() do
		if child:type() == "document" then
			docs[#docs + 1] = child
		end
	end
	return docs
end

---The top-level value node of a document (block_node/flow_node), or nil if empty.
---@param doc TSNode
---@return TSNode?
function M.document_value(doc)
	for child in doc:iter_children() do
		local t = child:type()
		if t == "block_node" or t == "flow_node" then
			return child
		end
	end
	return nil
end

return M
