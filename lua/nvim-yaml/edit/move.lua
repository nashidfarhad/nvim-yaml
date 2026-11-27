---@mod nvim-yaml.edit.move Swap the key (or list item) at the cursor with its neighbour
---
--- A key moves with everything under it and the comment lines directly above it. The text is
--- re-indented to the slot it lands in, so `- q: 1` / `  r: 2` style items swap cleanly.
--- In flow style (`{a: 1, b: 2}`, `[x, y]`) the two elements' texts are swapped.

local ts = require("nvim-yaml.ts")

local M = {}

local function line(buf, row)
	return vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
end

-- Block structures, whose ranges Tree-sitter can stretch over trailing comment lines.
local BLOCK = {
	block_node = true,
	block_mapping = true,
	block_sequence = true,
	block_mapping_pair = true,
	block_sequence_item = true,
}

---Last row of a node's own content: Tree-sitter can stretch a key's range over the blank and
---comment lines after it, which belong with the next key.
local function last_row(node)
	if BLOCK[node:type()] then
		local last
		for child in node:iter_children() do
			if child:named() and child:type() ~= "comment" then
				last = child
			end
		end
		if last then
			return last_row(last)
		end
	end
	local sr, _, er, ec = node:range()
	if ec == 0 and er > sr then
		return er - 1
	end
	return er
end

---The element at the cursor: innermost pair or list item.
local function element_at(buf)
	local pos = vim.api.nvim_win_get_cursor(0)
	return ts.up(ts.node_at(buf, pos[1] - 1, pos[2]), ts.is_element)
end

