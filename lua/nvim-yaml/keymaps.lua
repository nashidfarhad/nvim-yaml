---@mod nvim-yaml.keymaps Default buffer-local keymaps

local M = {}

local NXO = { "n", "x", "o" }

local function motion(desc, fn)
	return {
		modes = NXO,
		desc = desc,
		fn = function()
			fn(vim.v.count1)
		end,
	}
end

---Actions that can be mapped. Keys of `config.keymaps` (other than `prefix` and `textobjects`)
---must be one of these.
---@type table<string, { modes: string[], desc: string, fn: fun(): string?, expr: boolean? }>
M.actions = {
	next_doc = motion("Next YAML document", function(n)
		require("nvim-yaml.docs").jump(1, n)
	end),
	prev_doc = motion("Previous YAML document", function(n)
		require("nvim-yaml.docs").jump(-1, n)
	end),
	next_key = motion("Next YAML key", function(n)
		require("nvim-yaml.motions").sibling_key(1, n)
	end),
	prev_key = motion("Previous YAML key", function(n)
		require("nvim-yaml.motions").sibling_key(-1, n)
	end),
	parent = motion("Parent YAML key", function(n)
		require("nvim-yaml.motions").parent(n)
	end),
	child = motion("First child YAML key", function(n)
		require("nvim-yaml.motions").child(n)
	end),
	next_item = motion("Next YAML list item", function(n)
		require("nvim-yaml.motions").sibling_item(1, n)
	end),
	prev_item = motion("Previous YAML list item", function(n)
		require("nvim-yaml.motions").sibling_item(-1, n)
	end),
	open_below = {
		modes = { "n" },
		expr = true,
		desc = "Open a YAML-aware line below",
		fn = function()
			return require("nvim-yaml.edit.newline").open_below()
		end,
	},
	insert_newline = {
		modes = { "i" },
		expr = true,
		desc = "YAML-aware newline",
		fn = function()
			return require("nvim-yaml.edit.newline").insert_newline()
		end,
	},
	move_down = {
		modes = { "n" },
		desc = "Move YAML key/item down",
		fn = function()
			require("nvim-yaml.edit.move").move(1, vim.v.count1)
		end,
	},
	move_up = {
		modes = { "n" },
		desc = "Move YAML key/item up",
		fn = function()
			require("nvim-yaml.edit.move").move(-1, vim.v.count1)
		end,
	},
	paste_below = {
		modes = { "n" },
		desc = "Paste below at the YAML level",
		fn = function()
			require("nvim-yaml.edit.reindent").paste(true)
		end,
	},
	paste_above = {
		modes = { "n" },
		desc = "Paste above at the YAML level",
		fn = function()
			require("nvim-yaml.edit.reindent").paste(false)
		end,
	},
	toggle_flow = {
		modes = { "n" },
		desc = "Toggle YAML flow/block style",
		fn = function()
			require("nvim-yaml.edit.toggle").flow()
		end,
	},
	cycle_quote = {
		modes = { "n" },
		desc = "Cycle YAML quote style",
		fn = function()
			require("nvim-yaml.edit.toggle").quote()
		end,
	},
	cycle_multiline = {
		modes = { "n" },
		desc = "Cycle YAML string style (| >)",
		fn = function()
			require("nvim-yaml.edit.toggle").multiline()
		end,
	},
	sort = {
		modes = { "n", "x" },
		desc = "Sort YAML keys",
		fn = function()
			if vim.api.nvim_get_mode().mode:match("^[vV\22]") then
				require("nvim-yaml.edit.sort").visual()
			else
				require("nvim-yaml.edit.sort").sort()
			end
		end,
	},
	goto_anchor = {
		modes = { "n" },
		desc = "Go to YAML anchor",
		fn = function()
			require("nvim-yaml.anchors").goto_anchor()
		end,
	},
	anchor_aliases = {
		modes = { "n" },
		desc = "List YAML anchor's aliases",
		fn = function()
			require("nvim-yaml.anchors").references()
		end,
	},
	schema = {
		modes = { "n" },
		desc = "Pick YAML schema",
		fn = function()
			require("nvim-yaml.schema").pick(false)
		end,
	},
	peek = {
		modes = { "n" },
		desc = "Peek YAML value at path",
		fn = function()
			require("nvim-yaml.peek").prompt()
		end,
	},
	to_json = {
		modes = { "n" },
		desc = "Show YAML as JSON",
		fn = function()
			require("nvim-yaml.query").to_json({ range = 0, bang = false })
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

---Text object kinds, in `keymaps.textobjects`: kind = letter (mapped as i<letter> and a<letter>).
M.textobjects = {
	key = "YAML key",
	value = "YAML value",
	pair = "YAML key-value pair",
	item = "YAML list item",
	collection = "YAML mapping/sequence",
}

---@class NvimYamlKeymap
---@field name string action name, or "textobjects.<kind>"
---@field lhs string
---@field modes string[]
---@field desc string
---@field fn fun(): string?
---@field expr boolean?

---All keymaps for the current config (removed ones left out), sorted by name then lhs.
---@return NvimYamlKeymap[]
function M.resolved()
	local km = require("nvim-yaml.config").get().keymaps
	if km == false then
		return {}
	end
	local out = {}
	for name, lhs in pairs(km) do
		local action = M.actions[name]
		if action and lhs then
			out[#out + 1] = {
				name = name,
				lhs = (lhs:gsub("<prefix>", km.prefix)),
				modes = action.modes,
				desc = action.desc,
				fn = action.fn,
				expr = action.expr,
			}
		end
	end
	if km.textobjects then
		for kind, letter in pairs(km.textobjects) do
			if letter and M.textobjects[kind] then
				for _, ia in ipairs({ "i", "a" }) do
					local around = ia == "a"
					out[#out + 1] = {
						name = "textobjects." .. kind,
						lhs = ia .. letter,
						modes = { "x", "o" },
						desc = (around and "Around " or "Inner ") .. M.textobjects[kind],
						fn = function()
							require("nvim-yaml.textobjects").run(kind, around)
						end,
					}
				end
			end
		end
	end
	table.sort(out, function(a, b)
		if a.name ~= b.name then
			return a.name < b.name
		end
		return a.lhs > b.lhs -- i before a
	end)
	return out
end

---@param buf integer
function M.apply(buf)
	M.remove(buf)
	local applied = {}
	for _, map in ipairs(M.resolved()) do
		vim.keymap.set(map.modes, map.lhs, map.fn, { buffer = buf, desc = map.desc, silent = true, expr = map.expr })
		applied[#applied + 1] = { modes = map.modes, lhs = map.lhs }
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
