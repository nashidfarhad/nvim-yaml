-- A clean config for trying the playground without your own setup:
--   nvim --clean -u playground/init.lua playground/files/k8s.yaml
-- It loads only nvim-yaml from this checkout, the yaml parser (from deps/ if `make deps`
-- built one, else your own), and the options the tutorials mention.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
local here = root .. "/playground"

vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:append(root .. "/after")
vim.opt.runtimepath:append(root .. "/deps/site")
vim.opt.runtimepath:append(vim.fn.stdpath("data") .. "/site") -- --clean leaves this out

vim.g.mapleader = " "
vim.o.number = true
vim.o.signcolumn = "yes"
vim.o.swapfile = false
vim.o.splitright = true
vim.o.startofline = true -- `21G` goes to the first character of line 21
vim.o.expandtab = true
vim.o.shiftwidth = 2 -- :JsonToYaml and the smart newline indent by 'shiftwidth'
vim.diagnostic.config({ virtual_text = true, severity_sort = true })

local yq = root .. "/deps/tools/bin/yq" -- from `make tools`
require("nvim-yaml").setup({
	yq = { cmd = vim.fn.executable(yq) == 1 and yq or "yq" },
	schema = {
		schemas = {
			{ name = "Playground service", uri = vim.uri_from_fname(here .. "/files/schema/service.schema.json") },
		},
	},
})
