local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child, false)

local function health(opts)
	child.lua("require('nvim-yaml').setup(...)", { opts or {} })
	child.cmd("checkhealth nvim-yaml")
	return table.concat(child.api.nvim_buf_get_lines(0, 0, -1, false), "\n")
end

local function has(text, needle)
	if not text:find(needle, 1, true) then
		error(("expected health output to contain %q:\n%s"):format(needle, text), 2)
	end
end

T["reports the parser and config"] = function()
	local out = health()
	has(out, "OK Tree-sitter `yaml` parser found")
	has(out, "OK Configuration is valid")
end

T["reports a usable yq"] = function()
	local out = health({ yq = { cmd = vim.fn.fnamemodify("tests/bin/yq-mikefarah", ":p") } })
	has(out, "OK yq 4.44.3 (mikefarah)")
end

T["warns about the Python yq"] = function()
	local out = health({ yq = { cmd = vim.fn.fnamemodify("tests/bin/yq-python", ":p") } })
	has(out, "WARNING")
	has(out, "is the Python yq")
end

T["reports a missing yq as optional"] = function()
	local out = health({ yq = { cmd = "definitely-not-yq" } })
	has(out, "yq not found (optional; for :YamlQuery, :YamlResolved, :YamlToJson!)")
end

T["lists the keymaps"] = function()
	local out = health()
	has(out, "<leader>yp → yank_path")
	has(out, "]] → next_doc")
end

T["warns when the prefix itself is mapped"] = function()
	child.g.mapleader = " "
	child.cmd('nnoremap <leader>y "+y')
	local out = health()
	has(out, "`<leader>y` is mapped on its own")
end

T["says when keymaps are off"] = function()
	local out = health({ keymaps = false })
	has(out, "Default keymaps are off")
	eq(out:find("→ yank_path", 1, true), nil)
end

return T
