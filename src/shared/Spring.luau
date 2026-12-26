--!strict
--[[
	Spring.luau
	Lightweight damped harmonic oscillator for procedural FPS viewmodel
	sway, walk bob, recoil kick, and tactical lean.
]]

export type Spring = {
	Target: Vector3,
	Position: Vector3,
	Velocity: Vector3,
	Mass: number,
	Force: number,
	Damping: number,
	Speed: number,
	Shove: (self: Spring, force: Vector3) -> (),
	Update: (self: Spring, dt: number) -> Vector3,
}

local Spring = {}
Spring.__index = Spring

local ITERATIONS = 8

function Spring.new(mass: number?, force: number?, damping: number?, speed: number?): Spring
	local self = setmetatable({
		Target = Vector3.zero,
		Position = Vector3.zero,
		Velocity = Vector3.zero,
		Mass = mass or 5,
		Force = force or 50,
		Damping = damping or 4,
		Speed = speed or 4,
	}, Spring)
	return (self :: any) :: Spring
end

function Spring.Shove(self: Spring, force: Vector3): ()
	local x = if force.X ~= force.X or math.abs(force.X) == math.huge then 0 else force.X
	local y = if force.Y ~= force.Y or math.abs(force.Y) == math.huge then 0 else force.Y
	local z = if force.Z ~= force.Z or math.abs(force.Z) == math.huge then 0 else force.Z
	self.Velocity += Vector3.new(x, y, z)
end

function Spring.Update(self: Spring, dt: number): Vector3
	local scaledDt = math.min(dt, 0.1) * self.Speed / ITERATIONS
	for _ = 1, ITERATIONS do
		local force = (self.Target - self.Position) * self.Force
		local acceleration = (force / self.Mass) - (self.Velocity * self.Damping)
		self.Velocity += acceleration * scaledDt
		self.Position += self.Velocity * scaledDt
	end
	return self.Position
end

return Spring
