---@mod nvim-yaml.cache Per-buffer cache, invalidated when b:changedtick changes

local M = {}

local NIL = {}

---@type table<integer, { tick: integer, values: table<string, any> }>
local store = {}

---Get `key` for `buf`, computing it with `fn` if the buffer changed since it was stored.
---@generic T
---@param buf integer
---@param key string
---@param fn fun(): T
---@return T
function M.get(buf, key, fn)
	if buf == 0 then
		buf = vim.api.nvim_get_current_buf()
	end
	local tick = vim.api.nvim_buf_get_changedtick(buf)
	local entry = store[buf]
	if not entry or entry.tick ~= tick then
		entry = { tick = tick, values = {} }
		store[buf] = entry
	end
	local v = entry.values[key]
	if v == nil then
		v = fn()
		entry.values[key] = v == nil and NIL or v
		return v
	end
	if v == NIL then
		return nil
	end
	return v
end

---@param buf integer
function M.clear(buf)
	if buf == 0 then
		buf = vim.api.nvim_get_current_buf()
	end
	store[buf] = nil
end

return M
