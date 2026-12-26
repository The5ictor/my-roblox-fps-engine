--!strict
--[[
	UIController.client.luau
	Minimal Tactical HUD & Loadout Menu:
	- Top bar: Current Scenario, Phase name, countdown timer, alive counts (FS vs IS)
	- Center: Minimal crosshair (hidden in ADS) + hit/kill/distance feedback
	- Bottom-right: Weapon name, fire mode, ammo (e.g. 30 / 30), and health bar
	- Press M (or click button in Intermission/Spectator) to open Loadout Menu
	  with tabs for FS (PMESP), FS Especial (ROTA), and IS (CAC)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Configs = Shared:WaitForChild("Configs")
local WeaponsConfig = require(Configs:WaitForChild("WeaponsConfig"))
local FactionsConfig = require(Configs:WaitForChild("FactionsConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local roundStateEvent = Remotes.GetEvent("RoundStateChanged")
local ammoUpdateEvent = Remotes.GetEvent("AmmoUpdate")
local hitConfirmEvent = Remotes.GetEvent("HitConfirm")
local updateLoadoutEvent = Remotes.GetEvent("UpdateLoadout")
local loadoutUpdatedEvent = Remotes.GetEvent("LoadoutUpdated")
local getInitialStateFn = Remotes.GetFunction("GetInitialState")

type RoleId = FactionsConfig.RoleId
type Loadout = FactionsConfig.Loadout

local currentLoadouts: { [RoleId]: Loadout } = {
	FS_Regular = FactionsConfig.CloneDefaultLoadout("FS_Regular"),
	FS_Special = FactionsConfig.CloneDefaultLoadout("FS_Special"),
	IS_Regular = FactionsConfig.CloneDefaultLoadout("IS_Regular"),
}
local selectedTab: RoleId = "FS_Regular"
local menuOpen = false
local unlockAll = true
local playerLevel = 0

local activeWeaponId = "BullsB4"
local activeAmmo = 30
local activeSlot: WeaponsConfig.WeaponSlot = "Primary"
local isReloading = false
local combatEnabled = false

-- Colors
local BG_DARK = Color3.fromRGB(16, 19, 24)
local BG_PANEL = Color3.fromRGB(24, 28, 36)
local BG_CARD = Color3.fromRGB(32, 38, 48)
local BG_CARD_SELECTED = Color3.fromRGB(44, 68, 98)
local TEXT_MAIN = Color3.fromRGB(242, 244, 248)
local TEXT_MUTED = Color3.fromRGB(164, 174, 190)
local COLOR_FS = Color3.fromRGB(66, 140, 235)
local COLOR_ROTA = Color3.fromRGB(230, 185, 60)
local COLOR_IS = Color3.fromRGB(218, 76, 66)

local function addCorner(parent: Instance, radius: number): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
	return c
end

local function addStroke(parent: Instance, color: Color3, thickness: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1
	s.Transparency = 0.35
	s.Parent = parent
	return s
end

local function formatTime(seconds: number): string
	local clamped = math.max(0, math.floor(seconds))
	local m = math.floor(clamped / 60)
	local s = clamped % 60
	return string.format("%02d:%02d", m, s)
end

-- Root ScreenGui
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "TacticalHUD"
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false
screenGui.DisplayOrder = 10
screenGui.Parent = playerGui

---------------------------------------------------------------------
-- 1. TOP BAR (Scenario, Phase, Timer, FS vs IS Alive Counts)
---------------------------------------------------------------------
local topBar = Instance.new("Frame")
topBar.Name = "TopBar"
topBar.Size = UDim2.new(0, 560, 0, 62)
topBar.Position = UDim2.new(0.5, -280, 0, 12)
topBar.BackgroundColor3 = BG_DARK
topBar.BackgroundTransparency = 0.18
topBar.BorderSizePixel = 0
topBar.Parent = screenGui
addCorner(topBar, 8)
addStroke(topBar, Color3.fromRGB(70, 80, 96), 1)

local fsBadge = Instance.new("Frame")
fsBadge.Size = UDim2.new(0, 104, 0, 44)
fsBadge.Position = UDim2.new(0, 10, 0, 9)
fsBadge.BackgroundColor3 = COLOR_FS
fsBadge.BackgroundTransparency = 0.2
fsBadge.BorderSizePixel = 0
fsBadge.Parent = topBar
addCorner(fsBadge, 6)

local fsCountLabel = Instance.new("TextLabel")
fsCountLabel.Size = UDim2.fromScale(1, 1)
fsCountLabel.BackgroundTransparency = 1
fsCountLabel.Font = Enum.Font.GothamBlack
fsCountLabel.TextSize = 18
fsCountLabel.TextColor3 = TEXT_MAIN
fsCountLabel.Text = "FS  0"
fsCountLabel.Parent = fsBadge

local isBadge = Instance.new("Frame")
isBadge.Size = UDim2.new(0, 104, 0, 44)
isBadge.Position = UDim2.new(1, -114, 0, 9)
isBadge.BackgroundColor3 = COLOR_IS
isBadge.BackgroundTransparency = 0.2
isBadge.BorderSizePixel = 0
isBadge.Parent = topBar
addCorner(isBadge, 6)

local isCountLabel = Instance.new("TextLabel")
isCountLabel.Size = UDim2.fromScale(1, 1)
isCountLabel.BackgroundTransparency = 1
isCountLabel.Font = Enum.Font.GothamBlack
isCountLabel.TextSize = 18
isCountLabel.TextColor3 = TEXT_MAIN
isCountLabel.Text = "IS  0"
isCountLabel.Parent = isBadge

local scenarioLabel = Instance.new("TextLabel")
scenarioLabel.Size = UDim2.new(0, 320, 0, 18)
scenarioLabel.Position = UDim2.new(0.5, -160, 0, 5)
scenarioLabel.BackgroundTransparency = 1
scenarioLabel.Font = Enum.Font.GothamBold
scenarioLabel.TextSize = 12
scenarioLabel.TextColor3 = TEXT_MUTED
scenarioLabel.Text = "EMBOSCADA [SP]"
scenarioLabel.Parent = topBar

local phaseLabel = Instance.new("TextLabel")
phaseLabel.Size = UDim2.new(0, 210, 0, 22)
phaseLabel.Position = UDim2.new(0.5, -160, 0, 28)
phaseLabel.BackgroundTransparency = 1
phaseLabel.Font = Enum.Font.GothamBold
phaseLabel.TextSize = 14
phaseLabel.TextColor3 = TEXT_MAIN
phaseLabel.TextXAlignment = Enum.TextXAlignment.Left
phaseLabel.Text = "Intermission"
phaseLabel.Parent = topBar

local timerLabel = Instance.new("TextLabel")
timerLabel.Size = UDim2.new(0, 100, 0, 26)
timerLabel.Position = UDim2.new(0.5, 58, 0, 25)
timerLabel.BackgroundTransparency = 1
timerLabel.Font = Enum.Font.GothamBlack
timerLabel.TextSize = 22
timerLabel.TextColor3 = COLOR_ROTA
timerLabel.TextXAlignment = Enum.TextXAlignment.Right
timerLabel.Text = "00:00"
timerLabel.Parent = topBar

local statusBanner = Instance.new("TextLabel")
statusBanner.Name = "StatusBanner"
statusBanner.Size = UDim2.new(0, 560, 0, 24)
statusBanner.Position = UDim2.new(0.5, -280, 0, 78)
statusBanner.BackgroundColor3 = BG_DARK
statusBanner.BackgroundTransparency = 0.35
statusBanner.Font = Enum.Font.GothamMedium
statusBanner.TextSize = 13
statusBanner.TextColor3 = TEXT_MAIN
statusBanner.Text = "Press [M] to customize loadouts"
statusBanner.Parent = screenGui
addCorner(statusBanner, 5)

-- Loadout Menu button (always accessible in Intermission/Spectator)
local openLoadoutBtn = Instance.new("TextButton")
openLoadoutBtn.Name = "OpenLoadoutBtn"
openLoadoutBtn.Size = UDim2.new(0, 150, 0, 34)
openLoadoutBtn.Position = UDim2.new(0.5, -75, 0, 108)
openLoadoutBtn.BackgroundColor3 = COLOR_FS
openLoadoutBtn.Font = Enum.Font.GothamBold
openLoadoutBtn.TextSize = 13
openLoadoutBtn.TextColor3 = TEXT_MAIN
openLoadoutBtn.Text = "LOADOUTS [M]"
openLoadoutBtn.Visible = true
openLoadoutBtn.Parent = screenGui
addCorner(openLoadoutBtn, 6)

---------------------------------------------------------------------
-- 2. CENTER CROSSHAIR & HIT FEEDBACK
---------------------------------------------------------------------
local crosshair = Instance.new("Frame")
crosshair.Name = "Crosshair"
crosshair.Size = UDim2.new(0, 24, 0, 24)
crosshair.Position = UDim2.new(0.5, -12, 0.5, -12)
crosshair.BackgroundTransparency = 1
crosshair.Visible = false
crosshair.Parent = screenGui

local function makeCrossLine(size: UDim2, pos: UDim2): ()
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = pos
	f.BackgroundColor3 = Color3.fromRGB(240, 245, 250)
	f.BackgroundTransparency = 0.2
	f.BorderSizePixel = 0
	f.Parent = crosshair
end
makeCrossLine(UDim2.new(0, 2, 0, 6), UDim2.new(0.5, -1, 0, 0))
makeCrossLine(UDim2.new(0, 2, 0, 6), UDim2.new(0.5, -1, 1, -6))
makeCrossLine(UDim2.new(0, 6, 0, 2), UDim2.new(0, 0, 0.5, -1))
makeCrossLine(UDim2.new(0, 6, 0, 2), UDim2.new(1, -6, 0.5, -1))

local hitFeedbackLabel = Instance.new("TextLabel")
hitFeedbackLabel.Name = "HitFeedback"
hitFeedbackLabel.Size = UDim2.new(0, 220, 0, 26)
hitFeedbackLabel.Position = UDim2.new(0.5, -110, 0.5, 22)
hitFeedbackLabel.BackgroundTransparency = 1
hitFeedbackLabel.Font = Enum.Font.GothamBlack
hitFeedbackLabel.TextSize = 14
hitFeedbackLabel.TextColor3 = Color3.fromRGB(255, 220, 90)
hitFeedbackLabel.Text = ""
hitFeedbackLabel.Visible = false
hitFeedbackLabel.Parent = screenGui

---------------------------------------------------------------------
-- 3. BOTTOM-RIGHT WEAPON & HEALTH HUD
---------------------------------------------------------------------
local weaponHud = Instance.new("Frame")
weaponHud.Name = "WeaponHUD"
weaponHud.Size = UDim2.new(0, 270, 0, 108)
weaponHud.Position = UDim2.new(1, -290, 1, -128)
weaponHud.BackgroundColor3 = BG_DARK
weaponHud.BackgroundTransparency = 0.18
weaponHud.BorderSizePixel = 0
weaponHud.Parent = screenGui
addCorner(weaponHud, 8)
addStroke(weaponHud, Color3.fromRGB(70, 80, 96), 1)

local weaponNameLabel = Instance.new("TextLabel")
weaponNameLabel.Size = UDim2.new(1, -96, 0, 26)
weaponNameLabel.Position = UDim2.new(0, 14, 0, 10)
weaponNameLabel.BackgroundTransparency = 1
weaponNameLabel.Font = Enum.Font.GothamBlack
weaponNameLabel.TextSize = 18
weaponNameLabel.TextColor3 = TEXT_MAIN
weaponNameLabel.TextXAlignment = Enum.TextXAlignment.Left
weaponNameLabel.Text = "Bulls B4"
weaponNameLabel.Parent = weaponHud

local fireModeBadge = Instance.new("TextLabel")
fireModeBadge.Size = UDim2.new(0, 74, 0, 22)
fireModeBadge.Position = UDim2.new(1, -86, 0, 12)
fireModeBadge.BackgroundColor3 = BG_CARD
fireModeBadge.Font = Enum.Font.GothamBold
fireModeBadge.TextSize = 11
fireModeBadge.TextColor3 = COLOR_ROTA
fireModeBadge.Text = "SEMI"
fireModeBadge.Parent = weaponHud
addCorner(fireModeBadge, 4)

local ammoLabel = Instance.new("TextLabel")
ammoLabel.Size = UDim2.new(0, 140, 0, 32)
ammoLabel.Position = UDim2.new(0, 14, 0, 38)
ammoLabel.BackgroundTransparency = 1
ammoLabel.Font = Enum.Font.GothamBlack
ammoLabel.TextSize = 26
ammoLabel.TextColor3 = TEXT_MAIN
ammoLabel.TextXAlignment = Enum.TextXAlignment.Left
ammoLabel.Text = "30 / 30"
ammoLabel.Parent = weaponHud

local slotHintLabel = Instance.new("TextLabel")
slotHintLabel.Size = UDim2.new(0, 110, 0, 20)
slotHintLabel.Position = UDim2.new(1, -122, 0, 46)
slotHintLabel.BackgroundTransparency = 1
slotHintLabel.Font = Enum.Font.GothamMedium
slotHintLabel.TextSize = 11
slotHintLabel.TextColor3 = TEXT_MUTED
slotHintLabel.TextXAlignment = Enum.TextXAlignment.Right
slotHintLabel.Text = "[1] PRIMARY"
slotHintLabel.Parent = weaponHud

local healthBarBg = Instance.new("Frame")
healthBarBg.Size = UDim2.new(1, -28, 0, 16)
healthBarBg.Position = UDim2.new(0, 14, 1, -26)
healthBarBg.BackgroundColor3 = BG_CARD
healthBarBg.BorderSizePixel = 0
healthBarBg.Parent = weaponHud
addCorner(healthBarBg, 4)

local healthBarFill = Instance.new("Frame")
healthBarFill.Size = UDim2.fromScale(1, 1)
healthBarFill.BackgroundColor3 = Color3.fromRGB(68, 195, 118)
healthBarFill.BorderSizePixel = 0
healthBarFill.Parent = healthBarBg
addCorner(healthBarFill, 4)

local healthText = Instance.new("TextLabel")
healthText.Size = UDim2.fromScale(1, 1)
healthText.BackgroundTransparency = 1
healthText.Font = Enum.Font.GothamBold
healthText.TextSize = 11
healthText.TextColor3 = TEXT_MAIN
healthText.Text = "HP 100"
healthText.Parent = healthBarBg

---------------------------------------------------------------------
-- 4. LOADOUT MENU MODAL (FS PMESP / FS Especial ROTA / IS CAC)
---------------------------------------------------------------------
local loadoutModal = Instance.new("Frame")
loadoutModal.Name = "LoadoutMenu"
loadoutModal.Size = UDim2.new(0, 720, 0, 500)
loadoutModal.Position = UDim2.new(0.5, -360, 0.5, -250)
loadoutModal.BackgroundColor3 = BG_DARK
loadoutModal.BackgroundTransparency = 0.06
loadoutModal.BorderSizePixel = 0
loadoutModal.Visible = false
loadoutModal.Parent = screenGui
addCorner(loadoutModal, 10)
addStroke(loadoutModal, Color3.fromRGB(90, 102, 120), 1.5)

local modalHeader = Instance.new("Frame")
modalHeader.Size = UDim2.new(1, 0, 0, 52)
modalHeader.BackgroundColor3 = BG_PANEL
modalHeader.BorderSizePixel = 0
modalHeader.Parent = loadoutModal
addCorner(modalHeader, 10)

local modalTitle = Instance.new("TextLabel")
modalTitle.Size = UDim2.new(1, -120, 1, 0)
modalTitle.Position = UDim2.new(0, 18, 0, 0)
modalTitle.BackgroundTransparency = 1
modalTitle.Font = Enum.Font.GothamBlack
modalTitle.TextSize = 18
modalTitle.TextColor3 = TEXT_MAIN
modalTitle.TextXAlignment = Enum.TextXAlignment.Left
modalTitle.Text = "TACTICAL LOADOUT ARMORY"
modalTitle.Parent = modalHeader

local closeBtn = Instance.new("TextButton")
closeBtn.Size = UDim2.new(0, 84, 0, 32)
closeBtn.Position = UDim2.new(1, -96, 0.5, -16)
closeBtn.BackgroundColor3 = COLOR_IS
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 13
closeBtn.TextColor3 = TEXT_MAIN
closeBtn.Text = "CLOSE [M]"
closeBtn.Parent = modalHeader
addCorner(closeBtn, 6)

-- Tabs row
local tabsRow = Instance.new("Frame")
tabsRow.Size = UDim2.new(1, -32, 0, 38)
tabsRow.Position = UDim2.new(0, 16, 0, 62)
tabsRow.BackgroundTransparency = 1
tabsRow.Parent = loadoutModal

local tabsLayout = Instance.new("UIListLayout")
tabsLayout.FillDirection = Enum.FillDirection.Horizontal
tabsLayout.Padding = UDim.new(0, 10)
tabsLayout.Parent = tabsRow

local tabButtons: { [RoleId]: TextButton } = {}
for _, roleId in ipairs(FactionsConfig.RoleOrder) do
	local role = FactionsConfig.GetRole(roleId)
	local btn = Instance.new("TextButton")
	btn.Name = "Tab_" .. roleId
	btn.Size = UDim2.new(0, 222, 1, 0)
	btn.BackgroundColor3 = BG_CARD
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 14
	btn.TextColor3 = TEXT_MAIN
	btn.Text = role.DisplayName
	btn.Parent = tabsRow
	addCorner(btn, 6)
	tabButtons[roleId] = btn
end

-- Feedback / error strip
local menuNotice = Instance.new("TextLabel")
menuNotice.Size = UDim2.new(1, -32, 0, 22)
menuNotice.Position = UDim2.new(0, 16, 0, 106)
menuNotice.BackgroundTransparency = 1
menuNotice.Font = Enum.Font.GothamMedium
menuNotice.TextSize = 12
menuNotice.TextColor3 = TEXT_MUTED
menuNotice.TextXAlignment = Enum.TextXAlignment.Left
menuNotice.Text = "Select Primary and Secondary weapons for your next deployment."
menuNotice.Parent = loadoutModal

-- Two columns: Primary (left) and Secondary (right)
local primaryColumn = Instance.new("ScrollingFrame")
primaryColumn.Name = "PrimaryList"
primaryColumn.Size = UDim2.new(0.62, -20, 1, -148)
primaryColumn.Position = UDim2.new(0, 16, 0, 134)
primaryColumn.BackgroundColor3 = BG_PANEL
primaryColumn.BorderSizePixel = 0
primaryColumn.ScrollBarThickness = 6
primaryColumn.CanvasSize = UDim2.new(0, 0, 0, 0)
primaryColumn.AutomaticCanvasSize = Enum.AutomaticSize.Y
primaryColumn.Parent = loadoutModal
addCorner(primaryColumn, 8)

local primaryPad = Instance.new("UIPadding")
primaryPad.PaddingTop = UDim.new(0, 8)
primaryPad.PaddingBottom = UDim.new(0, 8)
primaryPad.PaddingLeft = UDim.new(0, 8)
primaryPad.PaddingRight = UDim.new(0, 8)
primaryPad.Parent = primaryColumn

local primaryLayout = Instance.new("UIListLayout")
primaryLayout.Padding = UDim.new(0, 8)
primaryLayout.Parent = primaryColumn

local secondaryColumn = Instance.new("ScrollingFrame")
secondaryColumn.Name = "SecondaryList"
secondaryColumn.Size = UDim2.new(0.38, -20, 1, -148)
secondaryColumn.Position = UDim2.new(0.62, 4, 0, 134)
secondaryColumn.BackgroundColor3 = BG_PANEL
secondaryColumn.BorderSizePixel = 0
secondaryColumn.ScrollBarThickness = 6
secondaryColumn.CanvasSize = UDim2.new(0, 0, 0, 0)
secondaryColumn.AutomaticCanvasSize = Enum.AutomaticSize.Y
secondaryColumn.Parent = loadoutModal
addCorner(secondaryColumn, 8)

local secondaryPad = Instance.new("UIPadding")
secondaryPad.PaddingTop = UDim.new(0, 8)
secondaryPad.PaddingBottom = UDim.new(0, 8)
secondaryPad.PaddingLeft = UDim.new(0, 8)
secondaryPad.PaddingRight = UDim.new(0, 8)
secondaryPad.Parent = secondaryColumn

local secondaryLayout = Instance.new("UIListLayout")
secondaryLayout.Padding = UDim.new(0, 8)
secondaryLayout.Parent = secondaryColumn

local function clearList(container: ScrollingFrame): ()
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function makeSectionHeader(text: string, parent: Instance): ()
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 0, 22)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBlack
	lbl.TextSize = 12
	lbl.TextColor3 = TEXT_MUTED
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = text
	lbl.Parent = parent
end

local function renderLoadoutMenu(): ()
	local roleConfig = FactionsConfig.GetRole(selectedTab)
	local chosen = currentLoadouts[selectedTab] or FactionsConfig.CloneDefaultLoadout(selectedTab)

	for rId, btn in pairs(tabButtons) do
		local rCfg = FactionsConfig.GetRole(rId)
		if rId == selectedTab then
			btn.BackgroundColor3 = rCfg.AccentColor
		else
			btn.BackgroundColor3 = BG_CARD
		end
	end

	clearList(primaryColumn)
	clearList(secondaryColumn)

	makeSectionHeader("PRIMARY WEAPONS (" .. roleConfig.ShortName .. ")", primaryColumn)
	makeSectionHeader("SECONDARY WEAPONS", secondaryColumn)

	local function buildWeaponCard(weapon: WeaponsConfig.WeaponData, parent: Instance): ()
		local isSelected = (weapon.Slot == "Primary" and chosen.Primary == weapon.Id)
			or (weapon.Slot == "Secondary" and chosen.Secondary == weapon.Id)

		local allowed = WeaponsConfig.CanRoleEquip(
			weapon.Id,
			roleConfig.Faction,
			roleConfig.Unit,
			playerLevel,
			unlockAll
		)

		local card = Instance.new("TextButton")
		card.Name = "Weapon_" .. weapon.Id
		card.Size = UDim2.new(1, 0, 0, 62)
		card.BackgroundColor3 = if isSelected then BG_CARD_SELECTED else BG_CARD
		card.AutoButtonColor = allowed
		card.Text = ""
		card.Parent = parent
		addCorner(card, 6)
		if isSelected then
			addStroke(card, roleConfig.AccentColor, 2)
		end

		local unitTag = if weapon.Unit == "S" then " [SF]" else ""
		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, -16, 0, 22)
		title.Position = UDim2.new(0, 10, 0, 6)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBlack
		title.TextSize = 14
		title.TextColor3 = if allowed then TEXT_MAIN else TEXT_MUTED
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Text = weapon.DisplayName .. unitTag .. (if isSelected then "  [EQUIPPED]" else "")
		title.Parent = card

		local modesText = table.concat(weapon.FireModes, "/")
		local pelletText = if weapon.Pellets > 1 then (" x" .. tostring(weapon.Pellets)) else ""
		local meta = Instance.new("TextLabel")
		meta.Size = UDim2.new(1, -16, 0, 16)
		meta.Position = UDim2.new(0, 10, 0, 28)
		meta.BackgroundTransparency = 1
		meta.Font = Enum.Font.GothamMedium
		meta.TextSize = 11
		meta.TextColor3 = TEXT_MUTED
		meta.TextXAlignment = Enum.TextXAlignment.Left
		meta.Text = string.format(
			"%s | %s | Cal %s | Mag %d | %s",
			weapon.Manufacturer,
			weapon.Class,
			weapon.Caliber,
			weapon.MagSize,
			modesText
		)
		meta.Parent = card

		local stats = Instance.new("TextLabel")
		stats.Size = UDim2.new(1, -16, 0, 16)
		stats.Position = UDim2.new(0, 10, 0, 44)
		stats.BackgroundTransparency = 1
		stats.Font = Enum.Font.GothamBold
		stats.TextSize = 11
		stats.TextColor3 = Color3.fromRGB(145, 200, 245)
		stats.TextXAlignment = Enum.TextXAlignment.Left
		stats.Text = string.format(
			"DMG <50m: %d%s  |  >50m: %d%s  |  Lvl %d",
			weapon.DmgClose,
			pelletText,
			weapon.DmgFar,
			pelletText,
			weapon.Level
		)
		stats.Parent = card

		card.MouseButton1Click:Connect(function()
			if not allowed then
				menuNotice.Text = "Locked: Requires Level " .. tostring(weapon.Level)
				menuNotice.TextColor3 = COLOR_IS
				return
			end
			updateLoadoutEvent:FireServer({
				roleId = selectedTab,
				slot = weapon.Slot,
				weaponId = weapon.Id,
			})
		end)
	end

	for _, w in ipairs(WeaponsConfig.GetWeaponsForRole(roleConfig.Faction, roleConfig.Unit, "Primary")) do
		buildWeaponCard(w, primaryColumn)
	end
	for _, w in ipairs(WeaponsConfig.GetWeaponsForRole(roleConfig.Faction, roleConfig.Unit, "Secondary")) do
		buildWeaponCard(w, secondaryColumn)
	end
end

local function setMenuOpen(open: boolean): ()
	menuOpen = open
	loadoutModal.Visible = open
	localPlayer:SetAttribute("LoadoutMenuOpen", open)
	if open then
		renderLoadoutMenu()
	end
end

for roleId, btn in pairs(tabButtons) do
	btn.MouseButton1Click:Connect(function()
		selectedTab = roleId
		renderLoadoutMenu()
	end)
end

openLoadoutBtn.MouseButton1Click:Connect(function()
	setMenuOpen(not menuOpen)
end)

closeBtn.MouseButton1Click:Connect(function()
	setMenuOpen(false)
end)

UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.KeyCode == Enum.KeyCode.M then
		setMenuOpen(not menuOpen)
	end
end)

---------------------------------------------------------------------
-- 5. REMOTE STATE UPDATES
---------------------------------------------------------------------
local function applyRoundState(state: any): ()
	if typeof(state) ~= "table" then
		return
	end
	scenarioLabel.Text = string.upper(state.ScenarioName or "EMBOSCADA") .. " [" .. (state.Theater or "SP") .. "]"
	phaseLabel.Text = state.PhaseDisplayName or state.Phase or "Intermission"
	timerLabel.Text = formatTime(state.TimeRemaining or 0)
	fsCountLabel.Text = "FS  " .. tostring(state.FSAlive or 0)
	isCountLabel.Text = "IS  " .. tostring(state.ISAlive or 0)

	local extra = ""
	if (state.RotaQueueCount or 0) > 0 then
		extra = "  |  ROTA Queue: " .. tostring(state.RotaQueueCount)
	end
	statusBanner.Text = (state.StatusMessage or "") .. extra

	-- Show quick Loadout button during Intermission or when spectating/dead
	local isAlive = localPlayer:GetAttribute("Alive") == true
	openLoadoutBtn.Visible = (state.Phase == "Intermission") or not isAlive
end

local function refreshWeaponHUD(): ()
	local weapon = WeaponsConfig.GetWeapon(activeWeaponId)
	if weapon then
		weaponNameLabel.Text = weapon.DisplayName
		if isReloading then
			ammoLabel.Text = "RELOADING..."
			ammoLabel.TextSize = 18
			ammoLabel.TextColor3 = COLOR_ROTA
		else
			ammoLabel.Text = string.format("%d / %d", activeAmmo, weapon.MagSize)
			ammoLabel.TextSize = 26
			ammoLabel.TextColor3 = if activeAmmo == 0 then COLOR_IS else TEXT_MAIN
		end
	end

	local modeAttr = localPlayer:GetAttribute("ActiveFireMode")
	fireModeBadge.Text = if typeof(modeAttr) == "string" then string.upper(modeAttr) else "SEMI"
	slotHintLabel.Text = if activeSlot == "Primary" then "[1] PRIMARY" else "[2] SECONDARY"
	weaponHud.Visible = combatEnabled
end

roundStateEvent.OnClientEvent:Connect(applyRoundState)

ammoUpdateEvent.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	activeSlot = (payload.activeSlot :: WeaponsConfig.WeaponSlot) or activeSlot
	activeWeaponId = if activeSlot == "Primary" then payload.primaryId else payload.secondaryId
	activeAmmo = if activeSlot == "Primary" then (payload.primaryAmmo or 0) else (payload.secondaryAmmo or 0)
	isReloading = payload.isReloading == true
	combatEnabled = payload.enabled == true
	refreshWeaponHUD()
end)

loadoutUpdatedEvent.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	if typeof(payload.loadouts) == "table" then
		currentLoadouts = payload.loadouts
	end
	if typeof(payload.errorMessage) == "string" then
		menuNotice.Text = payload.errorMessage
		menuNotice.TextColor3 = COLOR_IS
	else
		menuNotice.Text = "Loadout saved! Changes apply on next spawn / reinforcement."
		menuNotice.TextColor3 = Color3.fromRGB(98, 210, 140)
	end
	if menuOpen then
		renderLoadoutMenu()
	end
end)

