--!strict
--[[
	SpecRunner.luau
	Zero-dependency BDD test runner (`describe`, `it`, `beforeEach`, `afterEach`)
	compatible with both Lune CLI and Roblox Studio TestService.
]]

local Expect = require(script.Parent:WaitForChild("Expect"))

export type TestCase = {
	Name: string,
	Fn: () -> (),
}

export type SuiteNode = {
	Name: string,
	Parent: SuiteNode?,
	BeforeEach: { () -> () },
	AfterEach: { () -> () },
	Tests: { TestCase },
	Children: { SuiteNode },
}

export type FailureRecord = {
	FullName: string,
	ErrorMessage: string,
}

export type RunSummary = {
	Passed: number,
	Failed: number,
	Skipped: number,
	DurationSeconds: number,
	Failures: { FailureRecord },
}

export type SpecContext = {
	describe: (name: string, body: () -> ()) -> (),
	it: (name: string, fn: () -> ()) -> (),
	beforeEach: (fn: () -> ()) -> (),
	afterEach: (fn: () -> ()) -> (),
	expect: typeof(Expect.expect),
}

export type SpecModule = (ctx: SpecContext) -> ()

local SpecRunner = {}

local function createSuiteNode(name: string, parent: SuiteNode?): SuiteNode
	return {
		Name = name,
		Parent = parent,
		BeforeEach = {},
		AfterEach = {},
		Tests = {},
		Children = {},
	}
end

local function collectHooks(suite: SuiteNode): ({ () -> () }, { () -> () })
	local chain: { SuiteNode } = {}
	local curr: SuiteNode? = suite
	while curr do
		table.insert(chain, 1, curr)
		curr = curr.Parent
	end

	local befores: { () -> () } = {}
	local afters: { () -> () } = {}
	for _, node in ipairs(chain) do
		for _, fn in ipairs(node.BeforeEach) do
			table.insert(befores, fn)
		end
	end
	for i = #chain, 1, -1 do
		local node = chain[i]
		for _, fn in ipairs(node.AfterEach) do
			table.insert(afters, fn)
		end
	end
	return befores, afters
end

local function buildSuitePath(suite: SuiteNode): string
	local names: { string } = {}
	local curr: SuiteNode? = suite
	while curr do
		if curr.Name ~= "" then
			table.insert(names, 1, curr.Name)
		end
		curr = curr.Parent
	end
	return table.concat(names, " > ")
end

function SpecRunner.RunModules(
	modules: { { Name: string, Register: SpecModule } },
	filterSubstring: string?,
	onLog: ((line: string) -> ())?
): RunSummary
	local rootSuite = createSuiteNode("", nil)
	local activeSuite = rootSuite

	local ctx: SpecContext = {
		describe = function(name: string, body: () -> ())
			local child = createSuiteNode(name, activeSuite)
			table.insert(activeSuite.Children, child)
			local prev = activeSuite
			activeSuite = child
			body()
			activeSuite = prev
		end,
		it = function(name: string, fn: () -> ())
			table.insert(activeSuite.Tests, {
				Name = name,
				Fn = fn,
			})
		end,
		beforeEach = function(fn: () -> ())
			table.insert(activeSuite.BeforeEach, fn)
		end,
		afterEach = function(fn: () -> ())
			table.insert(activeSuite.AfterEach, fn)
		end,
		expect = Expect.expect,
	}

	for _, entry in ipairs(modules) do
		local fileSuite = createSuiteNode(entry.Name, rootSuite)
		table.insert(rootSuite.Children, fileSuite)
		activeSuite = fileSuite
		entry.Register(ctx)
		activeSuite = rootSuite
	end

	local summary: RunSummary = {
		Passed = 0,
		Failed = 0,
		Skipped = 0,
		DurationSeconds = 0,
		Failures = {},
	}

	local startClock = os.clock()

	local function executeSuite(suite: SuiteNode)
		local prefix = buildSuitePath(suite)
		local befores, afters = collectHooks(suite)

		for _, test in ipairs(suite.Tests) do
			local fullName = if prefix ~= "" then (prefix .. " > " .. test.Name) else test.Name
			if filterSubstring and filterSubstring ~= "" and not string.find(fullName, filterSubstring, 1, true) then
				summary.Skipped += 1
				continue
			end

			local testOk = true
			local errMsg = ""

			local function traceErr(e: any): string
				return debug.traceback(tostring(e))
			end

			for _, beforeFn in ipairs(befores) do
				local ok: boolean, err: any = xpcall(beforeFn, traceErr)
				if not ok then
					testOk = false
					errMsg = "[beforeEach] " .. tostring(err)
					break
				end
			end

			if testOk then
				local ok: boolean, err: any = xpcall(test.Fn, traceErr)
				if not ok then
					testOk = false
					errMsg = tostring(err)
				end
			end

			for _, afterFn in ipairs(afters) do
				local ok: boolean, err: any = xpcall(afterFn, traceErr)
				if not ok and testOk then
					testOk = false
					errMsg = "[afterEach] " .. tostring(err)
				end
			end

			if testOk then
				summary.Passed += 1
				if onLog then
					onLog("  ✓ " .. fullName)
				end
			else
				summary.Failed += 1
				table.insert(summary.Failures, {
					FullName = fullName,
					ErrorMessage = errMsg,
				})
				if onLog then
					onLog("  ✗ " .. fullName)
				end
			end
		end

		for _, child in ipairs(suite.Children) do
			executeSuite(child)
		end
	end

	executeSuite(rootSuite)
	summary.DurationSeconds = os.clock() - startClock
	return summary
end

return SpecRunner