---A block element as a slot (where it sits) plus its content (what moves).
---@return { row0: integer, row: integer, col: integer, starts: boolean, prefix: string, last: integer, body: table, comments: table }
local function capture(buf, node, with_comments)
	local row, col = node:start()
	local last = last_row(node)
	local first_line = line(buf, row)
	local body = { first_line:sub(col + 1) }
	for r = row + 1, last do
		local l = line(buf, r)
		local ind = #l:match("^ *")
		body[#body + 1] = { rel = ind - col, text = l:sub(ind + 1) }
	end
	local comments, row0 = {}, row
	if with_comments then
		while row0 > 0 and line(buf, row0 - 1):match("^%s*#") do
			row0 = row0 - 1
		end
		for r = row0, row - 1 do
			local l = line(buf, r)
			local ind = #l:match("^ *")
			comments[#comments + 1] = { rel = ind - col, text = l:sub(ind + 1) }
		end
	end
	return {
		row0 = row0,
		row = row,
		col = col,
		starts = ts.snap(buf, row, 0) == col,
		prefix = first_line:sub(1, col),
		last = last,
		body = body,
		comments = comments,
	}
end

---Lines for `content` placed in `slot`.
local function render(content, slot)
	local out = {}
	local function at(rel, text)
		if text == "" then
			return ""
		end
		return (" "):rep(math.max(slot.col + rel, 0)) .. text
	end
	-- Comments go above the slot's line: at the slot's column, or at its dash for `- key:` slots.
	local shift = slot.starts and 0 or (#slot.prefix:match("^ *") - slot.col)
	for _, c in ipairs(content.comments) do
		out[#out + 1] = at(c.rel + shift, c.text)
	end
	out[#out + 1] = slot.prefix .. content.body[1]
	for i = 2, #content.body do
		out[#out + 1] = at(content.body[i].rel, content.body[i].text)
	end
	return out
end

local function starts_line(buf, node)
	local r, c = node:start()
	return ts.snap(buf, r, 0) == c
end

M.last_row = last_row
M.capture = capture
M.render = render
M.starts_line = starts_line

---Swap two flow elements' texts. Returns the new start of what was `a`.
local function swap_flow(buf, a, b)
	local ta = vim.treesitter.get_node_text(a, buf)
	local tb = vim.treesitter.get_node_text(b, buf)
	local asr, asc, aer, aec = a:range()
	local bsr, bsc, ber, bec = b:range()
	-- later one first so the earlier range stays valid
	vim.api.nvim_buf_set_text(buf, bsr, bsc, ber, bec, vim.split(ta, "\n"))
	vim.api.nvim_buf_set_text(buf, asr, asc, aer, aec, vim.split(tb, "\n"))
	return asr, asc, bsr, bsc, #tb - #ta
end

---Move the element at the cursor down (dir = 1) or up (dir = -1), `count` times.
---@param dir 1|-1
---@param count? integer
function M.move(dir, count)
	count = math.max(count or 1, 1)
	local buf = vim.api.nvim_get_current_buf()
	for _ = 1, count do
		if not M.step(buf, dir) then
			break
		end
	end
end

---Index of `elem` among its collection's elements, and the neighbour in direction `dir`.
local function neighbour(elem, dir)
	local elems = ts.elements(elem:parent())
	for i, e in ipairs(elems) do
		if e:id() == elem:id() then
			return elems[i + dir]
		end
	end
	return nil
end

---@return boolean moved
function M.step(buf, dir)
	local elem = element_at(buf)
	if not elem or not elem:parent() then
		return false
	end
	-- `two` in `- two:` with no neighbouring key: move the list item it starts instead.
	if not neighbour(elem, dir) then
		local item = ts.up(elem:parent(), ts.is_item)
		if item and item:type() == "block_sequence_item" and item:start() == elem:start() then
			elem = item
		end
	end
	local coll = elem:parent()
	if coll:has_error() then
		vim.notify("nvim-yaml: can't move: there's a parse error here", vim.log.levels.WARN)
		return false
	end
	local elems = ts.elements(coll)
	local idx
	for i, e in ipairs(elems) do
		if e:id() == elem:id() then
			idx = i
		end
	end
	local other = idx and elems[idx + dir]
	if not other then
		return false
	end
	local first, second = elem, other
	if dir < 0 then
		first, second = other, elem
	end

	local pos = vim.api.nvim_win_get_cursor(0)
	local er, ec = elem:start()
	local drow, dcol = pos[1] - 1 - er, pos[2] - ec

	local t = coll:type()
	if t == "flow_mapping" or t == "flow_sequence" then
		local asr, asc, bsr, bsc, delta = swap_flow(buf, first, second)
		local r, c
		if dir > 0 then
			-- elem (first) now sits where second was; shift if on the same row as first's change
			r, c = bsr, bsc + (bsr == asr and delta or 0)
		else
			r, c = asr, asc
		end
		vim.api.nvim_win_set_cursor(0, { r + 1, c + math.max(dcol, 0) })
		return true
	end

	local comments = starts_line(buf, first) and starts_line(buf, second)
	local A = capture(buf, first, comments)
	local B = capture(buf, second, comments)
	local gap = vim.api.nvim_buf_get_lines(buf, A.last + 1, B.row0, false)
	local new_b = render(B, A) -- B's content into A's slot
	local new_a = render(A, B) -- A's content into B's slot
	local lines = {}
	vim.list_extend(lines, new_b)
	vim.list_extend(lines, gap)
	vim.list_extend(lines, new_a)
	vim.api.nvim_buf_set_lines(buf, A.row0, B.last + 1, false, lines)

	-- Follow the moved element.
	local start_row, start_col
	if dir > 0 then
		start_row = A.row0 + #new_b + #gap + #A.comments
		start_col = B.col
	else
		start_row = A.row0 + #B.comments
		start_col = A.col
	end
	local row = start_row + math.max(drow, 0)
	local col = drow == 0 and (start_col + math.max(dcol, 0)) or pos[2]
	local max = #line(buf, row)
	vim.api.nvim_win_set_cursor(0, { row + 1, math.max(math.min(col, max - 1), 0) })
	return true
end

return M
