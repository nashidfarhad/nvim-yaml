---@mod nvim-yaml.scalar Scalar styles: plain-safety checks, quoting, block scalar encode/decode
---
--- Every conversion here preserves the string value. When a style can't hold a value
--- exactly, the function returns nil and a reason instead of changing the data.

local M = {}

local TYPED = {
	-- null
	"^~$",
	"^null$",
	"^Null$",
	"^NULL$",
	-- bool (YAML 1.2 and the 1.1 words many parsers still read as bools)
	"^[tT]rue$",
	"^TRUE$",
	"^[fF]alse$",
	"^FALSE$",
	"^[yY]$",
	"^[yY]es$",
	"^YES$",
	"^[nN]$",
	"^[nN]o$",
	"^NO$",
	"^[oO]n$",
	"^ON$",
	"^[oO]ff$",
	"^OFF$",
	-- numbers
	"^[-+]?%d[%d_]*$",
	"^0o[0-7]+$",
	"^0x%x+$",
	"^0b[01]+$",
	"^[-+]?%d[%d_]*%.%d*$",
	"^[-+]?%.%d+$",
	"^[-+]?%d[%d_]*%.?%d*[eE][-+]?%d+$",
	"^[-+]?%.%d+[eE][-+]?%d+$",
	"^[-+]?%.inf$",
	"^[-+]?%.Inf$",
	"^[-+]?%.INF$",
	"^%.nan$",
	"^%.NaN$",
	"^%.NAN$",
	"^%d+:[0-5]?%d$", -- 1.1 sexagesimal (e.g. 1:30)
	-- dates and timestamps
	"^%d%d%d%d%-%d%d?%-%d%d?$",
	"^%d%d%d%d%-%d%d?%-%d%d?[Tt ]",
	-- merge / value keys
	"^<<$",
	"^=$",
}

---Would this text, written as a plain scalar, be read as something other than a string?
---@param v string
---@return boolean
function M.looks_typed(v)
	if v == "" then
		return true -- empty plain scalar is null
	end
	for _, pat in ipairs(TYPED) do
		if v:match(pat) then
			return true
		end
	end
	return false
end

local function has_control(v)
	return v:find("[%z\1-\31\127]") ~= nil
end

---Can `v` be written as a plain scalar and read back as the same string?
---@param v string
---@param opts? { flow?: boolean, key?: boolean } flow: inside [ ] / { }; key: skip the type check
---@return boolean
function M.plain_ok(v, opts)
	opts = opts or {}
	if v == "" or has_control(v) then
		return false
	end
	if v:match("^%s") or v:match("%s$") then
		return false
	end
	local first, second = v:sub(1, 1), v:sub(2, 2)
	if first:match("[,%[%]{}#&*!|>'\"%%@`]") then
		return false
	end
	if first:match("[-?:]") and (second == "" or second:match("%s")) then
		return false
	end
	if v:find(": ", 1, true) or v:find(" #", 1, true) or v:sub(-1) == ":" then
		return false
	end
	if opts.flow and v:find("[,%[%]{}]") then
		return false
	end
	if not opts.key and M.looks_typed(v) then
		return false
	end
	return true
end

---Double-quoted form of `v` (always possible).
---@param v string
---@return string
function M.double(v)
	local map = { ["\\"] = "\\\\", ['"'] = '\\"', ["\n"] = "\\n", ["\t"] = "\\t", ["\r"] = "\\r" }
	local out = v:gsub('[\\"%z\1-\31\127]', function(c)
		return map[c] or ("\\x%02x"):format(c:byte())
	end)
	return '"' .. out .. '"'
end

---Single-quoted form of `v`, or nil if it holds control characters (including newlines).
---@param v string
---@return string?
function M.single(v)
	if has_control(v) then
		return nil
	end
	return "'" .. v:gsub("'", "''") .. "'"
end

---Key text for a new key: plain when safe, else double-quoted.
---@param k string
---@return string
function M.key(k)
	return M.plain_ok(k, { key = true }) and k or M.double(k)
end

---A flow scalar for `v`: plain when it's safe, else double-quoted.
---@param v string
---@param opts? { flow?: boolean }
---@return string
function M.flow(v, opts)
	if M.plain_ok(v, opts) then
		return v
	end
	return M.double(v)
end

-- Block scalars -----------------------------------------------------------------

