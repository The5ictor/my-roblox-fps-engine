--!strict
--[[
	ServerRegistry.luau
	Lightweight race-free service registry allowing modular .server.luau
	scripts to expose and consume typed server APIs cleanly.
]]

local services: { [string]: any } = {}
local waiters: { [string]: { thread } } = {}

local ServerRegistry = {}

function ServerRegistry.Register(name: string, api: any): ()
	services[name] = api
	local list = waiters[name]
	if list then
		waiters[name] = nil
		for _, co in ipairs(list) do
			task.spawn(co, api)
		end
	end
end

function ServerRegistry.Get(name: string): any
	return services[name]
end

function ServerRegistry.WaitFor(name: string): any
	local existing = services[name]
	if existing ~= nil then
		return existing
	end
	local list = waiters[name]
	if not list then
		list = {}
		waiters[name] = list
	end
	table.insert(list, coroutine.running())
	return coroutine.yield()
end

return ServerRegistry
