---@mod nvim-yaml.edit.toggle Style toggles that keep the data the same
---
--- flow ↔ block    `{a: 1, b: [x]}` ↔ a block mapping/list (the value at the cursor, or the
---                 collection the cursor is in). Refuses when comments or block scalars would be lost.
--- quotes          plain → "double" → 'single' → plain. Skips a style that can't hold the value
---                 (and plain when unquoting would turn a string into a number, bool, null or date).
--- multiline       "flow scalar" → | literal → > folded → flow scalar, each holding the same string.
---
--- Every toggle is one undo step, and is undone automatically if it would cause a parse error.

local ts = require("nvim-yaml.ts")
local scalar = require("nvim-yaml.scalar")

local M = {}

local QUOTED = { plain_scalar = "plain", double_quote_scalar = "double", single_quote_scalar = "single" }

local function notify(msg, level)
	vim.notify("nvim-yaml: " .. msg, level or vim.log.levels.WARN)
end

local function line(buf, row)
	return vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
end

local function text(node, buf)
	return vim.treesitter.get_node_text(node, buf)
end

---End of a node as (row, col), moved back from column 0 of the next line.
local function node_end(buf, node)
	local sr, _, er, ec = node:range()
	if ec == 0 and er > sr then
		return er - 1, #line(buf, er - 1)
	end
	return er, ec
end

local function node_at_cursor(buf)
	local pos = vim.api.nvim_win_get_cursor(0)
	return ts.node_at(buf, pos[1] - 1, pos[2])
end

---Replace a range; undo it again if that introduces a parse error.
---@return boolean ok
local function apply(buf, sr, sc, er, ec, lines, what)
	local root = ts.root(buf)
	local had_error = root and root:has_error()
	vim.api.nvim_buf_set_text(buf, sr, sc, er, ec, lines)
	local after = ts.root(buf)
	if after and after:has_error() and not had_error then
		vim.cmd("silent undo")
		notify(("%s would make the YAML invalid, so it was undone"):format(what))
		return false
	end
	return true
end

