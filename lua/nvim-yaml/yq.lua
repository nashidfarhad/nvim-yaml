---@mod nvim-yaml.yq The single place that talks to `yq` (mikefarah/yq v4)
---
--- Rules (see PLAN.md): only commands listed in `M.commands` use yq; nothing automatic calls it;
--- a missing or wrong yq gives one clear message; calls are async with a timeout.

local M = {}

M.url = "https://github.com/mikefarah/yq"

---Commands that need yq (listed by :checkhealth).
---@type string[]
M.commands = { ":YamlQuery", ":YamlResolved", ":YamlToJson!" }

---@class NvimYamlYqInfo
---@field available boolean usable mikefarah yq v4+
---@field kind "mikefarah"|"python"|"unknown"|"missing"
---@field version string?
---@field cmd string
---@field output string? raw `--version` output

---@type NvimYamlYqInfo?
local detected

---@return string
function M.install_hint()
	if vim.fn.has("mac") == 1 then
		return "brew install yq"
	end
	return "see " .. M.url .. "#install"
end

---Detect yq (cached). Runs `yq --version` once.
---@param force? boolean re-detect
---@return NvimYamlYqInfo
function M.detect(force)
	local cmd = require("nvim-yaml.config").get().yq.cmd
	if detected and not force and detected.cmd == cmd then
		return detected
	end
	local info = { available = false, kind = "missing", cmd = cmd }
	if vim.fn.executable(cmd) == 1 then
		local ok, res = pcall(function()
			return vim.system({ cmd, "--version" }, { text = true }):wait(2000)
		end)
		local out = ok and res and ((res.stdout or "") .. (res.stderr or "")) or ""
		info.output = vim.trim(out)
		local version = out:match("v?(%d+%.%d+%.%d+)")
		info.version = version
		if out:find("mikefarah", 1, true) then
			info.kind = "mikefarah"
			local major = tonumber(version and version:match("^(%d+)") or "0")
			info.available = major >= 4
		elseif out:match("^yq %d") then
			info.kind = "python"
		else
			info.kind = "unknown"
		end
	end
	detected = info
	return info
end

---Message shown when `feature` can't run.
---@param feature string e.g. ":YamlQuery"
---@param info NvimYamlYqInfo
---@return string
function M.missing_message(feature, info)
	if info.kind == "python" then
		return ("nvim-yaml: %s needs mikefarah's yq v4 (%s), but `%s` is the Python yq, a different tool. Install: %s"):format(
			feature,
			M.url,
			info.cmd,
			M.install_hint()
		)
	elseif info.kind == "mikefarah" then
		return ("nvim-yaml: %s needs yq v4 or later (%s); found %s. Install: %s"):format(
			feature,
			M.url,
			info.version or "an older version",
			M.install_hint()
		)
	elseif info.kind == "unknown" then
		return ("nvim-yaml: %s needs yq v4 (%s); `%s --version` didn't look like it. Install: %s"):format(
			feature,
			M.url,
			info.cmd,
			M.install_hint()
		)
	end
	return ("nvim-yaml: %s needs yq v4 (%s). Install: %s"):format(feature, M.url, M.install_hint())
end

---Check that yq can be used for `feature`; shows the error and returns false if not.
---@param feature string
---@return boolean
function M.require(feature)
	local info = M.detect()
	if info.available then
		return true
	end
	vim.notify(M.missing_message(feature, info), vim.log.levels.ERROR)
	return false
end

---Run yq asynchronously. `on_done(ok, stdout_or_error)` is called on the main loop.
---@param feature string used in error messages
---@param args string[]
---@param input? string stdin
---@param on_done fun(ok: boolean, out: string)
function M.run(feature, args, input, on_done)
	if not M.require(feature) then
		return
	end
	local c = require("nvim-yaml.config").get().yq
	local cmd = { c.cmd }
	vim.list_extend(cmd, args)
	vim.system(cmd, { stdin = input, text = true, timeout = c.timeout_ms }, function(res)
		vim.schedule(function()
			if res.code == 0 then
				on_done(true, res.stdout or "")
			elseif res.code == 124 then -- vim.system sets 124 on timeout
				on_done(false, ("nvim-yaml: %s: yq timed out after %d ms"):format(feature, c.timeout_ms))
			else
				on_done(false, ("nvim-yaml: %s: yq failed: %s"):format(feature, vim.trim(res.stderr or "")))
			end
		end)
	end)
end

return M
