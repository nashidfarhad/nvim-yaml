-- The same key twice in one mapping.
local ts = require("nvim-yaml.ts")
local M = { severity = "error", yamlls = true }

function M.check(ctx)
	local out = {}
	for _, kind in ipairs({ "block_mapping", "flow_mapping" }) do
		for _, map in ipairs(ctx.nodes[kind]) do
			local seen = {}
			for child in map:iter_children() do
				local knode = ts.PAIRS[child:type()] and child:field("key")[1]
				local key
				if knode then
					local c = knode:named_child(0)
					if c and c:type() == "plain_scalar" and knode:named_child_count() == 1 then
						key = ctx.text(c) -- fast path for the common case
					else
						key = ts.key_text(child, ctx.buf)
					end
				end
				if knode and key ~= "<<" then
					local first = seen[key]
					if first then
						out[#out + 1] = require("nvim-yaml.diagnostics.util").at_node(
							knode,
							("Duplicate key `%s` (first on line %d)"):format(key, first + 1),
							ctx.lines
						)
					else
						seen[key] = knode:start()
					end
				end
			end
		end
	end
	return out
end

return M
