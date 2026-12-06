--!strict
--[[
	VirtualClock.luau
	Deterministic virtual clock & coroutine task scheduler for headless Lune tests.
	Allows instant, non-flaky stepping of `task.delay`, `task.wait`, `task.defer`,
	`task.spawn`, `task.cancel`, and `os.clock()` across multi-minute cooldowns and timers.
]]

local VirtualClock = {}
VirtualClock.__index = VirtualClock

type ScheduledEntry = {
	Id: number,
	WakeTime: number,
	Thread: thread,
	Args: { any },
	ArgCount: number,
	Cancelled: boolean,
}

export type VirtualClockInstance = typeof(setmetatable(
	{} :: {
		_now: number,
		_nextId: number,
		_queue: { ScheduledEntry },
		_deferred: { ScheduledEntry },
		_cancelledThreads: { [thread]: boolean },
		_stepListeners: { (dt: number) -> () },
	},
	VirtualClock
))

function VirtualClock.new(initialClock: number?): VirtualClockInstance
	return setmetatable({
		_now = initialClock or 100.0,
		_nextId = 1,
		_queue = {},
		_deferred = {},
		_cancelledThreads = {},
		_stepListeners = {},
	}, VirtualClock)
end

function VirtualClock.Now(self: VirtualClockInstance): number
	return self._now
end

function VirtualClock.Reset(self: VirtualClockInstance, initialClock: number?)
	self._now = initialClock or 100.0
	self._nextId = 1
	table.clear(self._queue)
	table.clear(self._deferred)
	table.clear(self._cancelledThreads)
	table.clear(self._stepListeners)
end

function VirtualClock.OnStep(self: VirtualClockInstance, listener: (dt: number) -> ())
	table.insert(self._stepListeners, listener)
end

local function resumeThread(entry: ScheduledEntry)
	if entry.Cancelled or coroutine.status(entry.Thread) ~= "suspended" then
		return
	end
	local ok, err = coroutine.resume(entry.Thread, table.unpack(entry.Args, 1, entry.ArgCount))
	if not ok then
		error(string.format("[VirtualClock] Unhandled coroutine error: %s", tostring(err)), 0)
	end
end

function VirtualClock.FlushDeferred(self: VirtualClockInstance)
	local safety = 0
	while #self._deferred > 0 do
		safety += 1
		if safety > 5000 then
			error("[VirtualClock] Infinite task.defer loop detected")
		end
		local batch = table.clone(self._deferred)
		table.clear(self._deferred)
		for _, entry in ipairs(batch) do
			if not entry.Cancelled and not self._cancelledThreads[entry.Thread] then
				resumeThread(entry)
			end
		end
	end
end

function VirtualClock.Advance(self: VirtualClockInstance, deltaSeconds: number)
	if deltaSeconds < 0 then
		return
	end
	self:FlushDeferred()

	local targetTime = self._now + deltaSeconds
	while true do
		-- Find earliest non-cancelled scheduled entry <= targetTime
		local bestIdx: number? = nil
		local bestEntry: ScheduledEntry? = nil
		for i, entry in ipairs(self._queue) do
			if not entry.Cancelled and not self._cancelledThreads[entry.Thread] then
				if entry.WakeTime <= targetTime then
					if not bestEntry or entry.WakeTime < bestEntry.WakeTime or (entry.WakeTime == bestEntry.WakeTime and entry.Id < bestEntry.Id) then
						bestIdx = i
						bestEntry = entry
					end
				end
			end
		end

		if not bestIdx or not bestEntry then
			break
		end

		table.remove(self._queue, bestIdx)
		local dt = math.max(0, bestEntry.WakeTime - self._now)
		self._now = bestEntry.WakeTime
		if dt > 0 then
			for _, listener in ipairs(self._stepListeners) do
				listener(dt)
			end
		end

		resumeThread(bestEntry)
		self:FlushDeferred()
	end

	local remainingDt = math.max(0, targetTime - self._now)
	self._now = targetTime
	if remainingDt > 0 then
		for _, listener in ipairs(self._stepListeners) do
			listener(remainingDt)
		end
	end
	self:FlushDeferred()
end

function VirtualClock.CreateTaskLibrary(self: VirtualClockInstance)
	local taskLib = {}

	function taskLib.spawn(fnOrThread: ((...any) -> ...any) | thread, ...: any): thread
		local th: thread
		if type(fnOrThread) == "thread" then
			th = fnOrThread
		else
			th = coroutine.create(fnOrThread)
		end
		self._cancelledThreads[th] = nil
		local ok, err = coroutine.resume(th, ...)
		if not ok then
			error(string.format("[task.spawn] %s", tostring(err)), 2)
		end
		return th
	end

	function taskLib.defer(fnOrThread: ((...any) -> ...any) | thread, ...: any): thread
		local th: thread
		if type(fnOrThread) == "thread" then
			th = fnOrThread
		else
			th = coroutine.create(fnOrThread)
		end
		self._cancelledThreads[th] = nil
		local id = self._nextId
		self._nextId += 1
		table.insert(self._deferred, {
			Id = id,
			WakeTime = self._now,
			Thread = th,
			Args = table.pack(...),
			ArgCount = select("#", ...),
			Cancelled = false,
		})
		return th
	end

	function taskLib.delay(duration: number?, fnOrThread: ((...any) -> ...any) | thread, ...: any): thread
		local th: thread
		if type(fnOrThread) == "thread" then
			th = fnOrThread
		else
			th = coroutine.create(fnOrThread)
		end
		self._cancelledThreads[th] = nil
		local waitTime = math.max(0, duration or 0)
		local id = self._nextId
		self._nextId += 1
		table.insert(self._queue, {
			Id = id,
			WakeTime = self._now + waitTime,
			Thread = th,
			Args = table.pack(...),
			ArgCount = select("#", ...),
			Cancelled = false,
		})
		return th
	end

	function taskLib.wait(duration: number?): number
		local running = coroutine.running()
		if not running then
			local d = math.max(0.015, duration or 0.015)
			self:Advance(d)
			return d
		end
		local waitTime = math.max(0.001, duration or 0.015)
		local start = self._now
		local id = self._nextId
		self._nextId += 1
		table.insert(self._queue, {
			Id = id,
			WakeTime = start + waitTime,
			Thread = running,
			Args = { waitTime },
			ArgCount = 1,
			Cancelled = false,
		})
		coroutine.yield()
		return self._now - start
	end

	function taskLib.cancel(th: thread)
		self._cancelledThreads[th] = true
		for _, entry in ipairs(self._queue) do
			if entry.Thread == th then
				entry.Cancelled = true
			end
		end
		for _, entry in ipairs(self._deferred) do
			if entry.Thread == th then
				entry.Cancelled = true
			end
		end
		if coroutine.running() ~= th and coroutine.status(th) == "suspended" then
			pcall(coroutine.close, th)
		end
	end

	return taskLib
end

return VirtualClock
