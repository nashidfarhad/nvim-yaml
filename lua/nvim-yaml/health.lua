---@mod nvim-yaml.health :checkhealth nvim-yaml

local M = {}

function M.check()
	local h = vim.health
	local config = require("nvim-yaml.config")

	h.start("nvim-yaml: required")
	if vim.fn.has("nvim-0.11") == 1 then
		h.ok("Neovim " .. tostring(vim.version()))
	else
		h.error("Neovim 0.11 or later is required, found " .. tostring(vim.version()))
	end

	if require("nvim-yaml.ts").has_parser() then
		local where = vim.api.nvim_get_runtime_file("parser/yaml.*", false)[1]
		h.ok("Tree-sitter `yaml` parser found" .. (where and (": " .. where) or ""))
	else
		h.error("Tree-sitter `yaml` parser not found", {
			"With nvim-treesitter: `:TSInstall yaml`",
			"Or put a compiled `parser/yaml.so` on 'runtimepath'",
		})
	end

	local ok, err = pcall(config.validate, config.get())
	if ok then
		h.ok("Configuration is valid")
	else
		h.error("Invalid configuration: " .. tostring(err))
	end

	h.start("nvim-yaml: optional")

	local yq = require("nvim-yaml.yq")
	local info = yq.detect(true)
	local used_by = #yq.commands > 0 and ("Enables: " .. table.concat(yq.commands, ", "))
		or "No commands in this version use it yet."
	if info.available then
		h.ok(("yq %s (mikefarah) at `%s`. %s"):format(info.version or "?", vim.fn.exepath(info.cmd), used_by))
	elseif info.kind == "python" then
		h.warn(("`%s` is the Python yq, not mikefarah's yq v4. yq features stay off."):format(info.cmd), {
			"Install mikefarah's yq: " .. yq.install_hint(),
			"Or set `yq.cmd` to its path",
		})
	elseif info.kind == "mikefarah" then
		h.warn(("yq %s is too old; v4 or later is needed. yq features stay off."):format(info.version or "?"), {
			"Upgrade: " .. yq.install_hint(),
		})
	elseif info.kind == "unknown" then
		h.warn(("`%s --version` didn't identify mikefarah's yq: %s"):format(info.cmd, info.output or ""), {
			"Install: " .. yq.install_hint(),
		})
	else
		h.info(("yq not found (optional). %s Install: %s"):format(used_by, yq.install_hint()))
	end

	if vim.fn.executable("yaml-language-server") == 1 then
		h.ok("yaml-language-server found")
	else
		h.info("yaml-language-server not found (optional). Install with `:MasonInstall yaml-language-server`")
	end

	if pcall(require, "telescope.pickers") then
		h.ok("Telescope found: pickers use Telescope")
	else
		h.info("Telescope not found: pickers use vim.ui.select")
	end

	if pcall(require, "lualine") then
		h.ok("lualine found: add `require('nvim-yaml.integrations.lualine').path` to a section to show the path")
	end

	h.start("nvim-yaml: keymaps")
	local km = config.get().keymaps
	if km == false then
		h.info("Default keymaps are off (`keymaps = false`)")
	else
		local by_name, order = {}, {}
		for _, map in ipairs(require("nvim-yaml.keymaps").resolved()) do
			if not by_name[map.name] then
				by_name[map.name] = {}
				order[#order + 1] = map.name
			end
			table.insert(by_name[map.name], map.lhs)
		end
		local lines = {}
		for _, name in ipairs(order) do
			lines[#lines + 1] = ("%s → %s"):format(table.concat(by_name[name], "/"), name)
		end
		h.ok("Buffer-local keymaps in YAML buffers: " .. table.concat(lines, ", "))
		local global = vim.fn.maparg(km.prefix, "n")
		if global ~= "" then
			h.warn(
				("`%s` is mapped on its own (to `%s`), so it waits 'timeoutlen' in YAML buffers before running"):format(
					km.prefix,
					global
				),
				{ "Set `keymaps.prefix` to another key, e.g. `<localleader>`" }
			)
		end
	end
end

return M