local hitToken = 0
hitConfirmEvent.OnClientEvent:Connect(function(payload: any)
	if typeof(payload) ~= "table" then
		return
	end
	hitToken += 1
	local token = hitToken

	local dmg = payload.damage or 0
	local dist = payload.distanceMeters or 0
	local tag = if payload.isKill
		then "ELIMINATED"
		elseif payload.isHeadshot then "HEADSHOT"
		else "HIT"

	hitFeedbackLabel.Text = string.format("%s  -%d HP (%dm)", tag, dmg, dist)
	hitFeedbackLabel.TextColor3 = if payload.isKill
		then COLOR_IS
		elseif payload.isHeadshot then COLOR_ROTA
		else Color3.fromRGB(240, 244, 250)
	hitFeedbackLabel.Visible = true

	task.delay(0.75, function()
		if hitToken == token then
			hitFeedbackLabel.Visible = false
		end
	end)
end)

localPlayer:GetAttributeChangedSignal("ActiveFireMode"):Connect(refreshWeaponHUD)

-- Per-frame health & crosshair visibility update
RunService.RenderStepped:Connect(function()
	local isADS = localPlayer:GetAttribute("IsADS") == true
	local inCutscene = localPlayer:GetAttribute("InCutscene") == true
	crosshair.Visible = combatEnabled and not isADS and not menuOpen and not inCutscene

	local char = localPlayer.Character
	local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
	if hum then
		local ratio = math.clamp(hum.Health / math.max(1, hum.MaxHealth), 0, 1)
		healthBarFill.Size = UDim2.fromScale(ratio, 1)
		healthText.Text = "HP " .. tostring(math.ceil(hum.Health))
		if ratio > 0.5 then
			healthBarFill.BackgroundColor3 = Color3.fromRGB(68, 195, 118)
		elseif ratio > 0.25 then
			healthBarFill.BackgroundColor3 = COLOR_ROTA
		else
			healthBarFill.BackgroundColor3 = COLOR_IS
		end
	end
end)

-- Fetch initial state from server on join
task.spawn(function()
	local ok, initial = pcall(function()
		return getInitialStateFn:InvokeServer()
	end)
	if ok and typeof(initial) == "table" then
		if typeof(initial.loadouts) == "table" then
			currentLoadouts = initial.loadouts
		end
		unlockAll = initial.unlockAll ~= false
		playerLevel = initial.playerLevel or 0
		if initial.roundState then
			applyRoundState(initial.roundState)
		end
	end
end)
