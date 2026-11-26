---@mod nvim-yaml.textobjects Text objects for keys, values, pairs, list items and collections
---
---   ik / ak  key; `ak` includes the `:`
---   iv / av  value; `iv` is inside quotes, `av` includes quotes, anchor/tag and the space after `:`
---   iy / ay  the key–value pair; `ay` adds the comment lines above it (or the `, ` in flow style)
---   ii / ai  list item; `ii` is its value, `ai` includes the `- ` (or the `, ` in flow style)
---   im / am  enclosing mapping or sequence; `am` adds its key line (or the brackets in flow style).
---            A count selects that many levels up.
---
--- Block structures that fill whole lines are selected linewise, everything else charwise.

local ts = require("nvim-yaml.ts")

local M = {}

---@class NvimYamlRange
---@field srow integer 0-based
---@field scol integer 0-based
---@field erow integer 0-based
---@field ecol integer 0-based, inclusive
---@field linewise boolean

local function line(buf, row)
	return vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
end

---Charwise range from a start position to an exclusive end position (as Tree-sitter reports).
---@return NvimYamlRange?
local function charwise(buf, sr, sc, er, ec)
	if ec == 0 and er > sr then
		er = er - 1
		ec = #line(buf, er)
	end
	if er < sr or (er == sr and ec <= sc) then
		return nil
	end
	return { srow = sr, scol = sc, erow = er, ecol = ec - 1, linewise = false }
end

local function lines(sr, er)
	return { srow = sr, scol = 0, erow = er, ecol = 0, linewise = true }
end

---Last row a node really covers (Tree-sitter ends some nodes at column 0 of the next line).
local function last_row(node)
	local sr, _, er, ec = node:range()
	if ec == 0 and er > sr then
		return er - 1
	end
	return er
end

---Does the node start at the first non-blank of its line?
local function starts_line(buf, node)
	local r, c = node:start()
	return ts.snap(buf, r, 0) == c
end

---Does the rest of the line after the node hold only whitespace or a comment?
local function ends_line(buf, node)
	local _, _, er, ec = node:range()
	if ec == 0 and er > node:start() then
		return true
	end
	local rest = line(buf, er):sub(ec + 1)
	return rest:match("^%s*$") ~= nil or rest:match("^%s+#") ~= nil
end

---Range of a node: linewise if it fills whole lines, else charwise.
---@return NvimYamlRange?
local function node_range(buf, node)
	if starts_line(buf, node) and ends_line(buf, node) then
		return lines(node:start(), last_row(node))
	end
	return charwise(buf, node:range())
end

---Extend a flow element over its separating comma: the one after it, else the one before it.
local function with_comma(buf, node, range)
	local next_ = node:next_sibling()
	if next_ and next_:type() == "," then
		local after = next_:next_named_sibling()
		if after then
			local ar, ac = after:start()
			return charwise(buf, range.srow, range.scol, ar, ac)
		end
		local _, _, er, ec = next_:range()
		return charwise(buf, range.srow, range.scol, er, ec)
	end
	local prev = node:prev_sibling()
	if prev and prev:type() == "," then
		local before = prev:prev_named_sibling()
		if before then
			local _, _, br, bc = before:range()
			return charwise(buf, br, bc, range.erow, range.ecol + 1)
		end
	end
	return range
end

---Comment lines directly above `row` (contiguous, full-line comments).
local function comments_above(buf, row)
	local r = row
	while r > 0 and line(buf, r - 1):match("^%s*#") do
		r = r - 1
	end
	return r
end

---Node at the cursor and the cursor's buffer.
local function at_cursor()
	local buf = vim.api.nvim_get_current_buf()
	local pos = vim.api.nvim_win_get_cursor(0)
	return buf, ts.node_at(buf, pos[1] - 1, pos[2])
end

local function is_pair(n)
	return ts.PAIRS[n:type()] ~= nil
end

-- Range builders --------------------------------------------------------------

---@param around boolean
---@return NvimYamlRange?
function M.key(around)
	local buf, node = at_cursor()
	local pair = ts.up(node, is_pair)
	local key = pair and pair:field("key")[1]
	if not key then
		return nil
	end
	local sr, sc, er, ec = key:range()
	if around then
		local colon = ts.token(pair, ":")
		if colon then
			er, ec = select(3, colon:range())
		end
	end
	return charwise(buf, sr, sc, er, ec)
end

