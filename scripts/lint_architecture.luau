--!strict
--[[
	lint_architecture.luau
	Enforces SANTA MADNESS project-specific static invariants from AGENTS.md:
	1. Every .luau file in src/ and tests/Specs/ begins with `--!strict`
	2. Dependency boundaries:
	   - src/shared/** never references ServerScriptService, StarterPlayer, or LocalPlayer
	   - src/client/** never references ServerScriptService or DataStoreService
	3. Task hygiene: no bare `wait(`, `spawn(`, or `delay(` calls in src/
	4. Network parity: `export type RemoteName` union matches `REMOTE_NAMES` array 1-to-1
	5. Bootstrapper completeness: every Service in src/server/Services and Controller in
	   src/client/Controllers is wired in init.server.luau / init.client.luau
	6. Production safety: UnlimitedAccessConfig.Enabled must be false in committed source
]]

local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local errors: { string } = {}

local function addError(msg: string)
	table.insert(errors, msg)
end

local function collectLuauFiles(dir: string, out: { string })
	if not fs.isDir(dir) then
		return
	end
	for _, entry in ipairs(fs.readDir(dir)) do
		local fullPath = dir .. "/" .. entry
		if fs.isDir(fullPath) then
			collectLuauFiles(fullPath, out)
		elseif string.sub(entry, -5) == ".luau" then
			table.insert(out, fullPath)
		end
	end
end

local function stripCommentsAndStrings(source: string): string
	-- Strip multiline block comments --[[ ... ]] and --[=[ ... ]=]
	local cleaned = string.gsub(source, "%-%-%[=*%[.-%]=*%]", "")
	-- Strip single-line comments
	cleaned = string.gsub(cleaned, "%-%-[^\n]*", "")
	-- Strip double-quoted and single-quoted strings
	cleaned = string.gsub(cleaned, '"[^"\n]*"', '""')
	cleaned = string.gsub(cleaned, "'[^'\n]*'", "''")
	return cleaned
end

-- 1, 2, 3: Scan src/ and tests/Specs/
local srcFiles: { string } = {}
collectLuauFiles("src", srcFiles)
table.sort(srcFiles)

local specFiles: { string } = {}
collectLuauFiles("tests/Specs", specFiles)
table.sort(specFiles)

for _, path in ipairs(srcFiles) do
	local content = fs.readFile(path)
	local firstLine = string.match(content, "^[^\r\n]*") or ""
	if firstLine ~= "--!strict" then
		addError(string.format("[%s] Missing `--!strict` on line 1 (found: %s)", path, firstLine))
	end

	local codeOnly = stripCommentsAndStrings(content)

	-- Boundary checks
	if string.sub(path, 1, 11) == "src/shared/" then
		if string.find(codeOnly, "ServerScriptService", 1, true) then
			addError(string.format("[%s] Boundary violation: src/shared must not reference ServerScriptService", path))
		end
		if string.find(codeOnly, "StarterPlayer", 1, true) then
			addError(string.format("[%s] Boundary violation: src/shared must not reference StarterPlayer", path))
		end
		if string.find(codeOnly, "LocalPlayer", 1, true) then
			addError(string.format("[%s] Boundary violation: src/shared must not reference LocalPlayer", path))
		end
	elseif string.sub(path, 1, 11) == "src/client/" then
		if string.find(codeOnly, "ServerScriptService", 1, true) then
			addError(string.format("[%s] Boundary violation: src/client must not reference ServerScriptService", path))
		end
		if string.find(codeOnly, "DataStoreService", 1, true) then
			addError(string.format("[%s] Boundary violation: src/client must not reference DataStoreService", path))
		end
	end

	-- Deprecated task globals check (avoid matching task.wait / :Wait / foo_wait)
	local padded = "\n" .. codeOnly
	if string.find(padded, "[^%w_%.%:][wW]ait%s*%(") and string.find(padded, "[^%w_%.%:]wait%s*%(") then
		addError(string.format("[%s] Deprecated global `wait(` detected; use `task.wait(`", path))
	end
	if string.find(padded, "[^%w_%.%:]spawn%s*%(") then
		addError(string.format("[%s] Deprecated global `spawn(` detected; use `task.spawn(`", path))
	end
	if string.find(padded, "[^%w_%.%:]delay%s*%(") then
		addError(string.format("[%s] Deprecated global `delay(` detected; use `task.delay(`", path))
	end
end

for _, path in ipairs(specFiles) do
	local content = fs.readFile(path)
	local firstLine = string.match(content, "^[^\r\n]*") or ""
	if firstLine ~= "--!strict" then
		addError(string.format("[%s] Missing `--!strict` on line 1 (found: %s)", path, firstLine))
	end
end

-- 4: Network.luau RemoteName <-> REMOTE_NAMES parity
local networkSource = fs.readFile("src/shared/Network.luau")
local typeBlock = string.match(networkSource, "export%s+type%s+RemoteName%s*=(.-)local%s+REMOTE_NAMES")
local arrayBlock = string.match(networkSource, "local%s+REMOTE_NAMES[^=]*=%s*{(.-)}")

if not typeBlock or not arrayBlock then
	addError("[src/shared/Network.luau] Could not parse `export type RemoteName` or `REMOTE_NAMES` block")
else
	local typeSet: { [string]: number } = {}
	for name in string.gmatch(typeBlock, '"([^"]+)"') do
		typeSet[name] = (typeSet[name] or 0) + 1
		if typeSet[name] > 1 then
			addError(string.format("[Network.luau] Duplicate entry '%s' in `export type RemoteName`", name))
		end
	end

	local arraySet: { [string]: number } = {}
	for name in string.gmatch(arrayBlock, '"([^"]+)"') do
		arraySet[name] = (arraySet[name] or 0) + 1
		if arraySet[name] > 1 then
			addError(string.format("[Network.luau] Duplicate entry '%s' in `REMOTE_NAMES`", name))
		end
		if not typeSet[name] then
			addError(string.format("[Network.luau] '%s' is in `REMOTE_NAMES` but missing from `RemoteName` type", name))
		end
	end

	for name in pairs(typeSet) do
		if not arraySet[name] then
			addError(string.format("[Network.luau] '%s' is in `RemoteName` type but missing from `REMOTE_NAMES`", name))
		end
	end
end

-- 5: Bootstrapper completeness
local initServerSource = fs.readFile("src/server/init.server.luau")
for _, entry in ipairs(fs.readDir("src/server/Services")) do
	if string.sub(entry, -5) == ".luau" then
		local moduleName = string.sub(entry, 1, -6)
		if not string.find(initServerSource, '"' .. moduleName .. '"', 1, true) then
			addError(string.format("[src/server/init.server.luau] Service '%s' is not registered", moduleName))
		end
	end
end

local initClientSource = fs.readFile("src/client/init.client.luau")
for _, entry in ipairs(fs.readDir("src/client/Controllers")) do
	if string.sub(entry, -5) == ".luau" then
		local moduleName = string.sub(entry, 1, -6)
		if not string.find(initClientSource, '"' .. moduleName .. '"', 1, true) then
			addError(string.format("[src/client/init.client.luau] Controller '%s' is not registered", moduleName))
		end
	end
end

-- 6: UnlimitedAccessConfig safety check
local unlimitedSource = stripCommentsAndStrings(fs.readFile("src/server/Config/UnlimitedAccessConfig.luau"))
if not string.find(unlimitedSource, "UnlimitedAccessConfig%.Enabled%s*=%s*false") then
	addError("[UnlimitedAccessConfig.luau] `UnlimitedAccessConfig.Enabled` must be `false` in committed code")
end

if #errors > 0 then
	stdio.ewrite(string.format("\n❌ Architecture lint failed with %d error(s):\n", #errors))
	for _, err in ipairs(errors) do
		stdio.ewrite("  • " .. err .. "\n")
	end
	process.exit(1)
end

print(string.format("✅ Architecture lint passed (%d src files, %d spec files checked).", #srcFiles, #specFiles))
