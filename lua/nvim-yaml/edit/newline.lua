---@mod nvim-yaml.edit.newline Smart `o` and insert-mode `<CR>`
---
--- After `- item`          the new line starts with `- ` at the same indent.
--- After `- key: value`    the new line lines up with `key` (another key of that item).
--- After `key:` (no value, or `|`, `>`, an anchor or a tag) the new line is indented one level.
--- On an empty `- `        <CR> removes the marker and dedents to the list's owner, like
---                          Markdown list continuation.
--- Anywhere else, inside comments and block scalars, or with the cursor mid-line, the keys
--- behave as usual.

local ts = require("nvim-yaml.ts")

local M = {}

---@param buf integer
---@return integer
function M.shiftwidth(buf)
	local sw = vim.bo[buf].shiftwidth
	if sw <= 0 then
		sw = vim.bo[buf].tabstop
	end
	return sw > 0 and sw or 2
end

local function line(buf, row)
	return vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
end

---Is the start of this line inside a comment or a block scalar's content?
local function in_text(buf, row)
	local col = ts.snap(buf, row, 0)
	local node = ts.node_at(buf, row, col)
	return ts.up(node, function(n)
		local t = n:type()
		return t == "comment" or (t == "block_scalar" and n:start() < row)
	end) ~= nil
end

---Indent of the list's owner for an empty `- ` at `row` with its dash at `dash_col`.
local function owner_indent(buf, row, dash_col)
	for r = row - 1, 0, -1 do
		local l = line(buf, r)
		if l:match("%S") and not l:match("^%s*#") then
			local ind = #l:match("^ *")
			if ind < dash_col or (ind == dash_col and not l:match("^%s*%-%s") and not l:match("^%s*%-$")) then
				return ind
			end
		end
	end
	return dash_col
end

---What a new line after `text` (the line at `row`, up to the cursor) should start with.
---@param buf integer
---@param row integer 0-based
---@param text string
---`kind` is "open" (after `key:`), "align" (after `- key: value`; `dash` is the dash column)
---or "item" (after `- value`).
---@return { indent: integer, prefix: string, kind: string, dash: integer? }|{ clear: integer }|nil
function M.plan(buf, row, text)
	if text:match("^%s*#") or text:match("^%s*$") or in_text(buf, row) then
		return nil
	end
	text = text:gsub("%s+#.*$", ""):gsub("%s+$", "")
	local sw = M.shiftwidth(buf)

	-- empty list marker(s): clear back to the owner's indent
	local empty_dash = text:match("^(%s*)%-$")
	if empty_dash then
		return { clear = owner_indent(buf, row, #empty_dash) }
	end

	-- leading dashes: `- `, `- - `
	local indent = #text:match("^ *")
	local rest, col, dash_col = text:sub(indent + 1), indent, nil
	while true do
		local dash = rest:match("^%-%s+")
		if not dash then
			break
		end
		dash_col = col
		col = col + #dash
		rest = rest:sub(#dash + 1)
	end

	-- `key:` with no value, or with only a block indicator / anchor / tag: open a block
	local opens = rest:match(":$")
		or rest:match(":%s+[|>][-+%d]*$")
		or rest:match(":%s+[&!]%S+$")
		or rest:match(":%s+&%S+%s+![%S]+$")
		or rest:match(":%s+!%S+%s+&%S+$")
	if opens and not rest:match("^[%[{]") then
		return { indent = col + sw, prefix = "", kind = "open" }
	end

	if dash_col then
		-- `- key: value`: line up with the key; `- value`: next item
		local is_pair = rest:match('^"[^"]*"%s*:%s')
			or rest:match("^'[^']*'%s*:%s")
			or rest:match("^[^%s#%[{'\"][^#]-:%s")
		if is_pair then
			return { indent = col, prefix = "", kind = "align", dash = dash_col }
		end
		return { indent = dash_col, prefix = "- ", kind = "item" }
	end
	return nil
end

---Replace the line at `row` with `indent` spaces + `prefix` and put the cursor at its end.
---@param row integer 0-based
function M.fill(row, indent, prefix)
	local text = (" "):rep(indent) .. prefix
	vim.api.nvim_buf_set_lines(0, row, row + 1, false, { text })
	vim.api.nvim_win_set_cursor(0, { row + 1, #text })
end

local function fill_cmd(indent, prefix)
	-- Runs after the newline so Neovim's own indenting is replaced, not fought.
	return ("<Cmd>lua require('nvim-yaml.edit.newline')._fill(%d, %q)<CR>"):format(indent, prefix)
end

---@private
function M._fill(indent, prefix)
	M.fill(vim.api.nvim_win_get_cursor(0)[1] - 1, indent, prefix)
end

---Expr mapping for `o` in Normal mode.
---@return string
function M.open_below()
	if vim.v.count > 1 then
		return "o"
	end
	local buf = vim.api.nvim_get_current_buf()
	local row = vim.api.nvim_win_get_cursor(0)[1] - 1
	local ok, plan = pcall(M.plan, buf, row, line(buf, row))
	if not ok or not plan or plan.clear then
		return "o"
	end
	return "o" .. fill_cmd(plan.indent, plan.prefix)
end

---Expr mapping for `<CR>` in Insert mode.
---@return string
function M.insert_newline()
	local buf = vim.api.nvim_get_current_buf()
	local pos = vim.api.nvim_win_get_cursor(0)
	local row, col = pos[1] - 1, pos[2]
	local l = line(buf, row)
	if l:sub(col + 1):match("%S") then
		return "<CR>" -- mid-line: split as usual
	end
	local ok, plan = pcall(M.plan, buf, row, l:sub(1, col))
	if not ok or not plan then
		return "<CR>"
	end
	if plan.clear then
		return ("<Cmd>lua require('nvim-yaml.edit.newline')._fill(%d, '')<CR>"):format(plan.clear)
	end
	return "<CR>" .. fill_cmd(plan.indent, plan.prefix)
end

return M
