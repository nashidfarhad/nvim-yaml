if vim.g.loaded_nvim_yaml then
	return
end
vim.g.loaded_nvim_yaml = true

local function formats()
	return { "dot", "jq", "bracket" }
end

vim.api.nvim_create_user_command("YamlYankPath", function(args)
	require("nvim-yaml").yank_path(args.args ~= "" and args.args or nil)
end, { nargs = "?", complete = formats, desc = "Copy the YAML path at the cursor" })

vim.api.nvim_create_user_command("YamlPaths", function()
	require("nvim-yaml").pick_paths()
end, { desc = "Pick a YAML path and jump to it" })

vim.api.nvim_create_user_command("YamlDocs", function()
	if require("nvim-yaml").check_buffer() then
		require("nvim-yaml.docs").pick()
	end
end, { desc = "Pick a YAML document and jump to it" })

vim.api.nvim_create_user_command("YamlSet", function(args)
	if require("nvim-yaml").check_buffer() then
		require("nvim-yaml.edit.set").command(args.args)
	end
end, {
	nargs = "+",
	complete = function(arglead, cmdline)
		return require("nvim-yaml.edit.set").complete(arglead, cmdline)
	end,
	desc = "Set a YAML value by path, creating missing keys",
})

for name, fn in pairs({ YamlToggleFlow = "flow", YamlCycleQuote = "quote", YamlCycleMultiline = "multiline" }) do
	vim.api.nvim_create_user_command(name, function()
		if require("nvim-yaml").check_buffer() then
			require("nvim-yaml.edit.toggle")[fn]()
		end
	end, { desc = "nvim-yaml: " .. fn .. " toggle" })
end

local group = vim.api.nvim_create_augroup("nvim-yaml", { clear = true })
vim.api.nvim_create_autocmd("ColorScheme", {
	group = group,
	callback = function()
		require("nvim-yaml.ui.winbar").set_highlights()
	end,
})
require("nvim-yaml.ui.winbar").set_highlights()
