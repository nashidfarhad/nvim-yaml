---@mod nvim-yaml.diagnostics Built-in YAML checks, no LSP needed
---
--- Rules live in diagnostics/rules/<name>.lua and return:
---   { severity = "error"|"warn"|"info"|"hint", yamlls = boolean, check = fun(ctx): Finding[] }
--- `yamlls = true` marks rules yaml-language-server also reports; they're skipped while it's
--- attached (with `diagnostics.defer_to_yamlls`). Each rule can be turned off or given another
--- severity in `diagnostics.rules`.

local ts = require("nvim-yaml.ts")

local M = {}

M.ns = vim.api.nvim_create_namespace("nvim-yaml")

---Rule names, in the order they run.
M.rule_names = {
	"syntax",
	"duplicate_keys",
	"tabs",
	"indentation",
	"norway",
	"numbers",
	"colon_space",
	"undefined_alias",
	"duplicate_anchor",
	"unused_anchor",
	"trailing_space",
	"final_newline",
}

M.severities = {
	error = vim.diagnostic.severity.ERROR,
	warn = vim.diagnostic.severity.WARN,
	info = vim.diagnostic.severity.INFO,
	hint = vim.diagnostic.severity.HINT,
}

---@class NvimYamlFinding
---@field row integer 0-based
---@field col integer 0-based
---@field end_row? integer
---@field end_col? integer
---@field message string

---@class NvimYamlLintContext
---@field buf integer
---@field root TSNode
---@field lines string[]
---@field nodes table<string, TSNode[]> named nodes by type, plus "MISSING"
---@field block_text table<integer, true> 0-based rows of block scalar content
---@field sw integer

local TYPES = { "block_scalar", "block_mapping", "flow_mapping", "block_sequence", "ERROR" }

-- Plain scalars in value positions (the query does the filtering in C). `item` = block list item.
local VALUE_PATTERNS = [[
(block_mapping_pair value: (flow_node (plain_scalar) @value))
(flow_pair value: (flow_node (plain_scalar) @value))
(flow_sequence (flow_node (plain_scalar) @value))
(document (flow_node (plain_scalar) @value))
(block_sequence_item (flow_node (plain_scalar) @item))
(flow_node (tag) (plain_scalar) @tagged)
]]

