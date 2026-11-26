-- In after/ so it runs after $VIMRUNTIME/ftplugin/yaml.vim, which assigns b:undo_ftplugin;
-- appending here keeps our detach in it.
require("nvim-yaml").attach(0)

local undo = "exe 'lua require(\"nvim-yaml\").detach(0)'"
local existing = vim.b.undo_ftplugin
if existing and existing ~= "" then
	if not existing:find(undo, 1, true) then
		vim.b.undo_ftplugin = existing .. " | " .. undo
	end
else
	vim.b.undo_ftplugin = undo
end
