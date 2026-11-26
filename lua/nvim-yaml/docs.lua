---@mod nvim-yaml.docs Multi-document index (`---` separators), jumps and labels

local ts = require("nvim-yaml.ts")
local cache = require("nvim-yaml.cache")

local M = {}

---@class NvimYamlDoc
---@field index integer 1-based
---@field count integer number of documents in the buffer
---@field bufnr integer
---@field start_row integer 0-based; the `---` line if there is one
---@field end_row integer 0-based, inclusive

---All documents in the buffer. Cached per changedtick.
---@param buf integer
---@return NvimYamlDoc[]
function M.list(buf)
	if buf == 0 then
		buf = vim.api.nvim_get_current_buf()
	end
	return cache.get(buf, "docs", function()
		local nodes = ts.documents(buf)
		local out = {}
		for i, node in ipairs(nodes) do
			local sr, _, er, ec = node:range()
			if ec == 0 and er > sr then
				er = er - 1
			end
			out[i] = { index = i, count = #nodes, bufnr = buf, start_row = sr, end_row = er }
		end
		return out
	end)
end

---The document containing `row` (0-based). Rows before the first document belong to it.
---@param buf integer
---@param row integer
---@return NvimYamlDoc?
function M.at(buf, row)
	local list = M.list(buf)
	local found = list[1]
	for _, d in ipairs(list) do
		if d.start_row <= row then
			found = d
		else
			break
		end
	end
	return found
end

---Label for a document: the user's `docs.label` hook, or "doc N/M".
---@param doc NvimYamlDoc
---@return string
function M.label(doc)
	local hook = require("nvim-yaml.config").get().docs.label
	if hook then
		local ok, res = pcall(hook, vim.deepcopy(doc))
		if ok and type(res) == "string" and res ~= "" then
			return res
		end
	end
	return ("doc %d/%d"):format(doc.index, doc.count)
end

---Move the cursor `count` documents forward (dir = 1) or back (dir = -1).
---Backward goes to the start of the current document first, like `[[`.
---@param dir 1|-1
---@param count? integer
function M.jump(dir, count)
	count = math.max(count or 1, 1)
	local win = vim.api.nvim_get_current_win()
	local buf = vim.api.nvim_win_get_buf(win)
	local row = vim.api.nvim_win_get_cursor(win)[1] - 1
	local list = M.list(buf)
	local target
	if dir > 0 then
		for _, d in ipairs(list) do
			if d.start_row > row then
				target = d
				count = count - 1
				if count == 0 then
					break
				end
			end
		end
	else
		for i = #list, 1, -1 do
			local d = list[i]
			if d.start_row < row then
				target = d
				count = count - 1
				if count == 0 then
					break
				end
			end
		end
	end
	if not target then
		return
	end
	if vim.api.nvim_get_mode().mode == "n" then
		vim.cmd("normal! m'")
	end
	vim.api.nvim_win_set_cursor(win, { target.start_row + 1, 0 })
end

---Short description of a document for the picker: its first non-comment content line.
---@param doc NvimYamlDoc
---@return string
local function summary(doc)
	local lines = vim.api.nvim_buf_get_lines(doc.bufnr, doc.start_row, doc.end_row + 1, false)
	for _, l in ipairs(lines) do
		if not l:match("^%s*$") and not l:match("^%s*#") and not l:match("^%-%-%-%s*$") then
			return vim.trim(l)
		end
	end
	return "(empty)"
end

---Pick a document and jump to it.
function M.pick()
	local win = vim.api.nvim_get_current_win()
	local buf = vim.api.nvim_win_get_buf(win)
	local list = M.list(buf)
	if #list == 0 then
		vim.notify("nvim-yaml: no documents in this buffer", vim.log.levels.INFO)
		return
	end
	require("nvim-yaml.ui.picker").pick({
		prompt = "YAML documents",
		items = list,
		buf = buf,
		format = function(d)
			local label = M.label(d)
			local default = ("doc %d/%d"):format(d.index, d.count)
			if label == default then
				return ("%-10s %s"):format(label, summary(d))
			end
			return ("%-10s %s"):format(default, label)
		end,
		row = function(d)
			return d.start_row
		end,
		on_choice = function(d)
			require("nvim-yaml.ui.picker").jump(win, d.start_row, 0)
		end,
	})
end

return M