local query
local function get_query()
	if not query then
		local parts = {}
		for _, t in ipairs(TYPES) do
			parts[#parts + 1] = ("(%s) @%s"):format(t, t)
		end
		query = vim.treesitter.query.parse("yaml", table.concat(parts, " ") .. VALUE_PATTERNS)
	end
	return query
end

---Collect the nodes rules need by type (a query runs in C, much faster than a Lua walk).
---Plain values go to nodes.values as { node, item = boolean }.
local function collect(root, buf)
	local nodes = { values = {} }
	for _, t in ipairs(TYPES) do
		nodes[t] = {}
	end
	local q = get_query()
	local tagged = {}
	for id, node in q:iter_captures(root, buf) do
		local name = q.captures[id]
		if name == "value" or name == "item" then
			nodes.values[#nodes.values + 1] = { node = node, item = name == "item" }
		elseif name == "tagged" then
			tagged[node:id()] = true
		else
			local list = nodes[name]
			list[#list + 1] = node
		end
	end
	if next(tagged) then
		nodes.values = vim.tbl_filter(function(v)
			return not tagged[v.node:id()]
		end, nodes.values)
	end
	nodes.MISSING = {}
	if root:has_error() then
		local function walk(node)
			if node:missing() then
				nodes.MISSING[#nodes.MISSING + 1] = node
			end
			if node:has_error() then
				for child in node:iter_children() do
					walk(child)
				end
			end
		end
		walk(root)
	end
	return nodes
end

---Plain-scalar values with their text. Built once per lint.
local function plain_values(nodes, lines, buf)
	local out = {}
	for i, v in ipairs(nodes.values) do
		local sr, sc, er, ec = v.node:range()
		local text
		if sr == er then
			text = lines[sr + 1]:sub(sc + 1, ec)
		else
			text = vim.treesitter.get_node_text(v.node, buf)
		end
		out[i] = { node = v.node, text = text, item = v.item }
	end
	return out
end

---Build the lint context: nodes by type, plain values, block-scalar rows.
local function build_context(buf, root)
	local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
	local nodes = collect(root, buf)
	local block_text = {}
	for _, bs in ipairs(nodes.block_scalar or {}) do
		local sr, _, er, ec = bs:range()
		if ec == 0 and er > sr then
			er = er - 1
		end
		for r = sr + 1, er do
			block_text[r] = true
		end
	end
	local ctx = {
		buf = buf,
		root = root,
		lines = lines,
		nodes = setmetatable(nodes, {
			__index = function()
				return {}
			end,
		}),
		block_text = block_text,
		sw = require("nvim-yaml.edit.newline").shiftwidth(buf),
	}
	---Text of a node, sliced from `lines` when it's on one line.
	function ctx.text(node)
		local sr, sc, er, ec = node:range()
		if sr == er then
			return lines[sr + 1]:sub(sc + 1, ec)
		end
		return vim.treesitter.get_node_text(node, buf)
	end
	local values
	---Plain-scalar values: { node, text, item }[] (computed on first use).
	function ctx.plain_values()
		values = values or plain_values(nodes, lines, buf)
		return values
	end
	return ctx
end

---@param buf integer
---@return boolean
function M.yamlls_attached(buf)
	return #vim.lsp.get_clients({ bufnr = buf, name = "yamlls" }) > 0
end

---@param buf integer
---@return boolean
function M.too_big(buf)
	local max = require("nvim-yaml.config").get().max_filesize
	if not max or max <= 0 then
		return false
	end
	return vim.api.nvim_buf_get_offset(buf, vim.api.nvim_buf_line_count(buf)) > max
end

---The rules that run for `buf` now, as { name, rule, severity }.
---@param buf integer
function M.active_rules(buf)
	local cfg = require("nvim-yaml.config").get().diagnostics
	local defer = cfg.defer_to_yamlls and M.yamlls_attached(buf)
	local out = {}
	for _, name in ipairs(M.rule_names) do
		local setting = cfg.rules[name]
		if setting ~= false then
			local rule = require("nvim-yaml.diagnostics.rules." .. name)
			if not (defer and rule.yamlls) then
				local sev = type(setting) == "string" and setting or rule.severity
				out[#out + 1] = { name = name, rule = rule, severity = M.severities[sev] }
			end
		end
	end
	return out
end

---Run all active rules and return vim.diagnostic items (without setting them).
---@param buf integer
---@return vim.Diagnostic[]
function M.lint(buf)
	if buf == 0 then
		buf = vim.api.nvim_get_current_buf()
	end
	local root = ts.root(buf)
	if not root then
		return {}
	end
	local ctx = build_context(buf, root)
	local out = {}
	for _, r in ipairs(M.active_rules(buf)) do
		local ok, findings = pcall(r.rule.check, ctx)
		if ok then
			for _, f in ipairs(findings) do
				out[#out + 1] = {
					lnum = f.row,
					col = f.col,
					end_lnum = f.end_row or f.row,
					end_col = f.end_col or f.col,
					severity = r.severity,
					message = f.message,
					source = "nvim-yaml",
					code = r.name,
				}
			end
		end
	end
	table.sort(out, function(a, b)
		return a.lnum < b.lnum or (a.lnum == b.lnum and a.col < b.col)
	end)
	return out
end

---Lint `buf` and publish the results.
---@param buf integer
function M.run(buf)
	if not vim.api.nvim_buf_is_valid(buf) or not vim.b[buf].nvim_yaml_attached then
		return
	end
	local cfg = require("nvim-yaml.config").get().diagnostics
	if not cfg.enabled or M.too_big(buf) then
		vim.diagnostic.reset(M.ns, buf)
		return
	end
	vim.diagnostic.set(M.ns, buf, M.lint(buf))
end

---Lint on changes (debounced) and when yamlls attaches or detaches.
---@param buf integer
---@param group integer
function M.attach(buf, group)
	if not require("nvim-yaml.config").get().diagnostics.enabled then
		return
	end
	local timer = assert(vim.uv.new_timer())
	local function schedule(delay)
		timer:stop()
		timer:start(
			delay or 200,
			0,
			vim.schedule_wrap(function()
				M.run(buf)
			end)
		)
	end
	vim.api.nvim_create_autocmd({ "TextChanged", "InsertLeave" }, {
		group = group,
		buffer = buf,
		callback = function()
			schedule()
		end,
	})
	vim.api.nvim_create_autocmd({ "LspAttach", "LspDetach" }, {
		group = group,
		buffer = buf,
		callback = function()
			schedule(50)
		end,
	})
	vim.api.nvim_create_autocmd("BufWipeout", {
		group = group,
		buffer = buf,
		callback = function()
			timer:stop()
			if not timer:is_closing() then
				timer:close()
			end
		end,
	})
	schedule(0)
end

---@param buf integer
function M.detach(buf)
	if vim.api.nvim_buf_is_valid(buf) then
		vim.diagnostic.reset(M.ns, buf)
	end
end

---`:YamlLint`: lint now and put the results in the location list.
function M.command()
	local buf = vim.api.nvim_get_current_buf()
	if M.too_big(buf) then
		vim.notify("nvim-yaml: this file is bigger than `max_filesize`, so it isn't linted", vim.log.levels.WARN)
		return
	end
	local items = M.lint(buf)
	vim.diagnostic.set(M.ns, buf, items)
	if #items == 0 then
		vim.fn.setloclist(0, {}, "r", { title = "nvim-yaml", items = {} })
		vim.notify("nvim-yaml: no problems found", vim.log.levels.INFO)
		return
	end
	vim.diagnostic.setloclist({ namespace = M.ns, title = "nvim-yaml" })
end

return M
