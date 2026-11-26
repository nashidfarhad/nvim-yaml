---@mod nvim-yaml.ui.picker Telescope picker with a vim.ui.select fallback

local M = {}

---Jump to a position in `win`, adding to the jumplist and opening folds.
---@param win integer
---@param row integer 0-based
---@param col integer 0-based
function M.jump(win, row, col)
	if not vim.api.nvim_win_is_valid(win) then
		return
	end
	vim.api.nvim_set_current_win(win)
	vim.cmd("normal! m'")
	vim.api.nvim_win_set_cursor(win, { row + 1, col })
	vim.cmd("normal! zv")
end

---@return boolean
function M.use_telescope()
	local backend = require("nvim-yaml.config").get().picker
	if backend == "select" then
		return false
	end
	local ok = pcall(require, "telescope.pickers")
	if not ok and backend == "telescope" then
		vim.notify(
			"nvim-yaml: picker = 'telescope' but Telescope isn't installed; using vim.ui.select",
			vim.log.levels.WARN
		)
	end
	return ok
end

---@class NvimYamlPickOpts
---@field prompt string
---@field items any[]
---@field format fun(item: any): string
---@field on_choice fun(item: any)
---@field buf? integer source buffer, for the Telescope preview
---@field row? fun(item: any): integer 0-based row to show in the preview

local function telescope(opts)
	local pickers = require("telescope.pickers")
	local finders = require("telescope.finders")
	local previewers = require("telescope.previewers")
	local conf = require("telescope.config").values
	local actions = require("telescope.actions")
	local action_state = require("telescope.actions.state")

	local previewer
	if opts.buf and opts.row then
		local lines = vim.api.nvim_buf_get_lines(opts.buf, 0, -1, false)
		local ns = vim.api.nvim_create_namespace("nvim-yaml-preview")
		previewer = previewers.new_buffer_previewer({
			title = "YAML",
			define_preview = function(self, entry)
				local pbuf = self.state.bufnr
				vim.api.nvim_buf_set_lines(pbuf, 0, -1, false, lines)
				vim.bo[pbuf].syntax = "yaml"
				local row = math.min(opts.row(entry.value), #lines - 1)
				vim.api.nvim_buf_clear_namespace(pbuf, ns, 0, -1)
				vim.api.nvim_buf_set_extmark(pbuf, ns, row, 0, { line_hl_group = "TelescopePreviewLine" })
				pcall(vim.api.nvim_win_set_cursor, self.state.winid, { row + 1, 0 })
				vim.api.nvim_win_call(self.state.winid, function()
					vim.cmd("normal! zz")
				end)
			end,
		})
	end

	pickers
		.new({}, {
			prompt_title = opts.prompt,
			finder = finders.new_table({
				results = opts.items,
				entry_maker = function(item)
					local text = opts.format(item)
					return { value = item, display = text, ordinal = text }
				end,
			}),
			sorter = conf.generic_sorter({}),
			previewer = previewer,
			attach_mappings = function(prompt_bufnr)
				actions.select_default:replace(function()
					local entry = action_state.get_selected_entry()
					actions.close(prompt_bufnr)
					if entry then
						-- After Telescope has left insert mode, which moves the cursor one column left.
						vim.schedule(function()
							opts.on_choice(entry.value)
						end)
					end
				end)
				return true
			end,
		})
		:find()
end

---@param opts NvimYamlPickOpts
function M.pick(opts)
	if M.use_telescope() then
		return telescope(opts)
	end
	vim.ui.select(opts.items, { prompt = opts.prompt, format_item = opts.format }, function(item)
		if item then
			opts.on_choice(item)
		end
	end)
end

return M
