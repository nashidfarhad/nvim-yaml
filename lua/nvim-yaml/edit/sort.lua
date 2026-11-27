---@mod nvim-yaml.edit.sort `:YamlSort[!]`: sort mapping keys, keeping comments with their keys
---
--- Sorts the mapping the cursor is in (the keys next to the cursor's key), or just the keys whose
--- lines are in a range. With `!`, mappings nested under the sorted keys are sorted too.
--- `<<` merge keys stay first. Comment lines directly above a key move with it; blank lines and
--- detached comments stay where they are. If sorting would put an alias before its anchor (or
--- change which anchor it refers to), nothing changes.

local ts = require("nvim-yaml.ts")
local move = require("nvim-yaml.edit.move")

local M = {}

local function notify(msg, level)
	vim.notify("nvim-yaml: " .. msg, level or vim.log.levels.WARN)
end

local function less(a, b)
	if a.key ~= b.key then
		if a.key == "<<" then
			return true
		elseif b.key == "<<" then
			return false
		end
		return a.key < b.key
	end
	return a.i < b.i -- stable
end

---Sort the pairs of one mapping. Only pairs whose key row is in [r1, r2] when given.
---@return boolean changed
local function sort_mapping(buf, map, r1, r2)
	local sel = {}
	for _, e in ipairs(ts.elements(map)) do
		local r = e:start()
		if ts.PAIRS[e:type()] and (not r1 or (r >= r1 and r <= r2)) then
			sel[#sel + 1] = e
		end
	end
	if #sel < 2 then
		return false
	end
	local keyed = {}
	for i, p in ipairs(sel) do
		keyed[i] = { i = i, key = ts.key_text(p, buf), node = p }
	end
	local sorted = vim.list_slice(keyed)
	table.sort(sorted, less)
	local same = true
	for i, k in ipairs(sorted) do
		if k.i ~= i then
			same = false
		end
	end
	if same then
		return false
	end

	if map:type() == "flow_mapping" then
		local texts = {}
		for i, k in ipairs(keyed) do
			texts[i] = vim.treesitter.get_node_text(k.node, buf)
		end
		for i = #sel, 1, -1 do
			local sr, sc, er, ec = sel[i]:range()
			vim.api.nvim_buf_set_text(buf, sr, sc, er, ec, vim.split(texts[sorted[i].i], "\n"))
		end
		return true
	end

	local caps = {}
	for i, p in ipairs(sel) do
		caps[i] = move.capture(buf, p, move.starts_line(buf, p))
	end
	local lines = {}
	for i = 1, #caps do
		vim.list_extend(lines, move.render(caps[sorted[i].i], caps[i]))
		if i < #caps then
			vim.list_extend(lines, vim.api.nvim_buf_get_lines(buf, caps[i].last + 1, caps[i + 1].row0, false))
		end
	end
	vim.api.nvim_buf_set_lines(buf, caps[1].row0, caps[#caps].last + 1, false, lines)
	return true
end

---Mapping that starts exactly at (row, col).
local function mapping_at(buf, row, col)
	local root = ts.root(buf)
	local n = root and root:named_descendant_for_range(row, col, row, col)
	while n do
		local r, c = n:start()
		if ts.MAPPINGS[n:type()] and r == row and c == col then
			return n
		end
		n = n:parent()
	end
	return nil
end

---Each alias's target as (document, name, which definition of that name), to compare before and
---after: sorting may reorder text inside an anchored value, but must not change these.
local function alias_targets(buf)
	local idx = require("nvim-yaml.anchors").index(buf)
	local nth, seen = {}, {}
	for _, an in ipairs(idx.anchors) do
		local k = an.doc .. "\0" .. an.name
		seen[k] = (seen[k] or 0) + 1
		nth[an.id] = seen[k]
	end
	local out, undefined = {}, 0
	for _, al in ipairs(idx.aliases) do
		if al.target then
			out[#out + 1] = table.concat({ al.doc, al.name, nth[al.target] }, "\0")
		else
			undefined = undefined + 1
		end
	end
	table.sort(out)
	return out, undefined
end

---The mapping the cursor is in: the parent of the innermost key, or the innermost mapping.
local function current_mapping(buf, row, col)
	local node = ts.node_at(buf, row, col)
	local n = ts.up(node, function(x)
		return ts.PAIRS[x:type()] ~= nil or ts.MAPPINGS[x:type()] ~= nil
	end)
	if n and ts.PAIRS[n:type()] then
		return n:parent()
	end
	if n then
		return n
	end
	-- Outside every mapping (a comment or blank line before the first key, say): the
	-- top-level mapping of the document the row belongs to.
	for _, doc in ipairs(ts.documents(buf)) do
		local _, _, end_row = doc:range()
		if row <= end_row then
			local value = ts.document_value(doc)
			for child in (value and value:iter_children() or function() end) do
				if ts.MAPPINGS[child:type()] then
					return child
				end
			end
			return nil
		end
	end
end

---@param opts { recursive?: boolean, range?: integer[] } range: 0-based { first_row, last_row }
---@return boolean ok
function M.sort(opts)
	opts = opts or {}
	local buf = vim.api.nvim_get_current_buf()
	local row, col
	if opts.range then
		row = opts.range[1]
		col = ts.snap(buf, row, 0)
	else
		local pos = vim.api.nvim_win_get_cursor(0)
		row, col = pos[1] - 1, pos[2]
	end
	local map = current_mapping(buf, row, col)
	if not map then
		notify("no mapping at the cursor")
		return false
	end
	if map:has_error() then
		notify("can't sort: there's a parse error here")
		return false
	end
	local root = ts.root(buf)
	local had_error = root and root:has_error()
	local before, undefined_before = alias_targets(buf)

	-- Positions of the mappings to sort, last first: sorting one only permutes lines inside it,
	-- so mappings that start earlier keep their positions.
	local targets = {}
	local function collect(node, top)
		if ts.MAPPINGS[node:type()] then
			local r, c = node:start()
			targets[#targets + 1] = { r, c, top }
		end
		if opts.recursive or top then
			for child in node:iter_children() do
				local in_range = true
				if top and opts.range and ts.PAIRS[child:type()] then
					local cr = child:start()
					in_range = cr >= opts.range[1] and cr <= opts.range[2]
				end
				if in_range then
					collect(child, false)
				end
			end
		end
	end
	if opts.recursive then
		collect(map, true)
	else
		local r, c = map:start()
		targets = { { r, c, true } }
	end
	table.sort(targets, function(a, b)
		return a[1] > b[1] or (a[1] == b[1] and a[2] > b[2])
	end)

	local changed = false
	for _, t in ipairs(targets) do
		local m = mapping_at(buf, t[1], t[2])
		if m then
			local r1, r2
			if t[3] and opts.range then
				r1, r2 = opts.range[1], opts.range[2]
			end
			changed = sort_mapping(buf, m, r1, r2) or changed
		end
	end
	if not changed then
		vim.notify("nvim-yaml: already sorted", vim.log.levels.INFO)
		return true
	end

	local after_root = ts.root(buf)
	if after_root and after_root:has_error() and not had_error then
		vim.cmd("silent undo")
		notify("sorting would make the YAML invalid, so it was undone")
		return false
	end
	local after, undefined_after = alias_targets(buf)
	if undefined_after > undefined_before or not vim.deep_equal(before, after) then
		vim.cmd("silent undo")
		notify("sorting would put an alias before its anchor (or change what it refers to), so it was undone")
		return false
	end
	return true
end

---Command callback.
function M.command(args)
	local opts = { recursive = args.bang }
	if args.range > 0 then
		opts.range = { args.line1 - 1, args.line2 - 1 }
	end
	M.sort(opts)
end

---Visual-mode mapping: sort the keys on the selected lines.
function M.visual()
	local a, b = vim.fn.line("v"), vim.fn.line(".")
	vim.cmd("normal! \27")
	M.sort({ range = { math.min(a, b) - 1, math.max(a, b) - 1 } })
end

return M
