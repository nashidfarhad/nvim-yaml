---@mod nvim-yaml.config Configuration defaults and validation

local M = {}

---@class NvimYamlConfig
M.defaults = {
	path = {
		-- How paths are written: "dot" (a.b[0].c), "jq" (.a.b[0].c) or "bracket" (["a"]["b"][0]["c"])
		format = "dot",
		-- Show the path (and "doc N/M" for multi-document files) in the winbar
		winbar = true,
		-- Register :YamlYankPath copies into (falls back to the unnamed register if unavailable)
		register = "+",
	},
	docs = {
		-- function(doc) -> string|nil. Custom label for a document in the winbar and the document picker.
		-- `doc` has: index, count, bufnr, start_row, end_row (0-based). Return nil to use "doc N/M".
		label = nil,
	},
	anchors = {
		-- Show what each alias refers to at the end of its line: `*base → {cpu: 1, mem: 2}`
		virtual_text = true,
	},
	diagnostics = {
		enabled = true,
		-- Skip the checks yaml-language-server also makes (syntax, duplicate keys, tabs,
		-- undefined aliases) while it's attached, so they aren't reported twice.
		defer_to_yamlls = true,
		-- Each rule: true (its default severity), false, or "error" | "warn" | "info" | "hint".
		rules = {
			syntax = true,
			duplicate_keys = true,
			tabs = true,
			indentation = true,
			norway = true,
			numbers = true,
			colon_space = true,
			undefined_alias = true,
			duplicate_anchor = true,
			unused_anchor = true,
			trailing_space = true,
			final_newline = true,
		},
	},
	schema = {
		-- Extra schemas for :YamlSchema, e.g. { name = "My service", uri = "https://example.com/schema.json" }
		schemas = {},
	},
	folds = {
		-- Set 'foldmethod'/'foldexpr' in YAML windows to fold by key and list item. Off by default so
		-- your folding setup (e.g. nvim-ufo) stays in charge; :YamlFoldLevel works either way.
		enabled = false,
	},
	-- Files bigger than this (bytes) skip diagnostics and alias previews. 0 = no limit.
	max_filesize = 1024 * 1024,
	-- Picker backend: "auto" (Telescope if installed, else vim.ui.select), "telescope" or "select"
	picker = "auto",
	yq = {
		cmd = "yq",
		timeout_ms = 5000,
	},
	-- Default keymaps are on. Set an action to false to remove it, or `keymaps = false` to remove them all.
	-- "<prefix>" in a value is replaced with `keymaps.prefix`.
	keymaps = {
		prefix = "<leader>y",
		next_doc = "]]",
		prev_doc = "[[",
		next_key = "]k",
		prev_key = "[k",
		parent = "[u",
		child = "]u",
		next_item = "]-",
		prev_item = "[-",
		-- Text objects: kind = letter, mapped as i<letter> and a<letter> in Visual and Operator-pending
		-- mode. Set a kind to false to remove it, or `textobjects = false` to remove them all.
		textobjects = { key = "k", value = "v", pair = "y", item = "i", collection = "m" },
		open_below = "o", -- smart `o`
		insert_newline = "<CR>", -- smart <CR> in Insert mode
		move_down = "<M-j>",
		move_up = "<M-k>",
		paste_below = "]p",
		paste_above = "[p",
		toggle_flow = "<prefix>t",
		cycle_quote = "<prefix>q",
		cycle_multiline = "<prefix>m",
		sort = "<prefix>S", -- Normal: the current mapping; Visual: the selected keys
		goto_anchor = "<prefix>a",
		schema = "<prefix>s",
		peek = "<prefix>k", -- starts `:YamlPeek ` on the command line
		to_json = "<prefix>j",
		anchor_aliases = "<prefix>A",
		yank_path = "<prefix>p",
		paths = "<prefix>f",
		docs = "<prefix>d",
	},
}

M.formats = { dot = true, jq = true, bracket = true }

---@type NvimYamlConfig
local current = vim.deepcopy(M.defaults)

local function one_of(set, label)
	return function(v)
		return set[v] ~= nil, label
	end
end

