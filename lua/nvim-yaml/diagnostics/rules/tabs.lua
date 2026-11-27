-- Tabs in indentation (YAML only allows spaces there).
local M = { severity = "error", yamlls = true }

function M.check(ctx)
	local out = {}
	for i, l in ipairs(ctx.lines) do
		local row = i - 1
		if not ctx.block_text[row] then
			local ws = l:match("^[ \t]*")
			local tab = ws:find("\t", 1, true)
			if tab and #ws < #l then
				out[#out + 1] =
					{ row = row, col = tab - 1, end_col = #ws, message = "Tab used for indentation; YAML needs spaces" }
			end
		end
	end
	return out
end

return M
