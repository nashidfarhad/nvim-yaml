-- Minimal init for tests: this plugin, mini.nvim (for mini.test) and the yaml parser from deps/.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")

vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:append(root .. "/after")
vim.opt.runtimepath:prepend(root .. "/deps/mini.nvim")
vim.opt.runtimepath:prepend(root .. "/deps/site")

vim.o.swapfile = false
vim.o.shadafile = "NONE"

if #vim.api.nvim_list_uis() == 0 then
	require("mini.test").setup()
end
