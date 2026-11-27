-- An in-process stand-in for yaml-language-server, for tests. Load it in the child with
--   require('tests.fake_yamlls').start({ schemas = {...}, current = {...} })
-- It answers yaml/get/all/jsonSchemas and yaml/get/jsonSchema, and records
-- workspace/didChangeConfiguration in _G.fake_yamlls.settings.
local M = {}

function M.start(opts)
	opts = opts or {}
	_G.fake_yamlls = { schemas = opts.schemas or {}, current = opts.current or {}, settings = nil, requests = {} }
	local function cmd(dispatchers)
		local closing = false
		local srv = {}
		local id = 0
		function srv.request(method, params, callback)
			id = id + 1
			table.insert(_G.fake_yamlls.requests, method)
			local result
			if method == "initialize" then
				result = { capabilities = {} }
			elseif method == "yaml/get/all/jsonSchemas" then
				result = _G.fake_yamlls.schemas
			elseif method == "yaml/get/jsonSchema" then
				result = _G.fake_yamlls.current
			end
			vim.schedule(function()
				callback(nil, result)
			end)
			return true, id
		end
		function srv.notify(method, params)
			if method == "workspace/didChangeConfiguration" then
				_G.fake_yamlls.settings = params.settings
			elseif method == "exit" then
				dispatchers.on_exit(0, 15)
			end
			return true
		end
		function srv.is_closing()
			return closing
		end
		function srv.terminate()
			closing = true
		end
		return srv
	end
	return vim.lsp.start({ name = "yamlls", cmd = cmd, root_dir = vim.fn.getcwd() })
end

return M
