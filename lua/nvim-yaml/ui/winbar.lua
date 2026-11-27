---@mod nvim-yaml.ui.winbar Path (and document) in the winbar

local M = {}

M.expr = "%{%v:lua.require'nvim-yaml.ui.winbar'.render()%}"

local function escape(s)
	return (s:gsub("%%", "%%%%"))
end

---Plain-text pieces for a window: document label (multi-document only), path, approximate flag.
---Cached per buffer changedtick and cursor position.
---@param win integer
---@return { doc: string?, path: string, approximate: boolean }?
function M.info(win)
	local buf = vim.api.nvim_win_get_buf(win)
	if not vim.b[buf].nvim_yaml_attached then
		return nil
	end
	local pos = vim.api.nvim_win_get_cursor(win)
	local row, col = pos[1] - 1, pos[2]
	local fmt = require("nvim-yaml.config").get().path.format
	local tick = vim.api.nvim_buf_get_changedtick(buf)
	local key = table.concat({ tick, row, col, fmt }, ":")
	local last = vim.w[win].nvim_yaml_last
	if last and last.key == key then
		return last.info
	end

	local docs = require("nvim-yaml.docs")
	local res = require("nvim-yaml.path").at(buf, row, col)
	local info = { path = "", approximate = false }
	if res then
		info.path = require("nvim-yaml.path").format(res.segments, fmt)
		if fmt == "jq" and info.path == "." then
			info.path = ""
		end
		info.approximate = res.approximate
	end
	local doc = docs.at(buf, row)
	if doc and doc.count > 1 then
		info.doc = docs.label(doc)
	end
	vim.w[win].nvim_yaml_last = { key = key, info = info }
	return info
end

---Winbar string for the window being drawn.
---@return string
function M.render()
	local ok, res = pcall(function()
		local win = vim.g.statusline_winid
		if not win or win == 0 then
			win = vim.api.nvim_get_current_win()
		end
		local info = M.info(win)
		if not info then
			return ""
		end
		local parts = {}
		if info.doc then
			parts[#parts + 1] = "%#NvimYamlWinbarDoc#" .. escape(info.doc) .. "%*"
		end
		if info.path ~= "" then
			local p = "%<%#NvimYamlWinbarPath#" .. escape(info.path) .. "%*"
			if info.approximate then
				p = p .. "%#NvimYamlWinbarApprox# (approx.)%*"
			end
			parts[#parts + 1] = p
		end
		if #parts == 0 then
			return ""
		end
		return " " .. table.concat(parts, " %#NvimYamlWinbarSep#│%* ")
	end)
	return ok and res or ""
end

function M.set_highlights()
	local hl = function(name, link)
		vim.api.nvim_set_hl(0, name, { link = link, default = true })
	end
	hl("NvimYamlWinbarPath", "WinBar")
	hl("NvimYamlWinbarDoc", "Title")
	hl("NvimYamlWinbarSep", "NonText")
	hl("NvimYamlWinbarApprox", "DiagnosticWarn")
	hl("NvimYamlAliasPreview", "Comment")
	hl("NvimYamlAliasUndefined", "DiagnosticWarn")
end

local function set_local(win)
	if vim.api.nvim_win_get_config(win).relative ~= "" then
		return -- skip floating windows
	end
	vim.api.nvim_set_option_value("winbar", M.expr, { scope = "local", win = win })
end

---Show the winbar for `buf` in every window that displays it, now and later.
---@param buf integer
---@param group integer augroup for buffer-local autocmds
function M.attach(buf, group)
	if not require("nvim-yaml.config").get().path.winbar then
		return
	end
	for _, win in ipairs(vim.fn.win_findbuf(buf)) do
		set_local(win)
	end
	vim.api.nvim_create_autocmd("BufWinEnter", {
		group = group,
		buffer = buf,
		callback = function()
			set_local(vim.api.nvim_get_current_win())
		end,
	})
	-- Redraw only when the visible text changes, not on every cursor move.
	vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
		group = group,
		buffer = buf,
		callback = function()
			local win = vim.api.nvim_get_current_win()
			local before = vim.w[win].nvim_yaml_shown
			local info = M.info(win)
			local now = info and (tostring(info.doc) .. "\0" .. info.path .. tostring(info.approximate)) or ""
			if now ~= before then
				vim.w[win].nvim_yaml_shown = now
				vim.cmd("redrawstatus")
			end
		end,
	})
end

---@param buf integer
function M.detach(buf)
	for _, win in ipairs(vim.fn.win_findbuf(buf)) do
		if vim.wo[win].winbar == M.expr then
			vim.api.nvim_set_option_value("winbar", "", { scope = "local", win = win })
		end
		vim.w[win].nvim_yaml_last = nil
		vim.w[win].nvim_yaml_shown = nil
	end
end

return M