-- Option names per section (defaults can't be used for this: some default to nil).
local KNOWN = {
	[""] = {
		path = true,
		docs = true,
		anchors = true,
		diagnostics = true,
		schema = true,
		folds = true,
		max_filesize = true,
		picker = true,
		yq = true,
		keymaps = true,
	},
	["diagnostics."] = { enabled = true, defer_to_yamlls = true, rules = true },
	["schema."] = { schemas = true },
	["folds."] = { enabled = true },
	["anchors."] = { virtual_text = true },
	["path."] = { format = true, winbar = true, register = true },
	["docs."] = { label = true },
	["yq."] = { cmd = true, timeout_ms = true },
}

local function warn_unknown(tbl, prefix)
	for k in pairs(tbl) do
		if not KNOWN[prefix][k] then
			vim.notify(("nvim-yaml: unknown option '%s%s' (ignored)"):format(prefix, k), vim.log.levels.WARN)
		end
	end
end

---Validate a full (merged) config. Throws on invalid values.
---@param c NvimYamlConfig
function M.validate(c)
	vim.validate("path", c.path, "table")
	vim.validate("path.format", c.path.format, one_of(M.formats, "one of 'dot', 'jq', 'bracket'"))
	vim.validate("path.winbar", c.path.winbar, "boolean")
	vim.validate("path.register", c.path.register, "string")
	vim.validate("docs", c.docs, "table")
	vim.validate("docs.label", c.docs.label, "function", true)
	vim.validate("anchors", c.anchors, "table")
	vim.validate("anchors.virtual_text", c.anchors.virtual_text, "boolean")
	vim.validate("diagnostics", c.diagnostics, "table")
	vim.validate("diagnostics.enabled", c.diagnostics.enabled, "boolean")
	vim.validate("diagnostics.defer_to_yamlls", c.diagnostics.defer_to_yamlls, "boolean")
	vim.validate("diagnostics.rules", c.diagnostics.rules, "table")
	local sev = { error = true, warn = true, info = true, hint = true }
	for name, v in pairs(c.diagnostics.rules) do
		if type(v) ~= "boolean" and not sev[v] then
			error(
				("diagnostics.rules.%s: expected true, false, or one of 'error', 'warn', 'info', 'hint'"):format(name),
				0
			)
		end
	end
	vim.validate("schema", c.schema, "table")
	vim.validate("schema.schemas", c.schema.schemas, "table")
	for i, sch in ipairs(c.schema.schemas) do
		if type(sch) ~= "table" or type(sch.uri) ~= "string" then
			error(("schema.schemas[%d]: expected { name = string?, uri = string }"):format(i), 0)
		end
	end
	vim.validate("max_filesize", c.max_filesize, "number")
	vim.validate("folds", c.folds, "table")
	vim.validate("folds.enabled", c.folds.enabled, "boolean")
	vim.validate(
		"picker",
		c.picker,
		one_of({ auto = true, telescope = true, select = true }, "one of 'auto', 'telescope', 'select'")
	)
	vim.validate("yq", c.yq, "table")
	vim.validate("yq.cmd", c.yq.cmd, "string")
	vim.validate("yq.timeout_ms", c.yq.timeout_ms, "number")
	vim.validate("keymaps", c.keymaps, { "table", "boolean" })
	if type(c.keymaps) == "boolean" and c.keymaps then
		error("keymaps: expected a table or false, got true", 0)
	end
	if type(c.keymaps) == "table" then
		vim.validate("keymaps.prefix", c.keymaps.prefix, "string")
		for name, lhs in pairs(c.keymaps) do
			if name == "textobjects" then
				vim.validate("keymaps.textobjects", lhs, { "table", "boolean" })
				if lhs == true then
					error("keymaps.textobjects: expected a table or false, got true", 0)
				end
				for kind, letter in pairs(lhs or {}) do
					if letter ~= false and (type(letter) ~= "string" or vim.fn.strchars(letter) ~= 1) then
						error(("keymaps.textobjects.%s: expected a single character or false"):format(kind), 0)
					end
				end
			elseif name ~= "prefix" and lhs ~= false and type(lhs) ~= "string" then
				error(("keymaps.%s: expected a string or false, got %s"):format(name, type(lhs)), 0)
			end
		end
	end
end

---@param opts? table
function M.setup(opts)
	opts = opts or {}
	vim.validate("opts", opts, "table")
	warn_unknown(opts, "")
	for _, section in ipairs({ "path", "docs", "anchors", "diagnostics", "schema", "folds", "yq" }) do
		if type(opts[section]) == "table" then
			warn_unknown(opts[section], section .. ".")
		end
	end
	if type(opts.diagnostics) == "table" and type(opts.diagnostics.rules) == "table" then
		local names = require("nvim-yaml.diagnostics").rule_names
		for name in pairs(opts.diagnostics.rules) do
			if not vim.tbl_contains(names, name) then
				vim.notify(("nvim-yaml: unknown diagnostics rule '%s' (ignored)"):format(name), vim.log.levels.WARN)
			end
		end
	end
	if type(opts.keymaps) == "table" then
		local km = require("nvim-yaml.keymaps")
		for name in pairs(opts.keymaps) do
			if name ~= "prefix" and name ~= "textobjects" and not km.actions[name] then
				vim.notify(("nvim-yaml: unknown keymap '%s' (ignored)"):format(name), vim.log.levels.WARN)
			end
		end
		if type(opts.keymaps.textobjects) == "table" then
			for kind in pairs(opts.keymaps.textobjects) do
				if not km.textobjects[kind] then
					vim.notify(("nvim-yaml: unknown text object '%s' (ignored)"):format(kind), vim.log.levels.WARN)
				end
			end
		end
	end

	local merged = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts)
	if opts.keymaps == false then
		merged.keymaps = false
	end
	local ok, err = pcall(M.validate, merged)
	if not ok then
		error("nvim-yaml: setup: " .. tostring(err), 0)
	end
	current = merged
end

---@return NvimYamlConfig
function M.get()
	return current
end

return M
