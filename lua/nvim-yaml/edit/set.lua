---@mod nvim-yaml.edit.set `:YamlSet {path} {value}`: set a value by path, creating what's missing
---
--- `value` is YAML text, written as typed (`:YamlSet a.b "quoted"` keeps the quotes).
--- Missing keys are added at the end of their mapping; a missing list index can only be the next
--- one (append). Paths can't go through scalars or flow-style collections.

local ts = require("nvim-yaml.ts")
local scalar = require("nvim-yaml.scalar")

local M = {}

local function line(buf, row)
	return vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
end

-- Ignores the comment and blank lines Tree-sitter stretches a block over, which belong with
-- the next key, so new keys go right after the mapping's last one.
local last_row = require("nvim-yaml.edit.move").last_row

---Block lines for segments `segs` ending in `value`, at `indent`.
---@param segs NvimYamlSegment[]
---@param value string
---@param indent integer
---@param sw integer
---@return string[]
local function build(segs, value, indent, sw)
	local seg = segs[1]
	local rest = vim.list_slice(segs, 2)
	local pad = (" "):rep(indent)
	if type(seg) == "string" then
		local key = scalar.key(seg)
		if #rest == 0 then
			return { pad .. key .. ": " .. value }
		end
		local child_indent = indent + sw
		local out = { pad .. key .. ":" }
		vim.list_extend(out, build(rest, value, child_indent, sw))
		return out
	end
	-- list item
	if #rest == 0 then
		return { pad .. "- " .. value }
	end
	local child = build(rest, value, indent + 2, sw)
	child[1] = pad .. "- " .. vim.trim(child[1])
	return child
end

---Where new children of an element (or the document) go, and their indentation.
---@return integer row_after, integer indent
local function child_slot(buf, owner, sw)
	if owner:type() == "document" then
		return last_row(owner), 0
	end
	local r, c = owner:start()
	if owner:type() == "block_sequence_item" then
		return last_row(owner), c + 2
	end
	return last_row(owner), c + sw
end

