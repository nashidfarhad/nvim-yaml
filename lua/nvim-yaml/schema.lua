---@mod nvim-yaml.schema Pick the JSON schema yaml-language-server uses for a buffer
---
--- `:YamlSchema`  pick a schema for this buffer, for this session (sent to yamlls as settings)
--- `:YamlSchema!` pick a schema and write it into the file as a modeline:
---                `# yaml-language-server: $schema=<url>`
--- The list comes from yamlls (its SchemaStore catalogue and configured schemas) plus
--- `schema.schemas` from setup(). The schema yamlls is using is shown by the lualine component
--- `require("nvim-yaml.integrations.lualine").schema`.

local M = {}

M.MODELINE = "# yaml-language-server: $schema="

local function notify(msg, level)
	vim.notify("nvim-yaml: " .. msg, level or vim.log.levels.WARN)
end

---@param buf integer
---@return vim.lsp.Client?
function M.client(buf)
	return vim.lsp.get_clients({ bufnr = buf, name = "yamlls" })[1]
end

---Display name for a schema entry.
---@param s { name?: string, uri: string }
---@return string
function M.name_of(s)
	if s.name and s.name ~= "" then
		return s.name
	end
	local base = s.uri:match("([^/]+)$") or s.uri
	return (base:gsub("%.json$", ""):gsub("%.schema$", ""))
end

---The schema yamlls is using for `buf` (cached; see `refresh`).
---@param buf? integer
---@return { name: string, uri: string }?
function M.current(buf)
	buf = (buf == nil or buf == 0) and vim.api.nvim_get_current_buf() or buf
	local s = vim.b[buf].nvim_yaml_schema
	return type(s) == "table" and s or nil
end

---Ask yamlls which schema `buf` uses and cache it for the statusline.
---@param buf integer
---@param cb? fun(schema: { name: string, uri: string }?)
function M.refresh(buf, cb)
	local client = M.client(buf)
	if not client then
		vim.b[buf].nvim_yaml_schema = nil
		return cb and cb(nil)
	end
	client:request("yaml/get/jsonSchema", vim.uri_from_bufnr(buf), function(err, result)
		if not vim.api.nvim_buf_is_valid(buf) then
			return
		end
		local s = (not err and type(result) == "table") and result[1] or nil
		local current = s and s.uri and { name = M.name_of(s), uri = s.uri } or nil
		vim.b[buf].nvim_yaml_schema = current
		vim.cmd("redrawstatus")
		if cb then
			cb(current)
		end
	end, buf)
end

---Associate `uri` with this buffer's file in yamlls's settings (nil removes our association).
---@param buf integer
---@param client vim.lsp.Client
---@param uri string?
function M.apply_settings(buf, client, uri)
	local file = vim.api.nvim_buf_get_name(buf)
	if file == "" then
		return notify("this buffer has no file name; use `:YamlSchema!` to write a modeline instead")
	end
	local settings = client.settings or {}
	settings.yaml = settings.yaml or {}
	local schemas = settings.yaml.schemas or {}
	-- drop this file from every association we may have made before
	for key, globs in pairs(schemas) do
		if globs == file then
			schemas[key] = nil
		elseif type(globs) == "table" then
			local kept = vim.tbl_filter(function(g)
				return g ~= file
			end, globs)
			schemas[key] = #kept > 0 and kept or nil
		end
	end
	if uri then
		local existing = schemas[uri]
		if existing == nil then
			schemas[uri] = file
		elseif type(existing) == "string" then
			schemas[uri] = { existing, file }
		else
			table.insert(existing, file)
		end
	end
	settings.yaml.schemas = schemas
	client.settings = settings
	client:notify("workspace/didChangeConfiguration", { settings = settings })
	vim.b[buf].nvim_yaml_schema_override = uri
	vim.defer_fn(function()
		M.refresh(buf)
	end, 200)
end

