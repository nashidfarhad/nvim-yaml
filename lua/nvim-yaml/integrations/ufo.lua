---@mod nvim-yaml.integrations.ufo nvim-ufo fold provider
---
--- require("ufo").setup({
---   provider_selector = function(_, filetype)
---     if filetype == "yaml" then
---       return require("nvim-yaml.integrations.ufo").provider
---     end
---   end,
--- })

local M = {}

---ufo provider: fold ranges (0-based, LSP FoldingRange shape) for a buffer.
---@param bufnr integer
---@return { startLine: integer, endLine: integer }[]
function M.provider(bufnr)
	local out = {}
	for _, r in ipairs(require("nvim-yaml.folds").ranges(bufnr)) do
		out[#out + 1] = { startLine = r[1], endLine = r[2] }
	end
	return out
end

return M
