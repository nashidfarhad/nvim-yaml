---@mod nvim-yaml.anchors Anchors (&name) and aliases (*name): resolve, jump, list, rename, preview
---
--- An alias refers to the closest anchor with the same name before it in the same document
--- (anchors may be redefined).

local ts = require("nvim-yaml.ts")
local cache = require("nvim-yaml.cache")

local M = {}

M.ns = vim.api.nvim_create_namespace("nvim-yaml-anchors")

---@class NvimYamlAnchor
---@field name string
---@field doc integer 1-based document index
---@field row integer 0-based row of the `&`
---@field col integer 0-based col of the `&`
---@field name_range integer[] { sr, sc, er, ec } of the name (without `&`)
---@field id integer index in the buffer's anchor list

---@class NvimYamlAlias
---@field name string
---@field doc integer
---@field row integer
---@field col integer
---@field name_range integer[]
---@field target integer? id of the anchor it refers to, nil if undefined

local query
local function get_query()
	query = query or vim.treesitter.query.parse("yaml", "(anchor (anchor_name) @anchor) (alias (alias_name) @alias)")
	return query
end

local function before(r1, c1, r2, c2)
	return r1 < r2 or (r1 == r2 and c1 < c2)
end

---All anchors and aliases in the buffer, with each alias resolved. Cached per changedtick.
---@param buf integer
---@return { anchors: NvimYamlAnchor[], aliases: NvimYamlAlias[] }
function M.index(buf)
	if buf == 0 then
		buf = vim.api.nvim_get_current_buf()
	end
	return cache.get(buf, "anchors", function()
		local out = { anchors = {}, aliases = {} }
		local root = ts.root(buf)
		if not root then
			return out
		end
		local docs = require("nvim-yaml.docs")
		local latest = {} -- [doc][name] = anchor id
		for id, node in get_query():iter_captures(root, buf) do
			local kind = get_query().captures[id]
			local sr, sc, er, ec = node:range()
			local mark = node:parent() ---@cast mark -nil
			local mr, mc = mark:start()
			local doc = docs.at(buf, mr)
			local d = doc and doc.index or 1
			local entry = {
				name = vim.treesitter.get_node_text(node, buf),
				doc = d,
				row = mr,
				col = mc,
				name_range = { sr, sc, er, ec },
			}
			latest[d] = latest[d] or {}
			if kind == "anchor" then
				entry.id = #out.anchors + 1
				out.anchors[entry.id] = entry
				latest[d][entry.name] = entry.id
			else
				entry.target = latest[d][entry.name]
				out.aliases[#out.aliases + 1] = entry
			end
		end
		return out
	end)
end

---The value node an anchor names (the flow_node/block_node holding the `&`).
---@param buf integer
---@param anchor NvimYamlAnchor
---@return TSNode?
function M.value_node(buf, anchor)
	local node = ts.node_at(buf, anchor.row, anchor.col)
	return ts.up(node, function(n)
		return n:type() == "flow_node" or n:type() == "block_node"
	end)
end

local function within(entry, row, col)
	local r = entry.name_range
	return entry.row == row and col >= entry.col and (row < r[3] or col < r[4])
end

---The anchor or alias at (row, col): the one under the cursor, else the first on the line.
---@param buf integer
---@return "anchor"|"alias"|nil kind, NvimYamlAnchor|NvimYamlAlias|nil entry
function M.at(buf, row, col)
	local idx = M.index(buf)
	local first
	for _, kind in ipairs({ "alias", "anchor" }) do
		for _, e in ipairs(kind == "alias" and idx.aliases or idx.anchors) do
			if within(e, row, col) then
				return kind, e
			end
			if e.row == row and (not first or before(e.row, e.col, first[2].row, first[2].col)) then
				first = { kind, e }
			end
		end
	end
	if first then
		return first[1], first[2]
	end
	return nil, nil
end

local function cursor()
	local pos = vim.api.nvim_win_get_cursor(0)
	return vim.api.nvim_get_current_buf(), pos[1] - 1, pos[2]
end

local function notify(msg, level)
	vim.notify("nvim-yaml: " .. msg, level or vim.log.levels.WARN)
end

---The anchor the cursor is on, or the one the alias under the cursor refers to.
---@return NvimYamlAnchor?
local function anchor_at_cursor()
	local buf, row, col = cursor()
	local kind, e = M.at(buf, row, col)
	if kind == "anchor" then
		return e --[[@as NvimYamlAnchor]]
	elseif kind == "alias" then
		if not e.target then
			notify(("*%s has no anchor before it in this document"):format(e.name))
			return nil
		end
		return M.index(buf).anchors[e.target]
	end
	notify("no anchor or alias at the cursor")
	return nil
end

---Jump from the alias at the cursor to its anchor.
function M.goto_anchor()
	local buf, row, col = cursor()
	local kind, e = M.at(buf, row, col)
	if kind ~= "alias" then
		return notify(
			kind == "anchor" and "this is the anchor; use the aliases list to find where it's used"
				or "no alias at the cursor"
		)
	end
	if not e.target then
		return notify(("*%s has no anchor before it in this document"):format(e.name))
	end
	local a = M.index(buf).anchors[e.target]
	vim.cmd("normal! m'")
	vim.api.nvim_win_set_cursor(0, { a.row + 1, a.col })
end

---Put the aliases of the anchor at the cursor (or of the alias's anchor) in the quickfix list.
function M.references()
	local a = anchor_at_cursor()
	if not a then
		return
	end
	local buf = vim.api.nvim_get_current_buf()
	local items = {}
	for _, al in ipairs(M.index(buf).aliases) do
		if al.target == a.id then
			local text = vim.api.nvim_buf_get_lines(buf, al.row, al.row + 1, false)[1] or ""
			items[#items + 1] = { bufnr = buf, lnum = al.row + 1, col = al.col + 1, text = vim.trim(text) }
		end
	end
	if #items == 0 then
		return notify(("&%s isn't used by any alias"):format(a.name), vim.log.levels.INFO)
	end
	vim.fn.setqflist({}, " ", { title = ("Aliases of &%s"):format(a.name), items = items })
	vim.cmd("botright copen")
end

---Is `name` a valid anchor name?
---@param name string
---@return boolean
function M.valid_name(name)
	return name ~= "" and not name:find("[%s,%[%]{}]")
end

---Rename the anchor at the cursor (or the alias's anchor) and its aliases.
---@param new? string prompts when nil
function M.rename(new)
	local a = anchor_at_cursor()
	if not a then
		return
	end
	if not new or new == "" then
		vim.ui.input({ prompt = ("Rename &%s to: "):format(a.name), default = a.name }, function(input)
			if input and input ~= "" then
				M.rename(input)
			end
		end)
		return
	end
	if not M.valid_name(new) then
		return notify(("%q isn't a valid anchor name (no spaces or , [ ] { })"):format(new))
	end
	if new == a.name then
		return
	end
	local buf = vim.api.nvim_get_current_buf()
	local idx = M.index(buf)

	-- Check what every alias in the document would refer to after the rename.
	local name_of = function(anchor)
		return anchor.id == a.id and new or anchor.name
	end
	local changes = { { a.name_range, new } }
	for _, al in ipairs(idx.aliases) do
		if al.doc == a.doc then
			local renamed = al.target == a.id
			local name = renamed and new or al.name
			local target
			for _, an in ipairs(idx.anchors) do
				if an.doc == al.doc and name_of(an) == name and before(an.row, an.col, al.row, al.col) then
					target = an.id
				end
			end
			if target ~= al.target then
				return notify(
					("renaming to &%s would change what *%s on line %d refers to"):format(new, al.name, al.row + 1)
				)
			end
			if renamed then
				changes[#changes + 1] = { al.name_range, new }
			end
		end
	end
	-- Apply from the end so earlier ranges stay valid; all in one undo step.
	table.sort(changes, function(x, y)
		return before(y[1][1], y[1][2], x[1][1], x[1][2])
	end)
	for _, c in ipairs(changes) do
		local r = c[1]
		vim.api.nvim_buf_set_text(buf, r[1], r[2], r[3], r[4], { c[2] })
	end
	vim.notify(
		("nvim-yaml: renamed &%s to &%s (%d alias%s)"):format(a.name, new, #changes - 1, #changes == 2 and "" or "es")
	)
end

-- Preview ------------------------------------------------------------------------

---Short one-line preview of a value node.
---@param buf integer
---@param value TSNode?
---@param budget? integer max characters
---@return string
function M.preview(buf, value, budget)
	budget = budget or 40
	local function go(node, depth)
		local c = ts.content(node)
		if not c then
			return "null"
		end
		local t = c:type()
		if ts.MAPPINGS[t] or ts.SEQUENCES[t] then
			if depth > 1 then
				return ts.MAPPINGS[t] and "{…}" or "[…]"
			end
			local parts = {}
			if ts.MAPPINGS[t] then
				for _, key, v in ts.iter_pairs(c, buf) do
					parts[#parts + 1] = key .. ": " .. go(v, depth + 1)
				end
			else
				for _, _, v in ts.iter_items(c) do
					parts[#parts + 1] = go(v, depth + 1)
				end
			end
			local open, close = "{", "}"
			if ts.SEQUENCES[t] then
				open, close = "[", "]"
			end
			return open .. table.concat(parts, ", ") .. close
		elseif t == "block_scalar" then
			local text = vim.treesitter.get_node_text(c, buf)
			local first = text:match("\n%s*([^\n]*)") or ""
			return text:match("^[^\n]*") .. " " .. first .. (text:find("\n.*\n") and "…" or "")
		elseif t == "alias" then
			return vim.treesitter.get_node_text(c, buf)
		end
		return (vim.treesitter.get_node_text(c, buf):gsub("%s*\n%s*", " "))
	end
	local s = go(value, 1)
	if vim.fn.strchars(s) > budget then
		s = vim.fn.strcharpart(s, 0, budget - 1) .. "…"
		-- close an open bracket so it still reads as a collection
		local last = s:sub(1, 1)
		if last == "{" then
			s = s .. "}"
		elseif last == "[" then
			s = s .. "]"
		end
	end
	return s
end

---Redraw the alias previews in `buf`.
---@param buf integer
function M.refresh(buf)
	if not vim.api.nvim_buf_is_valid(buf) then
		return
	end
	vim.api.nvim_buf_clear_namespace(buf, M.ns, 0, -1)
	if not vim.b[buf].nvim_yaml_attached or require("nvim-yaml.diagnostics").too_big(buf) then
		return
	end
	local idx = M.index(buf)
	local by_row = {}
	for _, al in ipairs(idx.aliases) do
		local chunk
		if al.target then
			local ok, text = pcall(M.preview, buf, M.value_node(buf, idx.anchors[al.target]))
			chunk = { ("*%s → %s"):format(al.name, ok and text or "?"), "NvimYamlAliasPreview" }
		else
			chunk = { ("*%s → no anchor"):format(al.name), "NvimYamlAliasUndefined" }
		end
		by_row[al.row] = by_row[al.row] or {}
		table.insert(by_row[al.row], chunk)
	end
	for row, chunks in pairs(by_row) do
		local virt = {}
		for i, c in ipairs(chunks) do
			virt[#virt + 1] = { (i == 1 and "  " or "  ") .. c[1], c[2] }
		end
		pcall(vim.api.nvim_buf_set_extmark, buf, M.ns, row, 0, { virt_text = virt, virt_text_pos = "eol" })
	end
end

---Keep previews up to date in `buf` (debounced).
---@param buf integer
---@param group integer
function M.attach(buf, group)
	if not require("nvim-yaml.config").get().anchors.virtual_text then
		return
	end
	local timer = assert(vim.uv.new_timer())
	local function schedule()
		timer:stop()
		timer:start(
			100,
			0,
			vim.schedule_wrap(function()
				M.refresh(buf)
			end)
		)
	end
	vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "BufEnter" }, {
		group = group,
		buffer = buf,
		callback = schedule,
	})
	vim.api.nvim_create_autocmd({ "BufWipeout" }, {
		group = group,
		buffer = buf,
		callback = function()
			timer:stop()
			if not timer:is_closing() then
				timer:close()
			end
		end,
	})
	M.refresh(buf)
end

---@param buf integer
function M.detach(buf)
	if vim.api.nvim_buf_is_valid(buf) then
		vim.api.nvim_buf_clear_namespace(buf, M.ns, 0, -1)
	end
end

return M
