-- Spaces or tabs at the end of a line (not in block scalar text, where they're content).
local M = { severity = "hint", yamlls = false }

function M.check(ctx)
	local out = {}
	for i, l in ipairs(ctx.lines) do
		local row = i - 1
		local s = l:find("[ \t]+$")
		if s and not ctx.block_text[row] then
			out[#out + 1] = { row = row, col = s - 1, end_col = #l, message = "Trailing whitespace" }
		end
	end
	return out
end

return M
