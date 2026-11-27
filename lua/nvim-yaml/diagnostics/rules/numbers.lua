-- Plain values that become numbers in a way that's easy to miss.
local util = require("nvim-yaml.diagnostics.util")
local M = { severity = "warn", yamlls = false }

local function message(text)
	if text:match("^[-+]?%d+%.%d*0$") then
		local n = tonumber(text)
		return ("`%s` is the number %s; quote it if it's a version or needs its zeros"):format(
			text,
			n and tostring(n) or "?"
		)
	end
	if text:match("^0%d+$") then
		local octal = tonumber(text:sub(2), 8)
		if octal then
			return ("`%s` is octal (%d) in YAML 1.1 and %d in YAML 1.2; write `0o%s` or quote it"):format(
				text,
				octal,
				tonumber(text, 10),
				text:sub(2)
			)
		end
		return ("`%s` has a leading zero, which some tools drop; quote it if it's an ID or code"):format(text)
	end
	if text:match("^[-+]?%d+[eE][-+]?%d+$") then
		return ("`%s` is the number %s in YAML 1.2 (and text in 1.1); quote it if it's text"):format(
			text,
			tostring(tonumber(text))
		)
	end
	local h, m = text:match("^(%d+):([0-5]%d)$")
	if h then
		return ("`%s` is the number %d in YAML 1.1 (base 60); quote it if it's a time"):format(
			text,
			tonumber(h) * 60 + tonumber(m)
		)
	end
	return nil
end

function M.check(ctx)
	local out = {}
	for node, text in util.plain_values(ctx) do
		local msg = message(text)
		if msg then
			out[#out + 1] = util.at_node(node, msg, ctx.lines)
		end
	end
	return out
end

return M
