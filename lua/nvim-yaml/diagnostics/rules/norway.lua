-- Plain values that YAML 1.1 reads as booleans (the "Norway problem": `country: no`).
local util = require("nvim-yaml.diagnostics.util")
local M = { severity = "warn", yamlls = false }

local WORDS = {}
for _, w in ipairs({ "y", "Y", "yes", "Yes", "YES", "on", "On", "ON" }) do
	WORDS[w] = "true"
end
for _, w in ipairs({ "n", "N", "no", "No", "NO", "off", "Off", "OFF" }) do
	WORDS[w] = "false"
end

function M.check(ctx)
	local out = {}
	for node, text in util.plain_values(ctx) do
		local b = WORDS[text]
		if b then
			out[#out + 1] = util.at_node(
				node,
				("`%s` is the boolean %s in YAML 1.1 (and to many tools); quote it if you mean the text"):format(
					text,
					b
				),
				ctx.lines
			)
		end
	end
	return out
end

return M
