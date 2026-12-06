--!strict
--[[
	StudioTestRunner.server.luau
	Executes all `TestService.SantaMadnessTests.Specs` inside Roblox Studio when running
	`santa-madness-test.rbxlx` (`rojo build test.project.json -o "santa-madness-test.rbxlx"`).
]]

local TestService = game:GetService("TestService")

local TestsRoot = TestService:WaitForChild("SantaMadnessTests")
local Framework = TestsRoot:WaitForChild("Framework")
local SpecsFolder = TestsRoot:WaitForChild("Specs")

local SpecRunner = require(Framework:WaitForChild("SpecRunner"))

local specModules: { { Name: string, Register: SpecRunner.SpecModule } } = {}

local function collectSpecs(folder: Instance, prefix: string)
	local children = folder:GetChildren()
	table.sort(children, function(a: Instance, b: Instance): boolean
		return a.Name < b.Name
	end)
	for _, child in ipairs(children) do
		if child:IsA("Folder") then
			local nextPrefix = if prefix ~= "" then (prefix .. "/" .. child.Name) else child.Name
			collectSpecs(child, nextPrefix)
		elseif child:IsA("ModuleScript") and string.sub(child.Name, -5) == ".spec" then
			local displayName = if prefix ~= "" then (prefix .. "/" .. child.Name) else child.Name
			local registerFn = require(child) :: any
			table.insert(specModules, {
				Name = displayName,
				Register = registerFn,
			})
		end
	end
end

collectSpecs(SpecsFolder, "")

TestService:Message(string.format("[SANTA MADNESS] Running %d Studio spec files...", #specModules))

local summary = SpecRunner.RunModules(specModules, nil, function(line: string)
	print(line)
end)

for _, fail in ipairs(summary.Failures) do
	TestService:Error(string.format("[FAIL] %s\n%s", fail.FullName, fail.ErrorMessage))
end

TestService:Message(
	string.format(
		"[SANTA MADNESS] Studio Test Summary: %d passed, %d failed, %d skipped (%.3fs)",
		summary.Passed,
		summary.Failed,
		summary.Skipped,
		summary.DurationSeconds
	)
)
