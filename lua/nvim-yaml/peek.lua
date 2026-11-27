---@mod nvim-yaml.peek `:YamlPeek {path}`: show the value at a path in a float, without moving

local M = {}

local function notify(msg)
	vim.notify("nvim-yaml: " .. msg, vim.log.levels.WARN)
end

---Lines of `node` (a pair or list item) with the common indentation removed.
local function node_lines(buf, node)
	local sr, sc = node:start()
	local last = require("nvim-yaml.edit.move").last_row(node)
	local lines = vim.api.nvim_buf_get_lines(buf, sr, last + 1, false)
	lines[1] = lines[1]:sub(sc + 1)
	for i = 2, #lines do
		local l = lines[i]
		local ind = #l:match("^ *")
		lines[i] = l:sub(math.min(ind, sc) + 1)
	end
	return lines
end

---@param path string
---@return boolean shown
function M.peek(path)
	local p = require("nvim-yaml.path")
	local segs, err = p.parse(vim.trim(path or ""))
	if not segs then
		notify(err)
		return false
	end
	if #segs == 0 then
		notify("usage: :YamlPeek {path}, e.g. :YamlPeek spec.containers[0].image")
		return false
	end
	local buf = vim.api.nvim_get_current_buf()
	local row = vim.api.nvim_win_get_cursor(0)[1] - 1
	local doc = require("nvim-yaml.docs").at(buf, row)
	local target = p.find(buf, segs, doc and doc.index or 1)
	if not target then
		notify(("`%s` isn't in this document"):format(p.format(segs)))
		return false
	end
	local lines = node_lines(buf, target)
	local max = 40
	if #lines > max then
		local more = #lines - max
		lines = vim.list_slice(lines, 1, max)
		lines[#lines + 1] = ("# … %d more line%s"):format(more, more == 1 and "" or "s")
	end
	local r = target:start()
	table.insert(lines, 1, ("# %s  (line %d)"):format(p.format(segs), r + 1))
	if M.win and vim.api.nvim_win_is_valid(M.win) then
		vim.api.nvim_win_close(M.win, true)
	end
	local _, win = vim.lsp.util.open_floating_preview(lines, "yaml", { border = "rounded", focus = false })
	M.win = win
	return true
end

---Keymap: start `:YamlPeek ` on the command line, so paths can be completed.
function M.prompt()
	vim.api.nvim_feedkeys(":YamlPeek ", "n", false)
end

return M
