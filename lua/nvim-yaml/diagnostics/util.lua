---@mod nvim-yaml.diagnostics.util Helpers shared by lint rules

local M = {}

---Plain scalars that are values (not keys, not tagged: `!!str no` is explicit), with their text.
---@param ctx NvimYamlLintContext
---@return fun(): TSNode?, string?, boolean? item (a block list item)
function M.plain_values(ctx)
	local list = ctx.plain_values()
	local i = 0
	return function()
		i = i + 1
		local v = list[i]
		if v then
			return v.node, v.text, v.item
		end
	end
end

---A finding covering a node (clipped to its first line).
---@param node TSNode
---@param message string
---@return NvimYamlFinding
function M.at_node(node, message, lines)
	local sr, sc, er, ec = node:range()
	if er ~= sr then
		er, ec = sr, #(lines[sr + 1] or "")
	end
	return { row = sr, col = sc, end_row = er, end_col = ec, message = message }
end

return M
