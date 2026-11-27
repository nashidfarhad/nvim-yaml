-- An anchor no alias refers to.
local M = { severity = "hint", yamlls = false }

function M.check(ctx)
	local idx = require("nvim-yaml.anchors").index(ctx.buf)
	local used = {}
	for _, al in ipairs(idx.aliases) do
		if al.target then
			used[al.target] = true
		end
	end
	local out = {}
	for _, an in ipairs(idx.anchors) do
		if not used[an.id] then
			out[#out + 1] = {
				row = an.row,
				col = an.col,
				end_row = an.name_range[3],
				end_col = an.name_range[4],
				message = ("`&%s` isn't used by any alias"):format(an.name),
			}
		end
	end
	return out
end

return M
