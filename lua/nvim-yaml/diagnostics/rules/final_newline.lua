-- No newline at the end of the file (only when Neovim won't add one on write).
local M = { severity = "hint", yamlls = false }

function M.check(ctx)
	local bo = vim.bo[ctx.buf]
	if bo.eol or bo.fixeol or bo.binary then
		return {}
	end
	local row = #ctx.lines - 1
	return { { row = row, col = #(ctx.lines[row + 1] or ""), message = "No newline at the end of the file" } }
end

return M
