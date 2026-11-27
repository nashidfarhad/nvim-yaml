---@mod nvim-yaml Read, navigate and edit YAML structurally

local M = {}

local config = require("nvim-yaml.config")

local warned_parser = false

---@param opts? table see `require("nvim-yaml.config").defaults`
function M.setup(opts)
	config.setup(opts)
	-- Re-attach buffers that were attached before setup() (e.g. setup called late).
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_loaded(buf) and vim.b[buf].nvim_yaml_attached then
			M.detach(buf)
			M.attach(buf)
		end
	end
end

local function resolve(buf)
	return (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
end

---Attach to a YAML buffer: keymaps, winbar. Called from after/ftplugin/yaml.lua.
---@param buf? integer
function M.attach(buf)
	buf = resolve(buf)
	if vim.b[buf].nvim_yaml_attached then
		return
	end
	if not require("nvim-yaml.ts").has_parser() then
		if not warned_parser then
			warned_parser = true
			vim.notify(
				"nvim-yaml: Tree-sitter `yaml` parser not found, so nvim-yaml is off. Run `:TSInstall yaml`.",
				vim.log.levels.WARN
			)
		end
		return
	end
	vim.b[buf].nvim_yaml_attached = true

	local group = vim.api.nvim_create_augroup("nvim-yaml-buf-" .. buf, { clear = true })
	vim.api.nvim_create_autocmd({ "BufWipeout", "BufDelete" }, {
		group = group,
		buffer = buf,
		callback = function()
			require("nvim-yaml.cache").clear(buf)
		end,
	})

	require("nvim-yaml.keymaps").apply(buf)
	require("nvim-yaml.ui.winbar").attach(buf, group)
	require("nvim-yaml.anchors").attach(buf, group)
	require("nvim-yaml.diagnostics").attach(buf, group)
	require("nvim-yaml.schema").attach(buf, group)
	require("nvim-yaml.folds").attach(buf, group)

	-- Vim's YAML indent re-indents a line when `:` is typed, which undoes the smart newline's
	-- indent after `key: &anchor` and similar. Drop that trigger while the smart newline is on.
	-- Done on InsertEnter because indent/yaml.vim may set 'indentkeys' after this ftplugin runs.
	local resolved = require("nvim-yaml.keymaps").resolved()
	local smart = vim.iter(resolved):any(function(m)
		return m.name == "open_below" or m.name == "insert_newline"
	end)
	if smart then
		vim.api.nvim_create_autocmd("InsertEnter", {
			group = group,
			buffer = buf,
			callback = function()
				local keys = vim.bo[buf].indentkeys
				if keys:find("<:>", 1, true) then
					if vim.b[buf].nvim_yaml_indentkeys == nil then
						vim.b[buf].nvim_yaml_indentkeys = keys
					end
					vim.opt_local.indentkeys:remove("<:>")
				end
			end,
		})
	end
end

---Undo `attach`. Runs from b:undo_ftplugin when the filetype changes.
---@param buf? integer
function M.detach(buf)
	buf = resolve(buf)
	if not vim.b[buf].nvim_yaml_attached then
		return
	end
	pcall(vim.api.nvim_del_augroup_by_name, "nvim-yaml-buf-" .. buf)
	require("nvim-yaml.keymaps").remove(buf)
	require("nvim-yaml.ui.winbar").detach(buf)
	require("nvim-yaml.anchors").detach(buf)
	require("nvim-yaml.diagnostics").detach(buf)
	require("nvim-yaml.folds").detach(buf)
	require("nvim-yaml.cache").clear(buf)
	if vim.b[buf].nvim_yaml_indentkeys then
		vim.bo[buf].indentkeys = vim.b[buf].nvim_yaml_indentkeys
		vim.b[buf].nvim_yaml_indentkeys = nil
	end
	vim.b[buf].nvim_yaml_attached = nil
end

---True if `buf` can be used; otherwise shows why and returns false.
---@param buf? integer
---@return boolean
function M.check_buffer(buf)
	buf = resolve(buf)
	if not require("nvim-yaml.ts").has_parser() then
		vim.notify("nvim-yaml: Tree-sitter `yaml` parser not found. Run `:TSInstall yaml`.", vim.log.levels.ERROR)
		return false
	end
	if not vim.b[buf].nvim_yaml_attached and not vim.bo[buf].filetype:find("yaml") then
		vim.notify("nvim-yaml: not a YAML buffer", vim.log.levels.ERROR)
		return false
	end
	return true
end

---Path at the cursor as a string, or nil.
---@param fmt? "dot"|"jq"|"bracket" default: `path.format`
---@return string?, boolean? approximate
function M.get_path(fmt)
	local res = require("nvim-yaml.path").at_cursor()
	if not res then
		return nil
	end
	local p = require("nvim-yaml.path").format(res.segments, fmt or config.get().path.format)
	return p, res.approximate
end

---Copy the path at the cursor to `path.register` (falls back to the unnamed register).
---@param fmt? "dot"|"jq"|"bracket"
function M.yank_path(fmt)
	if not M.check_buffer() then
		return
	end
	if fmt and not config.formats[fmt] then
		vim.notify(("nvim-yaml: unknown path format '%s' (use dot, jq or bracket)"):format(fmt), vim.log.levels.ERROR)
		return
	end
	local p, approximate = M.get_path(fmt)
	if not p or p == "" then
		vim.notify("nvim-yaml: no YAML path at the cursor", vim.log.levels.WARN)
		return
	end
	local reg = config.get().path.register
	if not pcall(vim.fn.setreg, reg, p) then
		reg = '"'
		vim.fn.setreg(reg, p)
	end
	vim.notify(("Copied%s: %s"):format(approximate and " (approx., parse error)" or "", p), vim.log.levels.INFO)
end

---Pick from all leaf paths in the buffer and jump to the chosen one.
function M.pick_paths()
	if not M.check_buffer() then
		return
	end
	local win = vim.api.nvim_get_current_win()
	local buf = vim.api.nvim_win_get_buf(win)
	local leaves = require("nvim-yaml.path").leaves(buf)
	if #leaves == 0 then
		vim.notify("nvim-yaml: no paths in this buffer", vim.log.levels.INFO)
		return
	end
	local multi = #require("nvim-yaml.docs").list(buf) > 1
	local picker = require("nvim-yaml.ui.picker")
	picker.pick({
		prompt = "YAML paths",
		items = leaves,
		buf = buf,
		format = function(l)
			local s = l.path
			if l.preview ~= "" then
				s = s .. " = " .. l.preview
			end
			return multi and ("[%d] %s"):format(l.doc, s) or s
		end,
		row = function(l)
			return l.row
		end,
		on_choice = function(l)
			picker.jump(win, l.row, l.col)
		end,
	})
end

return M
