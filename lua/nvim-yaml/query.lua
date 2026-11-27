---@mod nvim-yaml.query Commands that use yq (mikefarah/yq v4) and the built-in converters
---
---   :[range]YamlQuery {expr}   [yq] run `yq eval {expr}` on the buffer (or range); show the result
---   :[range]YamlQuery! {expr}  [yq] replace the buffer (or range) with the result
---   :YamlQuery                 [yq] prompt, starting from the last expression
---   :YamlResolved              [yq] read-only view with aliases and `<<` merges expanded
---   :[range]YamlToJson         built-in: show the buffer (or range) as JSON
---   :[range]YamlToJson!        [yq] the same through `yq -o=json`, for exact conversion
---   :[range]JsonToYaml         built-in: replace JSON in the buffer (or range) with YAML
---
--- yq always runs asynchronously, with `yq.timeout_ms`.

local yq = require("nvim-yaml.yq")

local M = {}

---Expressions run with :YamlQuery this session, most recent last.
---@type string[]
M.history = {}
local HISTORY_MAX = 50

local function notify(msg, level)
	vim.notify("nvim-yaml: " .. msg, level or vim.log.levels.ERROR)
end

local function remember(expr)
	for i = #M.history, 1, -1 do
		if M.history[i] == expr then
			table.remove(M.history, i)
		end
	end
	M.history[#M.history + 1] = expr
	while #M.history > HISTORY_MAX do
		table.remove(M.history, 1)
	end
end

---Lines of the buffer or of a 1-based range, and the 0-based row span they cover.
local function source(buf, args)
	local first, last = 0, vim.api.nvim_buf_line_count(buf)
	if args and args.range and args.range > 0 then
		first, last = args.line1 - 1, args.line2
	end
	return vim.api.nvim_buf_get_lines(buf, first, last, false), first, last
end

---Remove the common indentation of `lines` (so a nested range parses on its own).
local function dedent(lines)
	local min
	for _, l in ipairs(lines) do
		if l:match("%S") then
			local n = #l:match("^ *")
			min = math.min(min or n, n)
		end
	end
	if not min or min == 0 then
		return lines
	end
	return vim.tbl_map(function(l)
		return l:sub(min + 1)
	end, lines)
end

local function split_output(out)
	local lines = vim.split(out, "\n", { plain = true })
	if lines[#lines] == "" then
		lines[#lines] = nil
	end
	return lines
end

---Run yq on (part of) the current buffer.
---@param feature string
---@param yq_args string[]
---@param args? table command args (for the range)
---@param on_result fun(lines: string[], buf: integer, first: integer, last: integer)
local function run(feature, yq_args, args, on_result)
	local buf = vim.api.nvim_get_current_buf()
	local lines, first, last = source(buf, args)
	local input = table.concat(dedent(lines), "\n") .. "\n"
	yq.run(feature, yq_args, input, function(ok, out)
		if not ok then
			return notify((out:gsub("^nvim%-yaml: ", "")))
		end
		on_result(split_output(out), buf, first, last)
	end)
end

---`:YamlQuery[!] {expr}`
function M.query(args)
	local expr = vim.trim(args.args or "")
	if expr == "" then
		if not yq.require(":YamlQuery") then
			return
		end
		vim.ui.input({ prompt = "yq expression: ", default = M.history[#M.history] or "." }, function(input)
			if input and vim.trim(input) ~= "" then
				M.query(vim.tbl_extend("force", args, { args = input }))
			end
		end)
		return
	end
	remember(expr)
	run(":YamlQuery", { "eval", expr, "-" }, args, function(lines, buf, first, last)
		if args.bang then
			vim.api.nvim_buf_set_lines(buf, first, last, false, lines)
			return
		end
		require("nvim-yaml.ui.scratch").show("nvim-yaml://query", lines, { filetype = "yaml", title = expr })
	end)
end

---Completion for :YamlQuery: earlier expressions, most recent first.
function M.complete(arglead)
	local out = {}
	for i = #M.history, 1, -1 do
		if vim.startswith(M.history[i], arglead) then
			out[#out + 1] = M.history[i]
		end
	end
	return out
end

---`:YamlResolved`
function M.resolved()
	run(":YamlResolved", { "eval", "explode(.)", "-" }, nil, function(lines)
		require("nvim-yaml.ui.scratch").show("nvim-yaml://resolved", lines, { filetype = "yaml", readonly = true })
	end)
end

---`:[range]YamlToJson[!]`
function M.to_json(args)
	if args.bang then
		run(":YamlToJson!", { "eval", "-o=json", ".", "-" }, args, function(lines)
			require("nvim-yaml.ui.scratch").show("nvim-yaml://json", lines, { filetype = "json" })
		end)
		return
	end
	local buf = vim.api.nvim_get_current_buf()
	local src = buf
	if args.range and args.range > 0 then
		-- convert just the range: parse it on its own in a hidden buffer
		local lines = dedent((source(buf, args)))
		src = vim.api.nvim_create_buf(false, true)
		vim.api.nvim_buf_set_lines(src, 0, -1, false, lines)
	end
	local json, err = require("nvim-yaml.convert").yaml_to_json(src)
	if src ~= buf then
		vim.api.nvim_buf_delete(src, { force = true })
	end
	if not json then
		return notify(":YamlToJson: " .. err .. (args.bang and "" or " (`:YamlToJson!` uses yq instead)"))
	end
	require("nvim-yaml.ui.scratch").show("nvim-yaml://json", vim.split(json, "\n"), { filetype = "json" })
end

---`:[range]JsonToYaml`
function M.from_json(args)
	local buf = vim.api.nvim_get_current_buf()
	local lines, first, last = source(buf, args)
	local indent = 0
	if args.range and args.range > 0 then
		for _, l in ipairs(lines) do
			if l:match("%S") then
				indent = #l:match("^ *")
				break
			end
		end
	end
	local sw = require("nvim-yaml.edit.newline").shiftwidth(buf)
	local out, err = require("nvim-yaml.convert").json_to_yaml(table.concat(lines, "\n"), sw)
	if not out then
		return notify(":JsonToYaml: invalid JSON: " .. err)
	end
	if indent > 0 then
		out = vim.tbl_map(function(l)
			return l == "" and l or ((" "):rep(indent) .. l)
		end, out)
	end
	vim.api.nvim_buf_set_lines(buf, first, last, false, out)
end

return M
