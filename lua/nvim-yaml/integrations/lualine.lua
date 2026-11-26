---@mod nvim-yaml.integrations.lualine lualine components
---
--- sections = { lualine_c = { "filename", require("nvim-yaml.integrations.lualine").path } }

local M = {}

local function info()
	local ok, res = pcall(require("nvim-yaml.ui.winbar").info, vim.api.nvim_get_current_win())
	return ok and res or nil
end

---Path at the cursor ("" outside YAML buffers).
---@return string
function M.path()
	local i = info()
	if not i or i.path == "" then
		return ""
	end
	local s = i.path:gsub("%%", "%%%%")
	return i.approximate and (s .. " (approx.)") or s
end

---Document label, only in multi-document buffers ("" otherwise).
---@return string
function M.doc()
	local i = info()
	return i and i.doc and (i.doc:gsub("%%", "%%%%")) or ""
end

return M