---@param around boolean
---@return NvimYamlRange?
function M.value(around)
	local buf, node = at_cursor()
	local elem = ts.up(node, ts.is_element)
	local value = elem and ts.value_of(elem)
	local content = value and ts.content(value)
	if not content then
		return nil
	end
	local t = content:type()
	local crow = content:start()

	-- The token the value follows: `:` for a pair, `-` for a block item.
	local lead = ts.token(elem, ":") or ts.token(elem, "-")
	local lead_row = lead and lead:start()

	-- Block content on the lines below its key or dash: both objects are those lines.
	if lead and crow > lead_row and (ts.is_collection(content) or t == "block_scalar") then
		local first = t == "block_scalar" and crow + 1 or crow
		if first > last_row(content) then
			return nil
		end
		return lines(first, last_row(content))
	end

	if around then
		local vr, vc, er, ec = value:range()
		if lead and lead_row == vr then
			local _, _, lr, lc = lead:range()
			return charwise(buf, lr, lc, er, ec)
		end
		return charwise(buf, vr, vc, er, ec)
	end

	if t == "block_scalar" then
		if crow + 1 > last_row(content) then
			return nil
		end
		return lines(crow + 1, last_row(content))
	end
	local sr, sc, er, ec = content:range()
	if t == "double_quote_scalar" or t == "single_quote_scalar" then
		return charwise(buf, sr, sc + 1, er, ec - 1)
	end
	if starts_line(buf, content) and ends_line(buf, content) and ts.is_collection(content) then
		return lines(sr, last_row(content))
	end
	return charwise(buf, sr, sc, er, ec)
end

---@param around boolean
---@return NvimYamlRange?
function M.pair(around)
	local buf, node = at_cursor()
	local pair = ts.up(node, is_pair)
	if not pair then
		return nil
	end
	local range = node_range(buf, pair)
	if not range or not around then
		return range
	end
	if range.linewise then
		range.srow = comments_above(buf, range.srow)
		return range
	end
	if pair:parent() and pair:parent():type() ~= "block_mapping" then
		return with_comma(buf, pair, range)
	end
	return range
end

---@param around boolean
---@return NvimYamlRange?
function M.item(around)
	local buf, node = at_cursor()
	local item = ts.up(node, ts.is_item)
	if not item then
		return nil
	end
	if item:type() ~= "block_sequence_item" then
		local range = charwise(buf, item:range())
		if around and range then
			return with_comma(buf, item, range)
		end
		return range
	end
	if around then
		return node_range(buf, item)
	end
	local value = ts.value_of(item)
	if not value then
		return nil
	end
	return charwise(buf, value:range())
end

---@param around boolean
---@param count? integer levels up
---@return NvimYamlRange?
function M.collection(around, count)
	local buf, node = at_cursor()
	local coll = ts.up(node, ts.is_collection)
	for _ = 2, math.max(count or 1, 1) do
		local up = coll and coll:parent() and ts.up(coll:parent(), ts.is_collection)
		if not up then
			break
		end
		coll = up
	end
	if not coll then
		return nil
	end
	local t = coll:type()
	if t == "flow_mapping" or t == "flow_sequence" then
		local sr, sc, er, ec = coll:range()
		if around then
			return charwise(buf, sr, sc, er, ec)
		end
		return charwise(buf, sr, sc + 1, er, ec - 1)
	end
	if around then
		-- The block's key line or dash: the pair/item that owns it.
		local owner = coll:parent() and coll:parent():parent()
		if owner and ts.is_element(owner) then
			return node_range(buf, owner)
		end
	end
	return node_range(buf, coll)
end

-- Selecting -------------------------------------------------------------------

---Select a range in Visual mode (from Visual or Operator-pending mode).
---@param range NvimYamlRange
function M.select(range)
	local buf = vim.api.nvim_get_current_buf()
	local mode = range.linewise and "V" or "v"
	if vim.api.nvim_get_mode().mode ~= mode then
		vim.cmd("normal! " .. mode)
	end
	local function clamp(row, col)
		return math.max(math.min(col, #line(buf, row) - 1), 0)
	end
	vim.api.nvim_win_set_cursor(0, { range.srow + 1, clamp(range.srow, range.scol) })
	vim.cmd("normal! o")
	vim.api.nvim_win_set_cursor(0, { range.erow + 1, clamp(range.erow, range.ecol) })
end

---Mapping callback for a text object. With no match, Visual mode is kept and a pending
---operator is cancelled.
---@param kind "key"|"value"|"pair"|"item"|"collection"
---@param around boolean
function M.run(kind, around)
	local count = vim.v.count1
	local ok, range = pcall(M[kind], around, count)
	if ok and range then
		M.select(range)
		return
	end
	if vim.api.nvim_get_mode().mode:sub(1, 2) == "no" then
		vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "n", false)
	end
end

return M