local function props(value, buf)
	local out = {}
	for child in value:iter_children() do
		local t = child:type()
		if t == "anchor" or t == "tag" then
			out[#out + 1] = text(child, buf)
		end
	end
	return table.concat(out, " ")
end

---Any comment in `node`, ignoring those that start after row `last` (comment lines after a
---block, which Tree-sitter puts inside it but belong with what follows).
local function has_comment(node, last)
	if node:type() == "comment" then
		return last == nil or node:start() <= last
	end
	for child in node:iter_children() do
		if has_comment(child, last) then
			return true
		end
	end
	return false
end

local function in_flow(node)
	local p = node:parent()
	while p do
		local t = p:type()
		if t == "flow_mapping" or t == "flow_sequence" then
			return true
		end
		if t == "document" then
			return false
		end
		p = p:parent()
	end
	return false
end

-- Flow ↔ block -------------------------------------------------------------------

---Flow text for a value node (flow_node/block_node), or nil + reason.
local function flow_text(value, buf)
	if not value then
		return ""
	end
	local p = props(value, buf)
	local c = ts.content(value)
	local s
	if not c then
		s = ""
	else
		local t = c:type()
		if ts.MAPPINGS[t] then
			local parts = {}
			for pair, key, v in ts.iter_pairs(c, buf) do
				local knode = pair:field("key")[1]
				local kcontent = ts.content(knode)
				local ktext = knode and text(knode, buf) or ""
				if
					kcontent
					and kcontent:type() == "plain_scalar"
					and not scalar.plain_ok(key, { flow = true, key = true })
				then
					ktext = scalar.double(key)
				end
				local vtext, err = flow_text(v, buf)
				if not vtext then
					return nil, err
				end
				parts[#parts + 1] = vtext == "" and (ktext .. ":") or (ktext .. ": " .. vtext)
			end
			s = "{" .. table.concat(parts, ", ") .. "}"
		elseif ts.SEQUENCES[t] then
			local parts = {}
			for _, item, v in ts.iter_items(c) do
				local vtext, err
				if item:type() == "flow_pair" then
					vtext, err = flow_text(item:field("value")[1], buf)
					vtext = vtext and (text(item:field("key")[1], buf) .. ": " .. vtext)
				else
					vtext, err = flow_text(v, buf)
				end
				if not vtext then
					return nil, err
				end
				parts[#parts + 1] = vtext
			end
			s = "[" .. table.concat(parts, ", ") .. "]"
		elseif t == "block_scalar" then
			return nil, "it contains a block scalar (| or >)"
		elseif t == "plain_scalar" then
			local v = ts.scalar_text(c, buf)
			s = scalar.plain_ok(v, { flow = true, key = true }) and v or scalar.double(v)
		else
			s = text(c, buf)
		end
	end
	if p ~= "" then
		return s == "" and p or (p .. " " .. s)
	end
	return s
end

---Block lines for a flow collection's content at `indent`.
local function block_lines(content, buf, indent, sw)
	local pad = (" "):rep(indent)
	local out = {}
	local function nested(v)
		local c = v and ts.content(v)
		if c and ts.is_collection(c) and #ts.elements(c) > 0 then
			return c
		end
		return nil
	end
	local function scalar_text(v)
		return flow_text(v, buf) or text(v, buf)
	end
	if ts.MAPPINGS[content:type()] then
		for child in content:iter_children() do
			if ts.PAIRS[child:type()] or child:type() == "flow_node" then
				local knode = ts.PAIRS[child:type()] and child:field("key")[1] or child
				local v = ts.PAIRS[child:type()] and child:field("value")[1] or nil
				local ktext = text(knode, buf)
				local c = nested(v)
				if c then
					local p = props(v, buf)
					out[#out + 1] = pad .. ktext .. ":" .. (p ~= "" and (" " .. p) or "")
					vim.list_extend(out, block_lines(c, buf, indent + sw, sw))
				elseif v then
					local vt = scalar_text(v)
					out[#out + 1] = pad .. ktext .. ":" .. (vt ~= "" and (" " .. vt) or "")
				else
					out[#out + 1] = pad .. ktext .. ":"
				end
			end
		end
	else
		for _, item, v in ts.iter_items(content) do
			if item:type() == "flow_pair" then
				local key = text(item:field("key")[1], buf)
				local iv = item:field("value")[1]
				local c = nested(iv)
				if c then
					out[#out + 1] = pad .. "- " .. key .. ":"
					vim.list_extend(out, block_lines(c, buf, indent + 2 + sw, sw))
				else
					local vt = iv and scalar_text(iv) or ""
					out[#out + 1] = pad .. "- " .. key .. ":" .. (vt ~= "" and (" " .. vt) or "")
				end
			else
				local c = nested(v)
				local p = v and props(v, buf) or ""
				if c and p == "" then
					local inner = block_lines(c, buf, indent + 2, sw)
					inner[1] = pad .. "- " .. vim.trim(inner[1])
					vim.list_extend(out, inner)
				elseif c then
					out[#out + 1] = pad .. "- " .. p
					vim.list_extend(out, block_lines(c, buf, indent + 2, sw))
				else
					local vt = v and scalar_text(v) or ""
					out[#out + 1] = pad .. (vt ~= "" and ("- " .. vt) or "-")
				end
			end
		end
	end
	return out
end

local function target_collection(buf)
	local node = node_at_cursor(buf)
	local elem = ts.up(node, ts.is_element)
	local v = elem and ts.value_of(elem)
	local c = v and ts.content(v)
	if c and ts.is_collection(c) then
		return c
	end
	return ts.up(node, ts.is_collection)
end

function M.flow()
	local buf = vim.api.nvim_get_current_buf()
	local coll = target_collection(buf)
	if not coll then
		return notify("no mapping or list at the cursor")
	end
	if coll:has_error() then
		return notify("can't convert: there's a parse error here")
	end
	local value = coll:parent()
	local owner = value and value:parent()
	if not value or not owner then
		return
	end
	local sw = require("nvim-yaml.edit.newline").shiftwidth(buf)
	local lead = ts.is_element(owner) and (ts.token(owner, ":") or ts.token(owner, "-")) or nil
	local is_flow = coll:type() == "flow_mapping" or coll:type() == "flow_sequence"

	local sr, sc
	if lead then
		sr, sc = select(3, lead:range())
	else
		sr, sc = value:start()
	end
	local er, ec = node_end(buf, value)

	if not is_flow then
		-- stop at the block's own last line, before any comment lines Tree-sitter adds to it
		local last = require("nvim-yaml.edit.move").last_row(value)
		if has_comment(owner:type() == "document" and value or owner, last) then
			return notify("can't convert to flow style: comments inside would be lost")
		end
		if last < er then
			er, ec = last, #line(buf, last)
		end
		local ft, err = flow_text(value, buf)
		if not ft then
			return notify("can't convert to flow style: " .. err)
		end
		apply(buf, sr, sc, er, ec, { (lead and " " or "") .. ft }, "Converting to flow style")
		return
	end

	-- flow → block
	if in_flow(coll) then
		return notify("this is inside another flow collection; convert the outer one")
	end
	if has_comment(coll) then
		return notify("can't convert to block style: comments inside would be lost")
	end
	if #ts.elements(coll) == 0 then
		return notify("an empty {} or [] can't be written in block style")
	end
	local p = props(value, buf)
	local lines
	if owner:type() == "block_sequence_item" and p == "" then
		local _, dc = owner:start()
		lines = block_lines(coll, buf, dc + 2, sw)
		lines[1] = " " .. vim.trim(lines[1])
	elseif lead then
		local _, oc = owner:start()
		local indent = owner:type() == "block_sequence_item" and (oc + 2) or (oc + sw)
		lines = { p ~= "" and (" " .. p) or "" }
		vim.list_extend(lines, block_lines(coll, buf, indent, sw))
	else
		local _, vc = value:start()
		lines = block_lines(coll, buf, vc, sw)
		lines[1] = vim.trim(lines[1])
		if p ~= "" then
			table.insert(lines, 1, p)
			lines[2] = (" "):rep(vc) .. lines[2]
		end
	end
	apply(buf, sr, sc, er, ec, lines, "Converting to block style")
end

-- Quotes ---------------------------------------------------------------------------

local function is_key(node)
	local fnode = node:parent()
	local pair = fnode and fnode:parent()
	if not pair or not ts.PAIRS[pair:type()] then
		return false
	end
	local key = pair:field("key")[1]
	return key ~= nil and key:id() == fnode:id()
end

function M.quote()
	local buf = vim.api.nvim_get_current_buf()
	local node = node_at_cursor(buf)
	local s = ts.up(node, function(n)
		return QUOTED[n:type()] ~= nil or n:type() == "block_scalar"
	end)
	if not s then
		return notify("no string at the cursor")
	end
	if s:type() == "block_scalar" then
		return notify("this is a block scalar; use the multiline toggle instead")
	end
	local value = ts.scalar_text(s, buf)
	local opts = { flow = in_flow(s), key = is_key(s) }
	local order = { "plain", "double", "single" }
	local cur = QUOTED[s:type()]
	local idx = ({ plain = 1, double = 2, single = 3 })[cur]
	local skipped = {}
	for step = 1, 2 do
		local style = order[(idx + step - 1) % 3 + 1]
		local new
		if style == "plain" then
			if scalar.plain_ok(value, opts) then
				new = value
			elseif not opts.key and scalar.looks_typed(value) and value ~= "" then
				skipped[#skipped + 1] = ("unquoted, %q would no longer be a string"):format(value)
			else
				skipped[#skipped + 1] = "it can't be written unquoted"
			end
		elseif style == "double" then
			new = scalar.double(value)
		else
			new = scalar.single(value)
			if not new then
				skipped[#skipped + 1] = "single quotes can't hold its control characters"
			end
		end
		if new then
			local sr, sc, er, ec = s:range()
			apply(buf, sr, sc, er, ec, vim.split(new, "\n"), "Changing the quotes")
			if #skipped > 0 then
				vim.notify("nvim-yaml: skipped a style: " .. table.concat(skipped, "; "), vim.log.levels.INFO)
			end
			return
		end
	end
	notify("can't change the quoting: " .. table.concat(skipped, "; "))
end

-- Multiline strings --------------------------------------------------------------

function M.multiline()
	local buf = vim.api.nvim_get_current_buf()
	local node = node_at_cursor(buf)
	local s = ts.up(node, function(n)
		return QUOTED[n:type()] ~= nil or n:type() == "block_scalar"
	end)
	if not s then
		return notify("no string at the cursor")
	end
	if is_key(s) then
		return notify("keys can't be block scalars")
	end
	if in_flow(s) then
		return notify("block scalars (| and >) can't be used inside flow style")
	end
	local elem = ts.up(s, ts.is_element)
	if not elem then
		return notify("block scalars need a key or a list item")
	end
	local sw = require("nvim-yaml.edit.newline").shiftwidth(buf)
	local _, ecol = elem:start()
	local indent = elem:type() == "block_sequence_item" and (ecol + 2) or (ecol + sw)

	local sr, sc = s:start()
	local er, ec = node_end(buf, s)
	local value, comment, current
	if s:type() == "block_scalar" then
		local lines = vim.split(text(s, buf), "\n")
		if lines[1]:match("^[|>]%d?%+") then
			-- `+` keeps trailing blank lines, but the node stops before them: take them too
			local n = vim.api.nvim_buf_line_count(buf)
			while er + 1 < n and line(buf, er + 1):match("^%s*$") do
				er = er + 1
				lines[#lines + 1] = line(buf, er)
			end
			ec = #line(buf, er)
		end
		value = scalar.block_value(lines, #line(buf, sr):match("^ *"))
		comment = lines[1]:match("^[|>][-+%d]*(%s+#.*)$") or ""
		current = lines[1]:sub(1, 1)
		-- the node can stop before trailing blank lines that belong to it (| +)
	else
		value = ts.scalar_text(s, buf)
		current = "flow"
		local rest = line(buf, er):sub(ec + 1)
		if rest:match("%S") then
			if rest:match("^%s+#") then
				comment = rest
				ec = #line(buf, er)
			else
				return notify("there's more after the string on its line")
			end
		else
			comment = ""
		end
	end
	if not value then
		return notify("couldn't read this block scalar")
	end

	local cycle = { flow = { "|", ">" }, ["|"] = { ">", "flow" }, [">"] = { "flow" } }
	local reasons = {}
	for _, style in ipairs(cycle[current]) do
		if style == "flow" then
			local ft = scalar.flow(value)
			apply(buf, sr, sc, er, ec, { ft .. comment }, "Changing the string style")
			return
		end
		local header, lines = scalar.block(value, style, indent)
		if header then
			local new = { header .. comment }
			vim.list_extend(new, lines)
			apply(buf, sr, sc, er, ec, new, "Changing the string style")
			if #reasons > 0 then
				vim.notify("nvim-yaml: skipped a style: " .. table.concat(reasons, "; "), vim.log.levels.INFO)
			end
			return
		end
		reasons[#reasons + 1] = ("%s: %s"):format(style, lines)
	end
	notify("can't write this string as a block scalar: " .. table.concat(reasons, "; "))
end

return M
