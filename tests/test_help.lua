-- Keeps doc/nvim-yaml.txt in step with the code: every command, keymap action, text object
-- kind, diagnostics rule and option must be documented.
local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child)

local doc = table.concat(vim.fn.readfile("doc/nvim-yaml.txt"), "\n")

local function documented(needle)
	return doc:find(needle, 1, true) ~= nil
end

T["help tags build without duplicates and :help opens"] = function()
	local dir = child.fn.tempname()
	child.fn.mkdir(dir .. "/doc", "p")
	child.fn.writefile(vim.fn.readfile("doc/nvim-yaml.txt"), dir .. "/doc/nvim-yaml.txt")
	child.cmd("helptags " .. dir .. "/doc") -- errors on duplicate tags
	child.lua("vim.opt.runtimepath:prepend(...)", { dir })
	child.cmd("help nvim-yaml")
	eq(child.bo.filetype, "help")
	child.cmd("help :YamlSet")
	eq(child.api.nvim_get_current_line():find("*:YamlSet*", 1, true) ~= nil, true)
end

T["every command has a help tag"] = function()
	local names = child.lua_get([[vim.tbl_filter(function(n)
		return n:match('^Yaml') or n == 'JsonToYaml'
	end, vim.tbl_keys(vim.api.nvim_get_commands({})))]])
	table.sort(names)
	eq(#names >= 19, true)
	local missing = {}
	for _, name in ipairs(names) do
		if not documented("*:" .. name .. "*") then
			missing[#missing + 1] = name
		end
	end
	eq(missing, {})
end

T["every keymap action and text object is in the keymaps table"] = function()
	local actions = child.lua_get("vim.tbl_keys(require('nvim-yaml.keymaps').actions)")
	local kinds = child.lua_get("vim.tbl_keys(require('nvim-yaml.keymaps').textobjects)")
	local missing = {}
	for _, a in ipairs(actions) do
		if not documented("`" .. a .. "`") then
			missing[#missing + 1] = a
		end
	end
	for _, k in ipairs(kinds) do
		if not documented(k .. ' = "') then
			missing[#missing + 1] = "textobjects." .. k
		end
	end
	eq(missing, {})
end

T["every diagnostics rule and option is documented"] = function()
	local rules = child.lua_get("require('nvim-yaml.diagnostics').rule_names")
	local missing = {}
	for _, r in ipairs(rules) do
		if not documented("`" .. r .. "`") then
			missing[#missing + 1] = r
		end
	end
	local defaults = child.lua_get("require('nvim-yaml.config').defaults")
	for section, value in pairs(defaults) do
		if not documented(section) then
			missing[#missing + 1] = section
		end
		if type(value) == "table" and section ~= "keymaps" then
			for key in pairs(value) do
				if not documented(key .. " =") then
					missing[#missing + 1] = section .. "." .. key
				end
			end
		end
	end
	eq(missing, {})
end

T["every highlight group is documented"] = function()
	local groups = child.lua_get([[vim.tbl_filter(function(n) return n:match('^NvimYaml') end,
		vim.fn.getcompletion('NvimYaml', 'highlight'))]])
	eq(#groups >= 6, true)
	local missing = {}
	for _, g in ipairs(groups) do
		if not documented(g) then
			missing[#missing + 1] = g
		end
	end
	eq(missing, {})
end

return T
