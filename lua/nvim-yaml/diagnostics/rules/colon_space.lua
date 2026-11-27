-- `- image:nginx`: a list item that's one string but looks like a key missing its space.
local util = require("nvim-yaml.diagnostics.util")
local M = { severity = "warn", yamlls = false }

function M.check(ctx)
	local out = {}
	for node, text, in_item in util.plain_values(ctx) do
		local key = text:match("^([%a_][%w_%-]*):[^%s/:\\]")
		if in_item and key and not text:find("%s") then
			out[#out + 1] = util.at_node(
				node,
				("`%s` is one string; add a space after `%s:` if it's meant to be a key"):format(text, key),
				ctx.lines
			)
		end
	end
	return out
end

return M
