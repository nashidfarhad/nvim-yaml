---@mod nvim-yaml.folds Structural folds: one per key or list item that spans several lines
---
--- A fold covers the lines under its key (or dash), so the `key:` line stays visible.
--- Use them with `folds.enabled = true` (sets 'foldexpr' in YAML windows), through nvim-ufo
--- (`require("nvim-yaml.integrations.ufo").provider`), or just with `:YamlFoldLevel N`.

local ts = require("nvim-yaml.ts")
local cache = require("nvim-yaml.cache")

local M = {}

M.expr = "v:lua.require'nvim-yaml.folds'.foldexpr(v:lnum)"

---Fold ranges { start_row, end_row } (0-based; start is the key line), outermost first.
---@param buf integer
---@return integer[][]
function M.ranges(buf)
	if buf == 0 then
		buf = vim.api.nvim_get_current_buf()
	end
	return cache.get(buf, "folds", function()
		local root = ts.root(buf)
		local out = {}
		if not root then
			return out
		end
		local last_row = require("nvim-yaml.edit.move").last_row
		local q = vim.treesitter.query.parse("yaml", "(block_mapping_pair) @e (block_sequence_item) @e")
		local seen = {}
		for _, node in q:iter_captures(root, buf) do
			local s = node:start()
			local e = last_row(node)
			-- `- key:` items and their first key start on the same line: keep one fold per line
			if e > s and not seen[s .. ":" .. e] then
				seen[s .. ":" .. e] = true
				out[#out + 1] = { s, e }
			end
		end
		return out
	end)
end

---Fold level of each line (1-based list), from the ranges.
---@param buf integer
---@return integer[]
function M.levels(buf)
	if buf == 0 then
		buf = vim.api.nvim_get_current_buf()
	end
	return cache.get(buf, "fold_levels", function()
		local n = vim.api.nvim_buf_line_count(buf)
		local delta = {}
		for i = 1, n + 2 do
			delta[i] = 0
		end
		for _, r in ipairs(M.ranges(buf)) do
			-- body lines are rows s+1 .. e (0-based) → lines s+2 .. e+1 (1-based)
			delta[r[1] + 2] = delta[r[1] + 2] + 1
			delta[r[2] + 2] = delta[r[2] + 2] - 1
		end
		local levels, cur = {}, 0
		for i = 1, n do
			cur = cur + delta[i]
			levels[i] = cur
		end
		return levels
	end)
end

---'foldexpr' callback.
---@param lnum integer
---@return integer
function M.foldexpr(lnum)
	local ok, levels = pcall(M.levels, vim.api.nvim_get_current_buf())
	return ok and levels[lnum] or 0
end

---Use these folds in `win`.
---@param win integer
function M.enable(win)
	vim.wo[win][0].foldmethod = "expr"
	vim.wo[win][0].foldexpr = M.expr
end

---@param buf integer
---@param group integer
function M.attach(buf, group)
	if not require("nvim-yaml.config").get().folds.enabled then
		return
	end
	for _, win in ipairs(vim.fn.win_findbuf(buf)) do
		M.enable(win)
	end
	vim.api.nvim_create_autocmd("BufWinEnter", {
		group = group,
		buffer = buf,
		callback = function()
			M.enable(vim.api.nvim_get_current_win())
		end,
	})
end

---@param buf integer
function M.detach(buf)
	for _, win in ipairs(vim.fn.win_findbuf(buf)) do
		if vim.wo[win].foldexpr == M.expr then
			vim.wo[win][0].foldmethod = "manual"
			vim.wo[win][0].foldexpr = "0"
		end
	end
end

---`:YamlFoldLevel N`: show N levels of keys, folding everything deeper.
---@param level integer
function M.fold_level(level)
	local buf = vim.api.nvim_get_current_buf()
	local ok, ufo = pcall(require, "ufo")
	if ok and ufo.hasAttached and ufo.hasAttached(buf) then
		ufo.closeFoldsWith(level)
		return
	end
	local win = vim.api.nvim_get_current_win()
	if vim.wo[win].foldexpr ~= M.expr then
		M.enable(win)
	end
	vim.wo[win].foldenable = true
	vim.wo[win].foldlevel = level
end

return M
