-- core/maint/mason-upgrade.lua — upgrade the tools Mason already installed.
--
-- Run by dotfiles-maint.sh in a headless nvim, after its :MasonUpdate has refreshed the
-- catalogue. :MasonUpdate only refreshes the catalogue; Mason has no command that upgrades.
--
-- Only what is INSTALLED is touched, one at a time, because a small VM cannot build two
-- servers at once. A failed upgrade leaves the old version in place: Mason builds in a
-- staging folder and swaps at the end. Exits non-zero (:cq) if anything failed, because
-- `nvim --headless` otherwise exits 0 whatever happened.
local failed, upgraded, current = {}, 0, 0

local function say(msg)
	io.stdout:write(msg .. "\n")
end

-- Mason's errors are sometimes tables.
local function text(e)
	return type(e) == "string" and e or vim.inspect(e)
end

local ok, err = pcall(function()
	-- require() goes through lazy.nvim's shim, which loads the plugin and runs its setup.
	require("mason")
	local registry = require("mason-registry")
	local fresh, why = registry.refresh()
	if not fresh then
		error("could not refresh the catalogue: " .. text(why), 0)
	end
	local names = registry.get_installed_package_names()
	table.sort(names)
	local limit = (tonumber(vim.env.MAINT_MASON_TOOL_TIMEOUT) or 600) * 1000

	for _, name in ipairs(names) do
		local found, pkg = pcall(registry.get_package, name)
		if not found then
			say(name .. ": no longer in Mason's catalogue, left as it is")
		else
			local have, want = pkg:get_installed_version(), pkg:get_latest_version()
			if have == want then
				current = current + 1
			else
				local done, success, reason = false, false, nil
				local started, why = pcall(function()
					pkg:install({}, function(s, r)
						done, success, reason = true, s, r
					end)
				end)
				if not started then
					done, reason = true, why
				end
				local finished = vim.wait(limit, function()
					return done
				end, 100)
				if not finished then
					reason = "timed out"
				end
				if success then
					upgraded = upgraded + 1
					say(("%s: %s -> %s"):format(name, have or "unknown", want))
				else
					failed[#failed + 1] = name
					say(("%s: upgrade to %s FAILED, still on %s: %s"):format(name, want, have or "unknown", text(reason)))
				end
				-- It is still building, and starting the next would run two at once.
				if not finished then
					say("mason: stopping here, the rest wait for the next run")
					break
				end
			end
		end
	end
end)

if not ok then
	failed[#failed + 1] = "mason"
	say("mason: " .. tostring(err))
end
say(("mason: %d upgraded, %d already current, %d failed"):format(upgraded, current, #failed))
vim.cmd(#failed > 0 and "cq" or "qa!")