---Parse a block scalar header like `|`, `>-`, `|2+` (with an optional trailing comment).
---@param header string
---@return { style: "|"|">", chomp: ""|"-"|"+", indent: integer?, comment: string }?
local function parse_header(header)
	local style, rest = header:match("^%s*([|>])(.*)$")
	if not style then
		return nil
	end
	local ind1, chomp, ind2, comment = rest:match("^(%d?)([-+]?)(%d?)(.*)$")
	if not chomp then
		return nil
	end
	local indent = tonumber(ind1 ~= "" and ind1 or ind2)
	return { style = style, chomp = chomp, indent = indent, comment = comment }
end

---Fold block-scalar content lines the way YAML's `>` style does.
local function fold(lines)
	local res, pending, last = {}, 0, nil
	for _, l in ipairs(lines) do
		if l == "" then
			pending = pending + 1
		else
			local kind = l:match("^[ \t]") and "more" or "normal"
			if last == nil then
				res[#res + 1] = ("\n"):rep(pending) .. l
			elseif last == "normal" and kind == "normal" then
				res[#res + 1] = (pending == 0 and " " or ("\n"):rep(pending)) .. l
			else
				res[#res + 1] = ("\n"):rep(pending + 1) .. l
			end
			last, pending = kind, 0
		end
	end
	return table.concat(res)
end

---String value of a block scalar from its source lines.
---@param lines string[] header line (from the `|`/`>` on) followed by the content lines, as in the buffer
---@param parent_indent integer indentation of the line the header is on (for explicit indent indicators)
---@return string? value, string? err
function M.block_value(lines, parent_indent)
	local h = parse_header(lines[1])
	if not h then
		return nil, "not a block scalar"
	end
	local content = {}
	for i = 2, #lines do
		content[#content + 1] = lines[i]
	end
	local indent = h.indent and (parent_indent + h.indent)
	if not indent then
		for _, l in ipairs(content) do
			if l:match("%S") then
				indent = #l:match("^ *")
				break
			end
		end
		indent = indent or 0
	end
	-- strip indentation; trailing blank lines are counted separately for chomping
	local body, trailing = {}, 0
	for _, l in ipairs(content) do
		if l:match("^%s*$") then
			body[#body + 1] = ""
		else
			body[#body + 1] = l:sub(indent + 1)
		end
	end
	while #body > 0 and body[#body] == "" do
		body[#body] = nil
		trailing = trailing + 1
	end
	if #body == 0 then
		return h.chomp == "+" and ("\n"):rep(trailing) or ""
	end
	local text = h.style == "|" and table.concat(body, "\n") or fold(body)
	if h.chomp == "-" then
		return text
	elseif h.chomp == "+" then
		return text .. "\n" .. ("\n"):rep(trailing)
	end
	return text .. "\n"
end

---Block scalar lines for `v` in `style`, content indented by `indent` spaces.
---Returns the header (e.g. "|-") and the content lines, or nil and a reason.
---@param v string
---@param style "|"|">"
---@param indent integer
---@return string? header, string[]|string lines_or_err
function M.block(v, style, indent)
	if v:find("[%z\1-\9\11-\31\127]") then
		return nil, "it has control characters"
	end
	local trailing = #v:match("\n*$")
	local body = v:sub(1, #v - trailing)
	if body == "" then
		return nil, "it's empty"
	end
	local lines = vim.split(body, "\n", { plain = true })
	local first = nil
	for _, l in ipairs(lines) do
		if l ~= "" then
			first = l
			break
		end
	end
	if first and first:match("^%s") then
		return nil, "its first line starts with a space"
	end
	for _, l in ipairs(lines) do
		if l:match("%s$") and l:match("%S") and style == ">" then
			return nil, "a line ends with a space"
		end
	end

	local content = {}
	if style == "|" then
		content = lines
	else
		-- Folding turns n empty lines between two text lines into n line breaks (and a bare
		-- line break into a space), so each run of breaks after some text needs one more empty line.
		local seen_text = false
		for _, l in ipairs(lines) do
			if l:match("^%s") then
				return nil, "a line starts with a space"
			end
			if l ~= "" and seen_text then
				content[#content + 1] = ""
			end
			content[#content + 1] = l
			seen_text = seen_text or l ~= ""
		end
	end

	local chomp = trailing == 0 and "-" or (trailing == 1 and "" or "+")
	for _ = 2, trailing do
		content[#content + 1] = ""
	end
	local pad = (" "):rep(indent)
	for i, l in ipairs(content) do
		content[i] = l == "" and "" or (pad .. l)
	end
	local header = style .. chomp
	-- verify the round trip rather than trusting the encoder
	local check = { header }
	vim.list_extend(check, content)
	if M.block_value(check, 0) ~= v then
		return nil, "it can't be written in this style without changing it"
	end
	return header, content
end

return M
