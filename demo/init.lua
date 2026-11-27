-- Config for recording the README GIFs with vhs (`make demo`). Not part of the plugin.
-- Loads only this plugin and the yaml parser from deps/, plus a statusline that shows a
-- caption on the left and the keys just pressed on the right.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")

vim.opt.runtimepath:prepend(root)
vim.opt.runtimepath:append(root .. "/after")
vim.opt.runtimepath:prepend(root .. "/deps/site")

vim.g.mapleader = " "
vim.o.termguicolors = true
vim.o.number = true
vim.o.signcolumn = "yes"
vim.o.swapfile = false
vim.o.shadafile = "NONE"
vim.o.showmode = false
vim.o.ruler = false
vim.o.laststatus = 2
vim.o.splitright = true
vim.diagnostic.config({ virtual_text = { spacing = 2 }, severity_sort = true })

local yq = root .. "/deps/tools/bin/yq"
require("nvim-yaml").setup({
	yq = { cmd = vim.fn.executable(yq) == 1 and yq or "yq" },
	-- vhs can't send Alt on macOS, so the recording moves with Ctrl and the key display
	-- shows the default <M-j>/<M-k> instead.
	keymaps = { move_down = "<C-j>", move_up = "<C-k>" },
	docs = {
		-- Kubernetes-style labels: `Deployment/web` instead of `doc 1/3`
		label = function(doc)
			local lines = vim.api.nvim_buf_get_lines(doc.bufnr, doc.start_row, doc.end_row + 1, false)
			local kind, name
			for _, l in ipairs(lines) do
				kind = kind or l:match("^kind:%s*(%S+)")
				name = name or l:match("^  name:%s*(%S+)")
			end
			return kind and (kind .. "/" .. (name or "?")) or nil
		end,
	},
})

-- Caption (set from the tapes with :Cap) and the keys typed in Normal/Visual mode.
local caption, keys, last = "", {}, 0

vim.api.nvim_create_user_command("Cap", function(args)
	caption = args.args
	vim.api.nvim_echo({}, false, {})
	vim.cmd.redrawstatus()
end, { nargs = "*" })

vim.on_key(function(_, typed)
	if not typed or typed == "" then
		return
	end
	local mode = vim.api.nvim_get_mode().mode
	local key = vim.fn.keytrans(typed)
	-- text being typed already shows in the buffer or on the command line
	if mode:match("^c") or (mode:match("^i") and (#key == 1 or key == "<Space>")) or key == ":" then
		return
	end
	local now = vim.uv.now()
	if now - last > 1200 then
		keys = {}
	end
	last = now
	local shown = { ["<NL>"] = "<M-j>", ["<C-J>"] = "<M-j>", ["<C-K>"] = "<M-k>" }
	keys[#keys + 1] = (shown[key] or key):gsub("<Space>", "␣")
	while #keys > 6 do
		table.remove(keys, 1)
	end
	vim.schedule(function()
		vim.cmd.redrawstatus()
	end)
end)

function _G.demo_status()
	local k = vim.uv.now() - last > 2500 and "" or table.concat(keys, " ")
	return ("%%#DemoCaption# %s %%*%%=%%#DemoKeys# %s %%*"):format(caption, k)
end
vim.o.statusline = "%!v:lua.demo_status()"

local function hl()
	vim.api.nvim_set_hl(0, "DemoCaption", { link = "PmenuSel" })
	vim.api.nvim_set_hl(0, "DemoKeys", { link = "Search" })
end
hl()
vim.api.nvim_create_autocmd("ColorScheme", { callback = hl })
