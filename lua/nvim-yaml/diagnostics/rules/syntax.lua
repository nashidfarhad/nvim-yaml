-- Parse errors, as Tree-sitter sees them.
local M = { severity = "error", yamlls = true }

function M.check(ctx)
	local out = {}
	if not ctx.root:has_error() then
		return out
	end
	for _, node in ipairs(ctx.nodes.ERROR) do
		local p, nested = node:parent(), false
		while p do
			if p:type() == "ERROR" then
				nested = true
				break
			end
			p = p:parent()
		end
		if not nested then
			-- An ERROR can start with the comment lines above the mistake; point past them.
			local at = node
			for child in node:iter_children() do
				if child:type() ~= "comment" then
					at = child
					break
				end
			end
			out[#out + 1] = require("nvim-yaml.diagnostics.util").at_node(at, "YAML syntax error", ctx.lines)
		end
	end
	for _, node in ipairs(ctx.nodes.MISSING) do
		local sr, sc = node:start()
		out[#out + 1] = { row = sr, col = sc, message = ("Missing `%s`"):format(node:type()) }
	end
	return out
end

return M
