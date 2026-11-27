---@mod nvim-yaml.ui.scratch A reusable scratch split for results

local M = {}

---Show `lines` in a scratch buffer named `name` (reused if it's already open).
---@param name string e.g. "nvim-yaml://query"
---@param lines string[]
---@param opts? { filetype?: string, readonly?: boolean, title?: string }
---@return integer buf, integer win
function M.show(name, lines, opts)
	opts = opts or {}
	local buf = vim.fn.bufnr(name)
	if buf == -1 or not vim.api.nvim_buf_is_valid(buf) then
		buf = vim.api.nvim_create_buf(false, true)
		vim.api.nvim_buf_set_name(buf, name)
	end
	local win = vim.fn.bufwinid(buf)
	local from = vim.api.nvim_get_current_win()
	if win == -1 then
		vim.cmd(("botright %dsplit"):format(math.max(math.min(#lines + 1, 20), 5)))
		win = vim.api.nvim_get_current_win()
		vim.api.nvim_win_set_buf(win, buf)
	end
	vim.bo[buf].buftype = "nofile"
	vim.bo[buf].bufhidden = "hide"
	vim.bo[buf].swapfile = false
	vim.bo[buf].modifiable = true
	vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
	vim.bo[buf].modified = false
	if opts.filetype and vim.bo[buf].filetype ~= opts.filetype then
		vim.bo[buf].filetype = opts.filetype
	end
	vim.bo[buf].modifiable = not opts.readonly
	vim.bo[buf].readonly = opts.readonly or false
	if opts.title then
		vim.b[buf].nvim_yaml_title = opts.title
	end
	vim.api.nvim_win_set_cursor(win, { 1, 0 })
	if opts.stay then
		vim.api.nvim_set_current_win(from)
	end
	return buf, win
end

return M
