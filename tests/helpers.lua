-- Shared test helpers. Each test set gets a child Neovim started with scripts/minimal_init.lua.
local H = {}

H.eq = MiniTest.expect.equality
H.neq = MiniTest.expect.no_equality

---@return MiniTest.child
function H.new_child()
	local child = MiniTest.new_child_neovim()

	---Restart the child and run setup(opts). Pass opts = false to skip setup().
	function child.setup(opts)
		child.restart({ "-u", "scripts/minimal_init.lua" })
		child.o.lines, child.o.columns = 20, 70
		if opts ~= false then
			child.lua("require('nvim-yaml').setup(...)", { opts or {} })
		end
	end

	---Open a fixture from tests/fixtures/.
	function child.open(name)
		child.cmd("edit tests/fixtures/" .. name)
	end

	---Open a scratch YAML buffer with `lines`.
	function child.yaml(lines)
		if type(lines) == "string" then
			lines = vim.split(lines, "\n")
		end
		child.cmd("enew")
		child.api.nvim_buf_set_lines(0, 0, -1, false, lines)
		child.bo.filetype = "yaml"
	end

	---Path string at a 1-based (line, col) cursor position.
	function child.path_at(line, col, fmt)
		child.api.nvim_win_set_cursor(0, { line, col })
		return child.lua_get("require('nvim-yaml').get_path(...)", { fmt })
	end

	---Messages printed so far (vim.notify output in a headless child).
	function child.messages()
		return child.cmd_capture("messages")
	end

	return child
end

---Test set with a child Neovim that's restarted and set up before each case.
---@param child MiniTest.child
---@param opts? table setup() options
function H.set(child, opts)
	return MiniTest.new_set({
		hooks = {
			pre_case = function()
				child.setup(opts)
			end,
			post_once = child.stop,
		},
	})
end

return H
