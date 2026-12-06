--!strict
--[[
	Expect.luau
	Lightweight, zero-dependency, strictly typed assertion library for SANTA MADNESS tests.
	Runs identically in Lune CLI and Roblox Studio.
]]

local Expect = {}

export type Matcher = {
	toBe: (expected: any) -> (),
	neverToBe: (unexpected: any) -> (),
	toEqual: (expected: any) -> (),
	toBeCloseTo: (expected: number, tolerance: number?) -> (),
	toBeGreaterThan: (bound: number) -> (),
	toBeGreaterThanOrEqual: (bound: number) -> (),
	toBeLessThan: (bound: number) -> (),
	toBeLessThanOrEqual: (bound: number) -> (),
	toBeTruthy: () -> (),
	toBeFalsy: () -> (),
	toBeNil: () -> (),
	toBeDefined: () -> (),
	toContain: (item: any) -> (),
	toMatch: (pattern: string) -> (),
	toThrow: (expectedSubstring: string?) -> (),
}

local function formatValue(val: any, depth: number?): string
	local d = depth or 0
	local t = typeof(val)
	if t == "string" then
		return string.format("%q", val)
	elseif t == "nil" or t == "number" or t == "boolean" then
		return tostring(val)
	elseif t == "table" then
		if d >= 3 then
			return "{...}"
		end
		local parts: { string } = {}
		local count = 0
		for k, v in pairs(val) do
			count += 1
			if count > 10 then
				table.insert(parts, "...")
				break
			end
			table.insert(parts, string.format("[%s]=%s", formatValue(k, d + 1), formatValue(v, d + 1)))
		end
		return "{" .. table.concat(parts, ", ") .. "}"
	end
	return string.format("<%s: %s>", t, tostring(val))
end

local function deepEqual(a: any, b: any, visited: { [any]: { [any]: boolean } }?): boolean
	if a == b then
		return true
	end
	if typeof(a) ~= "table" or typeof(b) ~= "table" then
		return false
	end

	local seen: { [any]: { [any]: boolean } } = visited or {}
	if seen[a] and seen[a][b] then
		return true
	end
	if not seen[a] then
		seen[a] = {}
	end
	seen[a][b] = true

	for k, va in pairs(a) do
		if not deepEqual(va, b[k], seen) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

function Expect.expect(actual: any): Matcher
	return {
		toBe = function(expected: any)
			if actual ~= expected then
				error(
					string.format("Expected %s to be %s", formatValue(actual), formatValue(expected)),
					2
				)
			end
		end,

		neverToBe = function(unexpected: any)
			if actual == unexpected then
				error(
					string.format("Expected %s NOT to be %s", formatValue(actual), formatValue(unexpected)),
					2
				)
			end
		end,

		toEqual = function(expected: any)
			if not deepEqual(actual, expected, nil) then
				error(
					string.format("Expected %s to deeply equal %s", formatValue(actual), formatValue(expected)),
					2
				)
			end
		end,

		toBeCloseTo = function(expected: number, tolerance: number?)
			if type(actual) ~= "number" then
				error(string.format("Expected a number, got %s", formatValue(actual)), 2)
			end
			local eps = tolerance or 1e-4
			if math.abs(actual - expected) > eps then
				error(
					string.format("Expected %.6f to be within %.6f of %.6f", actual, eps, expected),
					2
				)
			end
		end,

		toBeGreaterThan = function(bound: number)
			if type(actual) ~= "number" or not (actual > bound) then
				error(string.format("Expected %s > %s", formatValue(actual), tostring(bound)), 2)
			end
		end,

		toBeGreaterThanOrEqual = function(bound: number)
			if type(actual) ~= "number" or not (actual >= bound) then
				error(string.format("Expected %s >= %s", formatValue(actual), tostring(bound)), 2)
			end
		end,

		toBeLessThan = function(bound: number)
			if type(actual) ~= "number" or not (actual < bound) then
				error(string.format("Expected %s < %s", formatValue(actual), tostring(bound)), 2)
			end
		end,

		toBeLessThanOrEqual = function(bound: number)
			if type(actual) ~= "number" or not (actual <= bound) then
				error(string.format("Expected %s <= %s", formatValue(actual), tostring(bound)), 2)
			end
		end,

		toBeTruthy = function()
			if not actual then
				error(string.format("Expected %s to be truthy", formatValue(actual)), 2)
			end
		end,

		toBeFalsy = function()
			if actual then
				error(string.format("Expected %s to be falsy", formatValue(actual)), 2)
			end
		end,

		toBeNil = function()
			if actual ~= nil then
				error(string.format("Expected nil, got %s", formatValue(actual)), 2)
			end
		end,

		toBeDefined = function()
			if actual == nil then
				error("Expected value to be non-nil", 2)
			end
		end,

		toContain = function(item: any)
			if type(actual) == "string" and type(item) == "string" then
				if not string.find(actual, item, 1, true) then
					error(string.format("Expected string %s to contain %s", formatValue(actual), formatValue(item)), 2)
				end
				return
			end
			if type(actual) == "table" then
				for _, v in pairs(actual) do
					if deepEqual(v, item, nil) then
						return
					end
				end
				error(string.format("Expected table %s to contain %s", formatValue(actual), formatValue(item)), 2)
			end
			error(string.format("toContain requires string or table, got %s", formatValue(actual)), 2)
		end,

		toMatch = function(pattern: string)
			if type(actual) ~= "string" then
				error(string.format("Expected string for toMatch, got %s", formatValue(actual)), 2)
			end
			if not string.find(actual, pattern) then
				error(string.format("Expected %s to match pattern %q", formatValue(actual), pattern), 2)
			end
		end,

		toThrow = function(expectedSubstring: string?)
			if type(actual) ~= "function" then
				error("expect(...).toThrow requires a function", 2)
			end
			local ok, err = pcall(actual)
			if ok then
				error("Expected function to throw an error, but it succeeded", 2)
			end
			if expectedSubstring and not string.find(tostring(err), expectedSubstring, 1, true) then
				error(
					string.format(
						"Expected error %q to contain %q",
						tostring(err),
						expectedSubstring
					),
					2
				)
			end
		end,
	}
end

return Expect