---@param buf integer
---@param path string
---@param value string
---@return boolean ok, string? err
function M.set(buf, path, value)
	local segs, perr = require("nvim-yaml.path").parse(path)
	if not segs then
		return false, perr
	end
	if #segs == 0 then
		return false, "the path is empty"
	end
	if value == "" then
		return false, "no value given (usage: :YamlSet {path} {value})"
	end
	local sw = require("nvim-yaml.edit.newline").shiftwidth(buf)
	local docs = ts.documents(buf)
	local row = vim.api.nvim_win_get_cursor(0)[1] - 1
	local doc_info = require("nvim-yaml.docs").at(buf, row)
	local doc = doc_info and docs[doc_info.index]

	if not doc then
		-- empty buffer: just write the structure
		local lines = build(segs, value, 0, sw)
		local n = vim.api.nvim_buf_line_count(buf)
		local empty = n == 1 and line(buf, 0) == ""
		vim.api.nvim_buf_set_lines(buf, empty and 0 or n, empty and 1 or n, false, lines)
		vim.api.nvim_win_set_cursor(0, { (empty and 1 or n + 1) + #lines - 1, 0 })
		return true
	end

	local owner = doc ---@type TSNode
	local value_node = ts.document_value(doc)
	for i, seg in ipairs(segs) do
		local content = ts.content(value_node)
		local here = require("nvim-yaml.path").format(vim.list_slice(segs, 1, i - 1))
		local where = here == "" and "the document" or ("`" .. here .. "`")
		local found
		if content then
			local t = content:type()
			if t == "flow_mapping" or t == "flow_sequence" then
				return false, where .. " is in flow style ({ } / [ ]); :YamlSet only edits block style"
			end
			if type(seg) == "string" and t == "block_mapping" then
				for pair, key, v in ts.iter_pairs(content, buf) do
					if key == seg then
						found = { node = pair, value = v }
						break
					end
				end
			elseif type(seg) == "number" and t == "block_sequence" then
				for idx, item, v in ts.iter_items(content) do
					if idx == seg then
						found = { node = item, value = v }
						break
					end
				end
				if not found then
					local n = #ts.elements(content)
					if seg ~= n then
						return false,
							("%s has %d item%s; to add one use index [%d]"):format(where, n, n == 1 and "" or "s", n)
					end
				end
			elseif not (t == "block_mapping" or t == "block_sequence") then
				return false, where .. " is a scalar, so it can't hold `" .. tostring(seg) .. "`"
			else
				return false,
					("%s is a %s, not a %s"):format(
						where,
						t == "block_mapping" and "mapping" or "list",
						type(seg) == "string" and "mapping" or "list"
					)
			end
		end

		if not found then
			-- create segs[i..] here
			local rest = vim.list_slice(segs, i)
			local after, indent
			if content then
				-- append to the existing block collection, lined up with its elements
				local _, c = content:start()
				after, indent = last_row(content), c
			else
				if type(rest[1]) == "number" and rest[1] ~= 0 then
					return false, ("%s is empty; the first item is index [0]"):format(where)
				end
				after, indent = child_slot(buf, owner, sw)
				if value_node and owner:type() ~= "document" then
					-- `key: &anchor` with no content: keep the anchor/tag on the key line
					after = math.max(after, last_row(value_node))
				end
			end
			local lines = build(rest, value, indent, sw)
			vim.api.nvim_buf_set_lines(buf, after + 1, after + 1, false, lines)
			vim.cmd("normal! m'")
			local target = after + #lines
			vim.api.nvim_win_set_cursor(0, { target + 1, #line(buf, target):match("^ *") })
			return true
		end
		owner, value_node = found.node, found.value
	end

	-- the path exists: replace its value
	local lead = ts.token(owner, ":") or ts.token(owner, "-")
	if not lead then
		return false, "can't find where the value starts"
	end
	local _, _, lr, lc = lead:range()
	local er, ec = lr, lc
	if value_node then
		local _, _, vr, vc = value_node:range()
		er, ec = vr, vc
		if vc == 0 and vr > lr then
			er = vr - 1
			ec = #line(buf, er)
		end
	end
	vim.api.nvim_buf_set_text(buf, lr, lc, er, ec, { " " .. value })
	vim.cmd("normal! m'")
	vim.api.nvim_win_set_cursor(0, { lr + 1, lc + 1 })
	return true
end

---Split `{path} {value}`: the path ends at the first space outside quotes.
---@param args string
---@return string? path, string value
function M.split_args(args)
	args = vim.trim(args)
	local i, quote = 1, nil
	while i <= #args do
		local c = args:sub(i, i)
		if quote then
			if c == "\\" and quote == '"' then
				i = i + 1
			elseif c == quote then
				quote = nil
			end
		elseif c == '"' or c == "'" then
			quote = c
		elseif c:match("%s") then
			break
		end
		i = i + 1
	end
	local path = args:sub(1, i - 1)
	return path ~= "" and path or nil, vim.trim(args:sub(i))
end

---Command callback.
---@param args string
function M.command(args)
	local path, value = M.split_args(args)
	if not path then
		vim.notify("nvim-yaml: usage: :YamlSet {path} {value}", vim.log.levels.ERROR)
		return
	end
	local ok, err = M.set(vim.api.nvim_get_current_buf(), path, value)
	if not ok then
		vim.notify("nvim-yaml: :YamlSet: " .. err, vim.log.levels.ERROR)
	end
end

---Completion: existing paths (keys and leaves) starting with what's typed.
---@param arglead string
---@param cmdline string
---@return string[]
function M.complete(arglead, cmdline)
	if cmdline:match("^%s*%S+%s+%S+%s") then
		return {} -- completing the value
	end
	local buf = vim.api.nvim_get_current_buf()
	local ok, leaves = pcall(require("nvim-yaml.path").leaves, buf)
	if not ok then
		return {}
	end
	local seen, out = {}, {}
	local fmt = require("nvim-yaml.config").get().path.format
	for _, l in ipairs(leaves) do
		for n = 1, #l.segments do
			local p = require("nvim-yaml.path").format(vim.list_slice(l.segments, 1, n), fmt)
			if not seen[p] and vim.startswith(p, arglead) then
				seen[p] = true
				out[#out + 1] = p
			end
		end
	end
	return out
end

return M
