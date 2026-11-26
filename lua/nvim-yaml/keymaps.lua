---@mod nvim-yaml.keymaps Default buffer-local keymaps

local M = {}

---Actions that can be mapped. Keys of `config.keymaps` (other than `prefix`) must be one of these.
---@type table<string, { modes: string[], desc: string, fn: fun() }>
M.actions = {
	next_doc = {
		modes = { "n", "x", "o" },
		desc = "Next YAML document",
		fn = function()
			require("nvim-yaml.docs").jump(1, vim.v.count1)
		end,
	},
	prev_doc = {
		modes = { "n", "x", "o" },
		desc = "Previous YAML document",
		fn = function()
			require("nvim-yaml.docs").jump(-1, vim.v.count1)
		end,
	},
	yank_path = {
		modes = { "n" },
		desc = "Yank YAML path",
		fn = function()
			require("nvim-yaml").yank_path()
		end,
	},
	paths = {
		modes = { "n" },
		desc = "Find YAML path",
		fn = function()
			require("nvim-yaml").pick_paths()
		end,
	},
	docs = {
		modes = { "n" },
		desc = "Find YAML document",
		fn = function()
			require("nvim-yaml.docs").pick()
		end,
	},
}

---Resolved { action = lhs } for the current config (false entries removed).
---@return table<string, string>
function M.resolved()
	local km = require("nvim-yaml.config").get().keymaps
	if km == false then
		return {}
	end
	local out = {}
	for name, lhs in pairs(km) do
		if name ~= "prefix" and lhs and M.actions[name] then
			out[name] = (lhs:gsub("<prefix>", km.prefix))
		end
	end
	return out
end

---@param buf integer
function M.apply(buf)
	M.remove(buf)
	local applied = {}
	for name, lhs in pairs(M.resolved()) do
		local action = M.actions[name]
		vim.keymap.set(action.modes, lhs, action.fn, { buffer = buf, desc = action.desc, silent = true })
		applied[#applied + 1] = { modes = action.modes, lhs = lhs }
	end
	vim.b[buf].nvim_yaml_keymaps = applied

	local km = require("nvim-yaml.config").get().keymaps
	if km and #applied > 0 then
		local ok, wk = pcall(require, "which-key")
		if ok and wk.add then
			pcall(wk.add, { { km.prefix, group = "YAML", buffer = buf } })
		end
	end
end

---@param buf integer
function M.remove(buf)
	for _, m in ipairs(vim.b[buf].nvim_yaml_keymaps or {}) do
		for _, mode in ipairs(m.modes) do
			pcall(vim.keymap.del, mode, m.lhs, { buffer = buf })
		end
	end
	vim.b[buf].nvim_yaml_keymaps = nil
end

return M
