--!strict
--[[
	FPSController.client.luau
	First-person tactical weapon & camera controller:
	- First-person camera lock while alive & active
	- Procedural spring-based sway, walk bob, and recoil kick
	- Smooth Right-Click ADS aligning camera to viewmodel AimPart + FOV zoom
	- R to reload, V to cycle fire modes (Semi / Burst / Auto), 1/2 to switch Primary/Secondary
	- Q / E tactical lean
	- Client-side muzzle flash & fading tracer visuals
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local localPlayer = Players.LocalPlayer
local camera = Workspace.CurrentCamera

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local WeaponsConfig = require(Configs:WaitForChild("WeaponsConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Spring = require(Shared:WaitForChild("Spring"))
local ViewmodelBuilder = require(script.Parent:WaitForChild("ViewmodelBuilder"))

local fireWeaponEvent = Remotes.GetEvent("FireWeapon")
local reloadWeaponEvent = Remotes.GetEvent("ReloadWeapon")
local equipWeaponEvent = Remotes.GetEvent("EquipWeapon")
local weaponFiredFXEvent = Remotes.GetEvent("WeaponFiredFX")
local ammoUpdateEvent = Remotes.GetEvent("AmmoUpdate")

local DEFAULT_FOV = 70
local HIP_OFFSET = CFrame.new(0.65, -0.58, -1.35)
local LEAN_ANGLE_RAD = math.rad(13)
local LEAN_OFFSET_X = 1.15

-- Weapon & combat state synced from server
local combatEnabled = false
local primaryId = "BullsB4"
local secondaryId = "B22Gen5"
local primaryAmmo = 30
local secondaryAmmo = 15
local activeSlot: WeaponsConfig.WeaponSlot = "Primary"
local isReloading = false

local fireModeIndex = 1
local isADS = false
local isTriggerHeld = false
local isBursting = false
local lastFireTime = 0
local leanInput = 0 -- -1 left, 0 center, +1 right
local currentLean = 0
local adsAlpha = 0
local reloadAlpha = 0
local walkTime = 0

-- Procedural springs
local swaySpring = Spring.new(4, 65, 6, 4)
local bobSpring = Spring.new(5, 55, 6, 4)
local recoilSpring = Spring.new(3, 95, 7, 5)
local cameraRecoilSpring = Spring.new(4, 80, 7, 4)

local currentViewmodel: ViewmodelBuilder.BuiltViewmodel? = nil
local currentWeaponData: WeaponsConfig.WeaponData? = nil
local adsOffsetCF = CFrame.new(0, -0.25, -0.95)

local function getActiveWeaponId(): string
	return if activeSlot == "Primary" then primaryId else secondaryId
end

local function getActiveAmmo(): number
	return if activeSlot == "Primary" then primaryAmmo else secondaryAmmo
end

local function getActiveFireMode(): WeaponsConfig.FireMode
	if not currentWeaponData then
		return "Semi"
	end
	local modes = currentWeaponData.FireModes
	return modes[fireModeIndex] or modes[1] or "Semi"
end

local function publishClientWeaponAttributes(): ()
	localPlayer:SetAttribute("ActiveWeaponId", getActiveWeaponId())
	localPlayer:SetAttribute("ActiveFireMode", getActiveFireMode())
	localPlayer:SetAttribute("IsADS", isADS)
end

local function destroyViewmodel(): ()
	if currentViewmodel then
		currentViewmodel.Model:Destroy()
		currentViewmodel = nil
	end
end

local function equipViewmodel(weaponId: string): ()
	destroyViewmodel()
	local weapon = WeaponsConfig.GetWeapon(weaponId)
	if not weapon then
		currentWeaponData = nil
		return
	end

	currentWeaponData = weapon
	fireModeIndex = 1
	publishClientWeaponAttributes()

	local built = ViewmodelBuilder.Build(weapon)
	built.Model.Parent = camera
	currentViewmodel = built

	-- Compute exact ADS CFrame offset so AimPart aligns with camera center
	local handleToAim = built.Handle.CFrame:ToObjectSpace(built.AimPart.CFrame)
	adsOffsetCF = handleToAim:Inverse()
end

local function spawnTracer(startPos: Vector3, endPos: Vector3): ()
	local dist = (endPos - startPos).Magnitude
	if dist < 0.5 then
		return
	end

	local tracer = Instance.new("Part")
	tracer.Name = "BulletTracer"
	tracer.Anchored = true
	tracer.CanCollide = false
	tracer.CanQuery = false
	tracer.CanTouch = false
	tracer.CastShadow = false
	tracer.Material = Enum.Material.Neon
	tracer.Color = Color3.fromRGB(255, 224, 145)
	tracer.Size = Vector3.new(0.055, 0.055, math.min(dist, 300))
	tracer.CFrame = CFrame.lookAt(startPos, endPos) * CFrame.new(0, 0, -tracer.Size.Z * 0.5)
	tracer.Transparency = 0.2
	tracer.Parent = Workspace

	local tween = TweenService:Create(tracer, TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Transparency = 1,
		Size = Vector3.new(0.015, 0.015, tracer.Size.Z),
	})
	tween:Play()
	Debris:AddItem(tracer, 0.12)
end

local function flashMuzzle(): ()
	if not currentViewmodel then
		return
	end
	local light = currentViewmodel.FlashLight
	if light then
		light.Brightness = 4
		task.delay(0.045, function()
			if light and light.Parent then
				light.Brightness = 0
			end
		end)
	end
end

local function computePelletDirections(weapon: WeaponsConfig.WeaponData, baseCF: CFrame): { Vector3 }
	local spreadDeg = if isADS then weapon.ADSSpread else weapon.Spread
	local spreadRad = math.rad(spreadDeg)
	local dirs: { Vector3 } = {}
	for _ = 1, weapon.Pellets do
		local rx = (math.random() * 2 - 1) * spreadRad
		local ry = (math.random() * 2 - 1) * spreadRad
		local dir = (baseCF * CFrame.Angles(rx, ry, 0)).LookVector
		table.insert(dirs, dir)
	end
	return dirs
end

local function canFireNow(): boolean
	if not combatEnabled or isReloading or not currentWeaponData then
		return false
	end
	if localPlayer:GetAttribute("LoadoutMenuOpen") == true or localPlayer:GetAttribute("InCutscene") == true then
		return false
	end
	local character = localPlayer.Character
	local hum = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not hum or hum.Health <= 0 then
		return false
	end
	if getActiveAmmo() <= 0 then
		return false
	end
	return true
end

local function fireSingleShot(): boolean
	if not canFireNow() or not currentWeaponData then
		return false
	end
	local weapon = currentWeaponData
	local interval = 60 / weapon.RPM
	local now = os.clock()
	if (now - lastFireTime) < interval then
		return false
	end
	lastFireTime = now

	local origin = camera.CFrame.Position
	local directions = computePelletDirections(weapon, camera.CFrame)

	-- Optimistic client visuals (tracers + muzzle flash + recoil)
	local muzzlePos = if currentViewmodel then currentViewmodel.Muzzle.WorldPosition else origin
	flashMuzzle()

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local filterList: { Instance } = {}
	if localPlayer.Character then
		table.insert(filterList, localPlayer.Character)
	end
	if currentViewmodel then
		table.insert(filterList, currentViewmodel.Model)
	end
	rayParams.FilterDescendantsInstances = filterList

	for _, dir in ipairs(directions) do
		local res = Workspace:Raycast(origin, dir * weapon.MaxRangeStuds, rayParams)
		local hitPos = if res then res.Position else (origin + dir * math.min(weapon.MaxRangeStuds, 300))
		spawnTracer(muzzlePos, hitPos)
	end

	-- Apply recoil kick to viewmodel & camera
	local kick = weapon.RecoilKick
	local adsScale = if isADS then 0.65 else 1.0
	local yawRand = (math.random() * 2 - 1) * kick.Y * adsScale
	recoilSpring:Shove(Vector3.new(kick.X * 0.14 * adsScale, yawRand * 0.1, kick.Z * adsScale))
	cameraRecoilSpring:Shove(Vector3.new(math.rad(kick.X * 1.15 * adsScale), math.rad(yawRand * 0.8), 0))

	-- Send to server for authoritative validation & damage
	fireWeaponEvent:FireServer({
		weaponId = weapon.Id,
		origin = origin,
		directions = directions,
		fireMode = getActiveFireMode(),
	})
	return true
end

local function triggerBurst(): ()
	if isBursting or not currentWeaponData then
		return
	end
	isBursting = true
	local burstCount = currentWeaponData.BurstCount
	local interval = 60 / currentWeaponData.RPM
	task.spawn(function()
		for i = 1, burstCount do
			if not fireSingleShot() then
				break
			end
			if i < burstCount then
				task.wait(interval)
			end
		end
		isBursting = false
	end)
end

-- Server ammo & loadout sync
ammoUpdateEvent.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local prevWeaponId = getActiveWeaponId()
	local wasEnabled = combatEnabled

	primaryId = payload.primaryId or primaryId
	primaryAmmo = payload.primaryAmmo or 0
	secondaryId = payload.secondaryId or secondaryId
	secondaryAmmo = payload.secondaryAmmo or 0
	activeSlot = (payload.activeSlot :: WeaponsConfig.WeaponSlot) or activeSlot
	isReloading = payload.isReloading == true
	combatEnabled = payload.enabled == true

	local newWeaponId = getActiveWeaponId()
	if combatEnabled then
		if not wasEnabled or newWeaponId ~= prevWeaponId or not currentViewmodel then
			equipViewmodel(newWeaponId)
		end
	else
		isADS = false
		isTriggerHeld = false
		destroyViewmodel()
	end
	publishClientWeaponAttributes()
end)

-- Replicated tracer FX from other shooters
weaponFiredFXEvent.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	local origin = payload.origin
	local hitPositions = payload.hitPositions
	if typeof(origin) ~= "Vector3" or typeof(hitPositions) ~= "table" then
		return
	end
	for _, pos in ipairs(hitPositions) do
		if typeof(pos) == "Vector3" then
			spawnTracer(origin, pos)
		end
	end
end)

-- Input bindings
UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end

	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		isTriggerHeld = true
		local mode = getActiveFireMode()
		if mode == "Semi" then
			fireSingleShot()
		elseif mode == "Burst" then
			triggerBurst()
		end
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		if combatEnabled and not isReloading then
			isADS = true
			publishClientWeaponAttributes()
		end
	elseif input.KeyCode == Enum.KeyCode.R then
		if combatEnabled and not isReloading and currentWeaponData and getActiveAmmo() < currentWeaponData.MagSize then
			isADS = false
			publishClientWeaponAttributes()
			reloadWeaponEvent:FireServer({ weaponId = currentWeaponData.Id })
		end
	elseif input.KeyCode == Enum.KeyCode.V then
		if combatEnabled and currentWeaponData and #currentWeaponData.FireModes > 1 then
			fireModeIndex = (fireModeIndex % #currentWeaponData.FireModes) + 1
			publishClientWeaponAttributes()
		end
	elseif input.KeyCode == Enum.KeyCode.One then
		if combatEnabled and activeSlot ~= "Primary" then
			isADS = false
			equipWeaponEvent:FireServer({ slot = "Primary" })
		end
	elseif input.KeyCode == Enum.KeyCode.Two then
		if combatEnabled and activeSlot ~= "Secondary" then
			isADS = false
			equipWeaponEvent:FireServer({ slot = "Secondary" })
		end
	elseif input.KeyCode == Enum.KeyCode.Q then
		leanInput = -1
	elseif input.KeyCode == Enum.KeyCode.E then
		leanInput = 1
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		isTriggerHeld = false
	elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
		isADS = false
		publishClientWeaponAttributes()
	elseif input.KeyCode == Enum.KeyCode.Q and leanInput == -1 then
		leanInput = 0
	elseif input.KeyCode == Enum.KeyCode.E and leanInput == 1 then
		leanInput = 0
	end
end)

-- Main per-frame FPS update loop
RunService.RenderStepped:Connect(function(dt: number)
	local inCutscene = localPlayer:GetAttribute("InCutscene") == true
	local menuOpen = localPlayer:GetAttribute("LoadoutMenuOpen") == true
	local character = localPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local isAlive = humanoid ~= nil and humanoid.Health > 0

	-- Manage first-person lock cleanly
	if combatEnabled and isAlive and not inCutscene and not menuOpen then
		if localPlayer.CameraMode ~= Enum.CameraMode.LockFirstPerson then
			localPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
		end
		UserInputService.MouseIconEnabled = false
	else
		if localPlayer.CameraMode ~= Enum.CameraMode.Classic then
			localPlayer.CameraMode = Enum.CameraMode.Classic
		end
		UserInputService.MouseIconEnabled = true
	end

	if inCutscene then
		if currentViewmodel then
			currentViewmodel.Model:PivotTo(CFrame.new(0, -500, 0))
		end
		return
	end

	-- Automatic fire while trigger held
	if isTriggerHeld and getActiveFireMode() == "Auto" then
		fireSingleShot()
	end

	-- Smooth tactical lean (Q/E)
	local targetLean = if combatEnabled and isAlive and not menuOpen then leanInput else 0
	currentLean += (targetLean - currentLean) * math.min(1, dt * 10)
	if math.abs(currentLean) > 0.001 then
		camera.CFrame = camera.CFrame
			* CFrame.new(currentLean * LEAN_OFFSET_X, 0, 0)
			* CFrame.Angles(0, 0, -currentLean * LEAN_ANGLE_RAD)
	end

	-- Apply camera recoil spring
	local camRecoil = cameraRecoilSpring:Update(dt)
	if camRecoil.Magnitude > 0.0001 then
		camera.CFrame = camera.CFrame * CFrame.Angles(camRecoil.X * dt * 14, camRecoil.Y * dt * 14, 0)
	end

	-- Smooth ADS FOV zoom
	local targetAds = if combatEnabled and isADS and not isReloading and not menuOpen then 1 else 0
	adsAlpha += (targetAds - adsAlpha) * math.min(1, dt * 12)

	local targetFOV = DEFAULT_FOV
	if currentWeaponData then
		targetFOV = DEFAULT_FOV + (currentWeaponData.ADSZoom - DEFAULT_FOV) * adsAlpha
	end
	camera.FieldOfView += (targetFOV - camera.FieldOfView) * math.min(1, dt * 14)

	-- Update viewmodel transform
	if not currentViewmodel or not combatEnabled or not isAlive then
		return
	end

	-- Mouse sway
	local mouseDelta = UserInputService:GetMouseDelta()
	local swayScale = if isADS then 0.0006 else 0.0022
	swaySpring:Shove(Vector3.new(-mouseDelta.X * swayScale, mouseDelta.Y * swayScale, 0))
	local sway = swaySpring:Update(dt)

	-- Walk bob
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local horizSpeed = 0
	if hrp and hrp:IsA("BasePart") then
		local v = hrp.AssemblyLinearVelocity
		horizSpeed = Vector3.new(v.X, 0, v.Z).Magnitude
	end
	if horizSpeed > 1 then
		walkTime += dt * math.clamp(horizSpeed * 0.65, 5, 11)
		local bobAmp = (if isADS then 0.006 else 0.025) * math.clamp(horizSpeed / 16, 0.2, 1)
		bobSpring:Shove(Vector3.new(math.cos(walkTime) * bobAmp, math.abs(math.sin(walkTime)) * bobAmp, 0))
	end
	local bob = bobSpring:Update(dt)

	-- Viewmodel recoil
	local recoil = recoilSpring:Update(dt)

	-- Reload tilt animation
	local targetReload = if isReloading then 1 else 0
	reloadAlpha += (targetReload - reloadAlpha) * math.min(1, dt * 10)
	local reloadCF = CFrame.new(0, -0.35 * reloadAlpha, 0.15 * reloadAlpha)
		* CFrame.Angles(math.rad(-25 * reloadAlpha), math.rad(18 * reloadAlpha), math.rad(-28 * reloadAlpha))

	local baseOffset = HIP_OFFSET:Lerp(adsOffsetCF, adsAlpha)
	local swayCF = CFrame.new(sway.X, sway.Y, 0) * CFrame.Angles(sway.Y * 1.8, sway.X * 1.8, -sway.X * 1.2)
	local bobCF = CFrame.new(bob.X, bob.Y, 0)
	local recoilCF = CFrame.new(0, recoil.X * 0.08, recoil.Z)
		* CFrame.Angles(math.rad(recoil.X * 18), math.rad(recoil.Y * 14), 0)

	local finalCF = camera.CFrame * baseOffset * swayCF * bobCF * recoilCF * reloadCF
	currentViewmodel.Model:PivotTo(finalCF)
end)