---Write (or replace, or with nil remove) the schema modeline at the top of `buf`.
---@param buf integer
---@param uri string?
function M.write_modeline(buf, uri)
	local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
	for i, l in ipairs(lines) do
		if l:find(M.MODELINE, 1, true) == 1 or l:match("^%s*#%s*yaml%-language%-server:%s*%$schema=") then
			if uri then
				vim.api.nvim_buf_set_lines(buf, i - 1, i, false, { M.MODELINE .. uri })
			else
				vim.api.nvim_buf_set_lines(buf, i - 1, i, false, {})
			end
			return
		end
	end
	if uri then
		vim.api.nvim_buf_set_lines(buf, 0, 0, false, { M.MODELINE .. uri })
	end
end

---Pick a schema and apply it.
---@param modeline boolean write it into the file instead of this session's settings
function M.pick(modeline)
	local buf = vim.api.nvim_get_current_buf()
	local client = M.client(buf)
	if not client and not modeline then
		return notify(
			"yaml-language-server isn't attached to this buffer. Install it (`:MasonInstall yaml-language-server`) "
				.. "and enable it, or use `:YamlSchema!` to write a modeline."
		)
	end
	local user = require("nvim-yaml.config").get().schema.schemas

	local function show(remote)
		local items, seen = {}, {}
		local has_override = vim.b[buf].nvim_yaml_schema_override ~= nil
		if modeline then
			for _, l in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
				if l:find("yaml-language-server:", 1, true) and l:find("$schema=", 1, true) then
					has_override = true
				end
			end
		end
		if has_override then
			items[#items + 1] = { clear = true, label = modeline and "(remove the schema modeline)" or "(no override)" }
		end
		local function add(s, source)
			if s.uri and not seen[s.uri] then
				seen[s.uri] = true
				items[#items + 1] = {
					uri = s.uri,
					name = M.name_of(s),
					description = s.description,
					current = s.usedForCurrentFile,
					source = source,
				}
			end
		end
		for _, s in ipairs(user) do
			add(s, "config")
		end
		local rest = {}
		for _, s in ipairs(remote or {}) do
			rest[#rest + 1] = s
		end
		table.sort(rest, function(a, b)
			return M.name_of(a):lower() < M.name_of(b):lower()
		end)
		for _, s in ipairs(rest) do
			add(s, s.fromStore and "SchemaStore" or "yamlls")
		end
		if #items == 0 then
			return notify("no schemas available (yamlls returned none and `schema.schemas` is empty)")
		end
		local cur = M.current(buf)
		require("nvim-yaml.ui.picker").pick({
			prompt = modeline and "YAML schema (write modeline)" or "YAML schema (this session)",
			items = items,
			format = function(it)
				if it.clear then
					return it.label
				end
				local mark = (it.current or (cur and cur.uri == it.uri)) and "● " or "  "
				local desc = it.description and it.description ~= "" and (" — " .. it.description) or ""
				return mark .. it.name .. desc
			end,
			on_choice = function(it)
				local uri = (not it.clear) and it.uri or nil
				if modeline then
					M.write_modeline(buf, uri)
					if client then
						vim.defer_fn(function()
							M.refresh(buf)
						end, 300)
					end
				else
					M.apply_settings(buf, client, uri)
				end
				if uri then
					vim.notify(("nvim-yaml: schema set to %s"):format(it.name), vim.log.levels.INFO)
				end
			end,
		})
	end

	if not client then
		return show({})
	end
	client:request("yaml/get/all/jsonSchemas", vim.uri_from_bufnr(buf), function(err, result)
		if err then
			notify("yamlls couldn't list schemas: " .. tostring(err.message or err))
			return show({})
		end
		show(type(result) == "table" and result or {})
	end, buf)
end

---Keep the cached schema up to date for the statusline.
---@param buf integer
---@param group integer
function M.attach(buf, group)
	vim.api.nvim_create_autocmd({ "LspAttach", "BufWritePost", "BufEnter" }, {
		group = group,
		buffer = buf,
		callback = function()
			vim.defer_fn(function()
				if vim.api.nvim_buf_is_valid(buf) then
					M.refresh(buf)
				end
			end, 100)
		end,
	})
	vim.api.nvim_create_autocmd("LspDetach", {
		group = group,
		buffer = buf,
		callback = function(ev)
			local c = vim.lsp.get_client_by_id(ev.data.client_id)
			if c and c.name == "yamlls" then
				vim.b[buf].nvim_yaml_schema = nil
			end
		end,
	})
	if M.client(buf) then
		M.refresh(buf)
	end
end

return M
