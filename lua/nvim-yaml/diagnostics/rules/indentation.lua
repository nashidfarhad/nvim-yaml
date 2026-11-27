-- Nested blocks indented by a different step than the rest of the file.
local M = { severity = "warn", yamlls = false }

---Indent step of each block collection under a key: { node, step, kind }.
local function steps(ctx)
	local out = {}
	for _, kind in ipairs({ "block_mapping", "block_sequence" }) do
		for _, coll in ipairs(ctx.nodes[kind]) do
			local holder = coll:parent()
			local pair = holder and holder:parent()
			if pair and pair:type() == "block_mapping_pair" then
				local pr, pc = pair:start()
				local cr, cc = coll:start()
				if cr > pr then
					out[#out + 1] = { node = coll, step = cc - pc, kind = kind }
				end
			end
		end
	end
	return out
end

function M.check(ctx)
	local all = steps(ctx)
	-- The file's step: the most common step of mappings under keys (ties: the smaller one).
	local counts = {}
	for _, s in ipairs(all) do
		if s.kind == "block_mapping" and s.step > 0 then
			counts[s.step] = (counts[s.step] or 0) + 1
		end
	end
	local step, best = nil, 0
	for k, n in pairs(counts) do
		if n > best or (n == best and k < step) then
			step, best = k, n
		end
	end
	if not step then
		return {}
	end
	local out = {}
	for _, s in ipairs(all) do
		local ok = s.step == step or (s.kind == "block_sequence" and s.step == 0)
		if not ok then
			local r, c = s.node:start()
			out[#out + 1] = {
				row = r,
				col = c,
				message = ("Indented by %d; the rest of the file uses %d"):format(s.step, step),
			}
		end
	end
	return out
end

return M
