-- The same anchor name defined twice in one document.
local M = { severity = "warn", yamlls = false }

function M.check(ctx)
	local out, seen = {}, {}
	for _, an in ipairs(require("nvim-yaml.anchors").index(ctx.buf).anchors) do
		local k = an.doc .. "\0" .. an.name
		if seen[k] then
			out[#out + 1] = {
				row = an.row,
				col = an.col,
				end_row = an.name_range[3],
				end_col = an.name_range[4],
				message = ("`&%s` is defined again (first on line %d); aliases after this refer to this one"):format(
					an.name,
					seen[k] + 1
				),
			}
		else
			seen[k] = an.row
		end
	end
	return out
end

return M
