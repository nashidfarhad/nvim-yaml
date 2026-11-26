---@mod nvim-yaml.motions Structural motions: sibling keys, parent/child, list items
---
--- All motions take a count, add to the jumplist (in Normal mode), and work in Visual and
--- Operator-pending mode. When there's nowhere to go, the cursor stays put.

local ts = require("nvim-yaml.ts")

local M = {}

local function before(r1, c1, r2, c2)
	return r1 < r2 or (r1 == r2 and c1 < c2)
end

---Cursor as 0-based (row, col), with the col moved out of the indentation.
local function cursor(buf)
	local pos = vim.api.nvim_win_get_cursor(0)
	local row = pos[1] - 1
	return row, ts.snap(buf, row, pos[2])
end

local function go(row, col)
	if vim.api.nvim_get_mode().mode == "n" then
		vim.cmd("normal! m'")
	end
	vim.api.nvim_win_set_cursor(0, { row + 1, col })
end

---The collection whose elements the cursor is among: the parent of the innermost element
---matching `is_elem`, or the innermost collection matching `is_coll` (cursor between elements).
local function container(buf, row, col, is_elem, is_coll)
	local node = ts.node_at(buf, row, col)
	local n = ts.up(node, function(x)
		return is_elem(x) or is_coll(x)
	end)
	if not n then
		return nil
	end
	if is_elem(n) then
		return n:parent()
	end
	return n
end

---Step `count` elements of the container forward (dir = 1) or back (dir = -1).
---Backward first goes to the start of the current element, like `b`.
local function step(is_elem, is_coll, dir, count)
	local buf = vim.api.nvim_get_current_buf()
	local row, col = cursor(buf)
	local coll = container(buf, row, col, is_elem, is_coll)
	if not coll then
		return
	end
	local elems = ts.elements(coll)
	local target
	if dir > 0 then
		for _, e in ipairs(elems) do
			local r, c = e:start()
			if before(row, col, r, c) then
				target = e
				count = count - 1
				if count == 0 then
					break
				end
			end
		end
	else
		for i = #elems, 1, -1 do
			local r, c = elems[i]:start()
			if before(r, c, row, col) then
				target = elems[i]
				count = count - 1
				if count == 0 then
					break
				end
			end
		end
	end
	if target then
		go(target:start())
	end
end

local function is_pair(n)
	return ts.PAIRS[n:type()] ~= nil
end

local function is_mapping(n)
	return ts.MAPPINGS[n:type()] ~= nil
end

local function is_sequence(n)
	return ts.SEQUENCES[n:type()] ~= nil
end

---Next (dir = 1) or previous (dir = -1) key in the same mapping.
---@param dir 1|-1
---@param count? integer
function M.sibling_key(dir, count)
	step(is_pair, is_mapping, dir, math.max(count or 1, 1))
end

---Next (dir = 1) or previous (dir = -1) item in the same sequence.
---@param dir 1|-1
---@param count? integer
function M.sibling_item(dir, count)
	step(ts.is_item, is_sequence, dir, math.max(count or 1, 1))
end

---The element one level up from `node`: the nearest pair/item ancestor, skipping a block list
---item that starts on the same line (so `q` in `- q: 1` goes to the list's key, not its own dash).
local function owner(node)
	local srow = node:start()
	local n = node:parent()
	while n do
		local t = n:type()
		if t == "document" or t == "stream" then
			return nil
		end
		if ts.is_element(n) and not (t == "block_sequence_item" and n:start() == srow) then
			return n
		end
		n = n:parent()
	end
	return nil
end

---Go to the parent key (or list item) `count` levels up.
---@param count? integer
function M.parent(count)
	count = math.max(count or 1, 1)
	local buf = vim.api.nvim_get_current_buf()
	local row, col = cursor(buf)
	local n = ts.up(ts.node_at(buf, row, col), function(x)
		return ts.is_element(x) or ts.is_collection(x)
	end)
	if not n then
		return
	end
	local target
	if ts.is_collection(n) then
		-- Between elements (e.g. a blank or comment line): the collection's owner is one level up.
		target = ts.up(n, ts.is_element)
		count = count - 1
	else
		target = n
	end
	for _ = 1, count do
		local up = target and owner(target)
		if not up then
			break
		end
		target = up
	end
	if target and target ~= n then
		go(target:start())
	end
end

---Go to the first child key (or list item) `count` levels down.
---@param count? integer
function M.child(count)
	count = math.max(count or 1, 1)
	local buf = vim.api.nvim_get_current_buf()
	local row, col = cursor(buf)
	local elem = ts.up(ts.node_at(buf, row, col), ts.is_element)
	local target
	for _ = 1, count do
		local value = elem and ts.value_of(elem)
		local content = value and ts.content(value)
		local first = content and ts.is_collection(content) and ts.elements(content)[1]
		if not first then
			break
		end
		target, elem = first, first
	end
	if target then
		go(target:start())
	end
end

return M
