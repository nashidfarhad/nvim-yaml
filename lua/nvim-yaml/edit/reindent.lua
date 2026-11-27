---@mod nvim-yaml.edit.reindent `]p` / `[p` that re-base a pasted block to the YAML level
---
--- A linewise register is pasted with its indentation shifted so its least-indented line sits:
---   ]p  under `key:` (or `key: |`, an empty `-`): one level in
---       under `- key: value`: lined up with `key`, or with the dash if the paste is a list item
---       under `- value`: lined up with the dash (another item)
---       under the last line of a list item, when the paste is a list item: lined up with
---       that item's dash (the next item)
---       otherwise: at the current line's level
---   [p  at the current line's level
--- Tabs in the register's indentation become spaces. Charwise and blockwise registers paste as usual.

local M = {}

local newline = require("nvim-yaml.edit.newline")
local ts = require("nvim-yaml.ts")

---Dash column of the innermost list item whose last line is `row`.
local function item_ending_at(buf, row, l)
	local last_row = require("nvim-yaml.edit.move").last_row
	local n = ts.node_at(buf, row, #l:match("^ *"))
	while n do
		if n:type() == "block_sequence_item" and last_row(n) == row then
			local _, c = n:start()
			return c
		end
		n = n:parent()
	end
end

local function indent_of(s, sw)
	local ws = s:match("^[ \t]*")
	local n = 0
	for c in ws:gmatch(".") do
		n = n + (c == "\t" and sw or 1)
	end
	return n, s:sub(#ws + 1)
end

---Indentation the pasted block should have.
---@param buf integer
---@param row integer 0-based current line
---@param below boolean
---@param lines string[] the lines being pasted
---@return integer
function M.target_indent(buf, row, below, lines)
	local l = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
	local sw = newline.shiftwidth(buf)
	if not l:match("%S") then
		return #l
	end
	local base = indent_of(l, sw)
	if not below then
		return base
	end
	local pasted_item = false
	for _, p in ipairs(lines) do
		if p:match("%S") then
			pasted_item = p:match("^%s*%-%s") ~= nil or p:match("^%s*%-$") ~= nil
			break
		end
	end
	if pasted_item then
		local ok, dash = pcall(item_ending_at, buf, row, l)
		if ok and dash then
			return dash -- the next item of that list
		end
	end
	local ok, plan = pcall(newline.plan, buf, row, l)
	if not ok or not plan then
		return base
	end
	if plan.clear then
		return base + 2 -- under an empty `-`: the item's content
	elseif plan.kind == "open" then
		return plan.indent
	elseif plan.kind == "align" then
		return pasted_item and plan.dash or plan.indent
	end
	return plan.indent -- after `- value`: another item
end

---Re-base `lines` so the least-indented non-blank line has `indent` spaces.
---@param lines string[]
---@param indent integer
---@param sw integer
---@return string[]
function M.rebase(lines, indent, sw)
	local min
	for _, l in ipairs(lines) do
		if l:match("%S") then
			local n = indent_of(l, sw)
			min = math.min(min or n, n)
		end
	end
	min = min or 0
	local out = {}
	for i, l in ipairs(lines) do
		if l:match("%S") then
			local n, rest = indent_of(l, sw)
			out[i] = (" "):rep(indent + n - min) .. rest
		else
			out[i] = ""
		end
	end
	return out
end

---Paste the register below (`below` = true) or above the cursor line.
---@param below boolean
function M.paste(below)
	local reg = vim.v.register
	local count = vim.v.count1
	local regtype = vim.fn.getregtype(reg)
	if regtype ~= "V" then
		vim.cmd(("normal! %s%d%s"):format(reg == '"' and "" or ('"' .. reg), count, below and "]p" or "[p"))
		return
	end
	local buf = vim.api.nvim_get_current_buf()
	local row = vim.api.nvim_win_get_cursor(0)[1] - 1
	local lines = vim.fn.getreg(reg, 1, true)
	if type(lines) ~= "table" or #lines == 0 then
		return
	end
	local rebased = M.rebase(lines, M.target_indent(buf, row, below, lines), newline.shiftwidth(buf))
	local all = {}
	for _ = 1, count do
		vim.list_extend(all, rebased)
	end
	local at = below and row + 1 or row
	vim.api.nvim_buf_set_lines(buf, at, at, false, all)
	local first = all[1] or ""
	vim.api.nvim_win_set_cursor(0, { at + 1, #first:match("^ *") })
end

return M
