-- The Telescope picker, with Telescope + plenary from deps/ (other test files run without them).
local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = MiniTest.new_set({
	hooks = {
		pre_case = function()
			child.setup(false)
			-- Telescope hides its preview in narrow windows (preview_cutoff)
			child.o.columns, child.o.lines = 160, 40
			child.lua("vim.opt.rtp:append(vim.fn.getcwd() .. '/deps/plenary.nvim')")
			child.lua("vim.opt.rtp:append(vim.fn.getcwd() .. '/deps/telescope.nvim')")
			child.lua("require('nvim-yaml').setup({})")
		end,
		post_once = child.stop,
	},
})

-- Poll from the test process: mode changes in the child only happen while its main loop is free,
-- so vim.wait() inside the child would never see them.
local function wait_for(cond)
	for _ = 1, 100 do
		if child.lua_get(cond) then
			return
		end
		vim.uv.sleep(20)
	end
	error("timed out waiting for: " .. cond, 2)
end

local function selected()
	return child.lua_get(
		"(function() local e = require('telescope.actions.state').get_selected_entry(); return e and e.display end)()"
	)
end

T[":YamlPaths filters, previews and jumps"] = function()
	child.open("basic.yaml")
	local win = child.api.nvim_get_current_win()
	child.cmd("YamlPaths")
	wait_for("vim.bo.filetype == 'TelescopePrompt' and vim.api.nvim_get_mode().mode == 'i'")
	child.type_keys("list1r")
	wait_for("require('telescope.actions.state').get_selected_entry() ~= nil")
	eq(selected(), "a.list[1].r = 3")

	local find_preview = [[(function()
		local ns = vim.api.nvim_get_namespaces()['nvim-yaml-preview']
		for _, w in ipairs(vim.api.nvim_list_wins()) do
			local b = vim.api.nvim_win_get_buf(w)
			local marks = ns and vim.api.nvim_buf_get_extmarks(b, ns, 0, -1, {}) or {}
			if w ~= vim.fn.win_getid(1) and #marks > 0 then
				local row = marks[1][2] + 1
				return {
					lines = vim.api.nvim_buf_line_count(b),
					highlighted = row,
					visible = vim.fn.line('w0', w) <= row and row <= vim.fn.line('w$', w),
				}
			end
		end
	end)()]]
	wait_for(find_preview .. " ~= nil")
	eq(child.lua_get(find_preview), { lines = 18, highlighted = 8, visible = true })

	child.type_keys("<CR>")
	wait_for("vim.bo.filetype == 'yaml' and vim.api.nvim_get_mode().mode == 'n'")
	vim.uv.sleep(50)
	eq(child.api.nvim_get_current_win(), win)
	eq(child.api.nvim_win_get_cursor(0), { 8, 6 })
end

T[":YamlDocs lists documents"] = function()
	child.open("multidoc.yaml")
	child.cmd("YamlDocs")
	wait_for("vim.bo.filetype == 'TelescopePrompt' and vim.api.nvim_get_mode().mode == 'i'")
	child.type_keys("three")
	wait_for("require('telescope.actions.state').get_selected_entry() ~= nil")
	eq(selected(), "doc 3/3    name: three")
	child.type_keys("<CR>")
	wait_for("vim.bo.filetype == 'yaml'")
	vim.uv.sleep(50)
	eq(child.api.nvim_win_get_cursor(0), { 7, 0 })
end

return T
