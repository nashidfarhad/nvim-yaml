-- An alias with no anchor before it in its document.
local M = { severity = "error", yamlls = true }

function M.check(ctx)
	local out = {}
	for _, al in ipairs(require("nvim-yaml.anchors").index(ctx.buf).aliases) do
		if not al.target then
			out[#out + 1] = {
				row = al.row,
				col = al.col,
				end_row = al.name_range[3],
				end_col = al.name_range[4],
				message = ("`*%s` has no anchor `&%s` before it in this document"):format(al.name, al.name),
			}
		end
	end
	return out
end

return M
