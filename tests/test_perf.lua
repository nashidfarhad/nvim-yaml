-- Rough performance guards on a generated ~10k-line file. Limits are loose so CI noise
-- doesn't cause failures, but they catch accidental O(n) work on cursor moves.
local H = require("tests.helpers")
local eq = H.eq

local child = H.new_child()
local T = H.set(child)

local function big_file()
	child.lua([[
		local lines = {}
		for i = 1, 400 do
			vim.list_extend(lines, {
				'item' .. i .. ':',
				'  name: thing-' .. i,
				'  enabled: true',
				'  tags: [a, b, c]',
				'  spec:',
				'    replicas: 3',
				'    containers:',
				'      - name: app',
				'        image: example/app:1.0',
				'        ports:',
				'          - containerPort: 8080',
				'          - containerPort: 9090',
				'        env:',
				'          - name: MODE',
				'            value: prod',
				'      - name: sidecar',
				'        image: example/sidecar:2.0',
				'    labels:',
				'      tier: backend',
				'      owner: team-' .. i,
				'  notes: |',
				'    first line',
				'    second line',
				'  # comment',
				'',
			})
		end
		vim.cmd('enew')
		vim.api.nvim_buf_set_lines(0, 0, -1, false, lines)
		vim.bo.filetype = 'yaml'
	]])
	return child.api.nvim_buf_line_count(0)
end

T["path lookup at the cursor stays fast"] = function()
	eq(big_file() >= 10000, true)
	local avg_ms = child.lua_get([[(function()
		local p = require('nvim-yaml.path')
		local n = vim.api.nvim_buf_line_count(0)
		p.at(0, n - 10, 10) -- warm up (first parse)
		local start = vim.uv.hrtime()
		local runs = 500
		for i = 1, runs do
			local row = (i * 37) % n
			p.at(0, row, 12)
		end
		return (vim.uv.hrtime() - start) / runs / 1e6
	end)()]])
	if avg_ms > 2 then
		error(("path lookup averaged %.3f ms (limit 2 ms)"):format(avg_ms))
	end
end

T["a full lint stays fast"] = function()
	big_file()
	local res = child.lua_get([[(function()
		local d = require('nvim-yaml.diagnostics')
		d.lint(0) -- warm up
		-- invalidate caches with a real (no-op) change
		vim.api.nvim_buf_set_lines(0, 0, 1, false, vim.api.nvim_buf_get_lines(0, 0, 1, false))
		local t0 = vim.uv.hrtime()
		local items = d.lint(0)
		return { #items, (vim.uv.hrtime() - t0) / 1e6 }
	end)()]])
	eq(res[1], 0)
	if res[2] > 100 then
		error(("full lint took %.1f ms (limit 100 ms; target 50 ms)"):format(res[2]))
	end
	MiniTest.add_note(("full lint of 10k lines: %.1f ms"):format(res[2]))
end

T["the leaf index builds quickly and is cached"] = function()
	big_file()
	local times = child.lua_get([[(function()
		local p = require('nvim-yaml.path')
		local t0 = vim.uv.hrtime()
		local n = #p.leaves(0)
		local t1 = vim.uv.hrtime()
		p.leaves(0)
		local t2 = vim.uv.hrtime()
		return { n, (t1 - t0) / 1e6, (t2 - t1) / 1e6 }
	end)()]])
	eq(times[1], 400 * 17)
	if times[2] > 500 then
		error(("leaf index took %.1f ms (limit 500 ms)"):format(times[2]))
	end
	if times[3] > 1 then
		error(("cached leaf index took %.3f ms (limit 1 ms)"):format(times[3]))
	end
end

return T
