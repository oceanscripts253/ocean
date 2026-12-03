-- Ocean Hub | RIVALS | update 1
-- Single-file Lua script with custom UI, Aim/Hitbox, Visuals/ESP, Character, and UI controls.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local CoreGui = game:GetService("CoreGui")
local SoundService = game:GetService("SoundService")

local Camera = Workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

-- Clean up previous instances if re-executed
local UI_NAME = "Ocean Hub | RIVALS | update 1"
local function getGuiParent()
	local ok, res = pcall(function()
		return gethui and gethui() or CoreGui
	end)
	if ok and res then
		return res
	end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local GuiParent = getGuiParent()
if GuiParent:FindFirstChild("OceanHub_Rivals_U1") then
	GuiParent.OceanHub_Rivals_U1:Destroy()
end

-- Configuration / State matching requested defaults
local Config = {
	-- Tab 1: Aim
	Aimbot = true,
	Smoothness = 20, -- 0-100
	SilentAim = false,
	FOVRange = 250, -- 100-1000
	HideFOVCircle = true, -- "dont show fov circle: on"

	-- Tab 1: Hitbox
	HitboxExpander = true,
	HitboxMultiplier = 25, -- 1-100

	-- Tab 2: Visuals
	ESP = true,
	Highlight = true,
	ESPPlayerName = true,
	ESPTracer = true,
	ESPSkeleton = true,
	ESPHP = true,
	Notifications = true,

	-- Tab 3: Character
	WalkSpeed = 16,
	JumpHeight = 7.2,
	InfiniteJump = false,
	Noclip = false,

	-- Tab 4: UI
	AudioPlayer = true,
	SongId = "1846838042", -- Calm Christmas / holiday ambient style default asset ID (replaceable in UI)
	MuteAllAudio = false,
}

local Connections = {}
local espList = {}
local originalSizes = {}
local originalWalkSpeed = nil
local originalJumpHeight = nil
local originalUseJumpPower = nil
local isUnloaded = false

local function trackConnection(conn)
	table.insert(Connections, conn)
	return conn
end

-- Capture default character movement values
do
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		originalWalkSpeed = hum.WalkSpeed
		Config.WalkSpeed = hum.WalkSpeed
		if hum.UseJumpPower then
			originalUseJumpPower = true
			originalJumpHeight = hum.JumpPower
			Config.JumpHeight = hum.JumpPower
		else
			originalUseJumpPower = false
			originalJumpHeight = hum.JumpHeight
			Config.JumpHeight = hum.JumpHeight
		end
	end
end

-- ==========================================
-- AUDIO PLAYER & MUTE SYSTEM
-- ==========================================
local AudioFolder = Instance.new("Folder")
AudioFolder.Name = "OceanHub_AudioFolder"
AudioFolder.Parent = SoundService

local BgMusic = Instance.new("Sound")
BgMusic.Name = "OceanHub_BgMusic"
BgMusic.Looped = true
BgMusic.Volume = 0.45
BgMusic.SoundId = "rbxassetid://" .. tostring(Config.SongId)
BgMusic.Parent = AudioFolder

local function updateAudioState()
	if isUnloaded then
		BgMusic:Stop()
		return
	end
	BgMusic.SoundId = "rbxassetid://" .. tostring(Config.SongId)
	if Config.AudioPlayer and not Config.MuteAllAudio then
		if not BgMusic.IsPlaying then
			pcall(function()
				BgMusic:Play()
			end)
		end
	else
		BgMusic:Pause()
	end

	pcall(function()
		SoundService.Volume = Config.MuteAllAudio and 0 or 1
	end)
end

-- ==========================================
-- NOTIFICATION SYSTEM
-- ==========================================
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "OceanHub_Rivals_U1"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.Parent = GuiParent

local NotifContainer = Instance.new("Frame")
NotifContainer.Name = "NotifContainer"
NotifContainer.Size = UDim2.new(0, 290, 1, -24)
NotifContainer.Position = UDim2.new(1, -306, 0, 12)
NotifContainer.BackgroundTransparency = 1
NotifContainer.Parent = ScreenGui

local NotifLayout = Instance.new("UIListLayout")
NotifLayout.Padding = UDim.new(0, 8)
NotifLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
NotifLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
NotifLayout.Parent = NotifContainer

local function notify(title, message, duration)
	if isUnloaded or not Config.Notifications then
		return
	end
	duration = duration or 2.6

	local card = Instance.new("Frame")
	card.Size = UDim2.new(1, 0, 0, 56)
	card.BackgroundColor3 = Color3.fromRGB(16, 28, 44)
	card.BorderSizePixel = 0
	card.Parent = NotifContainer

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = card

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(45, 145, 225)
	stroke.Thickness = 1.2
	stroke.Parent = card

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.new(1, -16, 0, 20)
	titleLbl.Position = UDim2.new(0, 8, 0, 6)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.GothamBold
	titleLbl.TextSize = 13
	titleLbl.TextColor3 = Color3.fromRGB(115, 205, 255)
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.Text = tostring(title)
	titleLbl.Parent = card

	local msgLbl = Instance.new("TextLabel")
	msgLbl.Size = UDim2.new(1, -16, 0, 22)
	msgLbl.Position = UDim2.new(0, 8, 0, 26)
	msgLbl.BackgroundTransparency = 1
	msgLbl.Font = Enum.Font.Gotham
	msgLbl.TextSize = 12
	msgLbl.TextColor3 = Color3.fromRGB(220, 235, 248)
	msgLbl.TextXAlignment = Enum.TextXAlignment.Left
	msgLbl.TextTruncate = Enum.TextTruncate.AtEnd
	msgLbl.Text = tostring(message)
	msgLbl.Parent = card

	task.delay(duration, function()
		if card and card.Parent then
			local tw = TweenService:Create(card, TweenInfo.new(0.25), { BackgroundTransparency = 1 })
			tw:Play()
			task.wait(0.25)
			if card and card.Parent then
				card:Destroy()
			end
		end
	end)
end

-- ==========================================
-- AIM & SILENT AIM LOGIC
-- ==========================================
local function getNearestPlayerAndHead()
	local closestPlayer = nil
	local shortestDistance = math.huge

	local myChar = LocalPlayer.Character
	local myRoot = myChar and myChar:FindFirstChild("HumanoidRootPart")

	for _, player in pairs(Players:GetPlayers()) do
		if player ~= LocalPlayer and player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
			local targetRoot = player.Character.HumanoidRootPart
			local distance
			if myRoot then
				distance = (targetRoot.Position - myRoot.Position).Magnitude
			else
				distance = (targetRoot.Position - Camera.CFrame.Position).Magnitude
			end

			if distance <= Config.FOVRange and distance < shortestDistance then
				shortestDistance = distance
				closestPlayer = player
			end
		end
	end

	if closestPlayer and closestPlayer.Character and closestPlayer.Character:FindFirstChild("Head") then
		return closestPlayer, closestPlayer.Character.Head
	end

	return closestPlayer, nil
end

-- Silent aim functionality with headshots (based on provided logic)
trackConnection(UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if isUnloaded then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 and Config.SilentAim then
		local targetPlayer, targetHead = getNearestPlayerAndHead()
		if targetHead then
			local aimPosition = targetHead.Position
			Camera.CFrame = CFrame.new(Camera.CFrame.Position, aimPosition)
			local remotes = ReplicatedStorage:FindFirstChild("Remotes")
			local attackRemote = remotes and remotes:FindFirstChild("Attack")
			if attackRemote and attackRemote:IsA("RemoteEvent") then
				attackRemote:FireServer(targetHead)
			end
			if targetPlayer then
				notify("Target Hit", "Hit " .. targetPlayer.Name .. " (Head)", 1.5)
			end
		end
	end
end))

-- Aimbot camera movement with smoothness (0-100)
trackConnection(RunService.RenderStepped:Connect(function()
	if isUnloaded or not Config.Aimbot then
		return
	end
	local _, targetHead = getNearestPlayerAndHead()
	if targetHead then
		local currentCF = Camera.CFrame
		local targetCF = CFrame.new(currentCF.Position, targetHead.Position)
		-- Smoothness 0 = instant snap (1.0 alpha), Smoothness 100 = very slow/smooth
		local alpha = math.clamp(1 - (Config.Smoothness / 105), 0.04, 1)
		Camera.CFrame = currentCF:Lerp(targetCF, alpha)
	end
end))

-- ==========================================
-- HITBOX EXPANDER LOGIC
-- ==========================================
local function applyHitboxToCharacter(player, char)
	if not player or player == LocalPlayer or not char then
		return
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		if not originalSizes[hrp] then
			originalSizes[hrp] = hrp.Size
		end
		if Config.HitboxExpander then
			local scale = math.max(1, Config.HitboxMultiplier / 10)
			hrp.Size = originalSizes[hrp] * scale
			hrp.Transparency = 0.7
			hrp.CanCollide = false
		else
			hrp.Size = originalSizes[hrp]
			hrp.Transparency = 1
		end
	end
end

local function refreshAllHitboxes()
	for _, player in pairs(Players:GetPlayers()) do
		if player ~= LocalPlayer and player.Character then
			applyHitboxToCharacter(player, player.Character)
		end
	end
end

trackConnection(RunService.Heartbeat:Connect(function()
	if isUnloaded then
		return
	end
	if Config.HitboxExpander then
		refreshAllHitboxes()
	end
end))

-- ==========================================
-- ESP & VISUALS LOGIC (QUAD + HIGHLIGHT + NAME + TRACER + SKELETON + HP)
-- ==========================================
local function safeNewDrawing(dtype)
	if typeof(Drawing) == "table" and typeof(Drawing.new) == "function" then
		local ok, obj = pcall(Drawing.new, dtype)
		if ok then
			return obj
		end
	end
	return nil
end

local SKELETON_PAIRS = {
	{ "Head", "UpperTorso" },
	{ "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" },
	{ "LeftUpperArm", "LeftLowerArm" },
	{ "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" },
	{ "RightUpperArm", "RightLowerArm" },
	{ "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" },
	{ "LeftUpperLeg", "LeftLowerLeg" },
	{ "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" },
	{ "RightUpperLeg", "RightLowerLeg" },
	{ "RightLowerLeg", "RightFoot" },
	-- R6 fallbacks handled in loop
	{ "Head", "Torso" },
	{ "Torso", "Left Arm" },
	{ "Torso", "Right Arm" },
	{ "Torso", "Left Leg" },
	{ "Torso", "Right Leg" },
}

local function createESP(player)
	if player == LocalPlayer or espList[player.Name] then
		return
	end

	local espBox = safeNewDrawing("Quad")
	if espBox then
		espBox.Thickness = 2
		espBox.Color = Color3.fromRGB(0, 140, 255)
		espBox.Transparency = 1
		espBox.Visible = false
	end

	local nameText = safeNewDrawing("Text")
	if nameText then
		nameText.Size = 14
		nameText.Center = true
		nameText.Outline = true
		nameText.Color = Color3.fromRGB(255, 255, 255)
		nameText.Visible = false
	end

	local hpText = safeNewDrawing("Text")
	if hpText then
		hpText.Size = 13
		hpText.Center = true
		hpText.Outline = true
		hpText.Color = Color3.fromRGB(80, 255, 130)
		hpText.Visible = false
	end

	local tracerLine = safeNewDrawing("Line")
	if tracerLine then
		tracerLine.Thickness = 1.5
		tracerLine.Color = Color3.fromRGB(50, 185, 255)
		tracerLine.Visible = false
	end

	local skeletonLines = {}
	for i = 1, #SKELETON_PAIRS do
		local line = safeNewDrawing("Line")
		if line then
			line.Thickness = 1.5
			line.Color = Color3.fromRGB(160, 230, 255)
			line.Visible = false
		end
		skeletonLines[i] = line
	end

	local highlight = Instance.new("Highlight")
	highlight.Name = "OceanHub_Highlight"
	highlight.FillColor = Color3.fromRGB(20, 145, 255)
	highlight.OutlineColor = Color3.fromRGB(140, 220, 255)
	highlight.FillTransparency = 0.55
	highlight.OutlineTransparency = 0.1
	highlight.Enabled = false

	local entry = {
		box = espBox,
		nameText = nameText,
		hpText = hpText,
		tracer = tracerLine,
		skeleton = skeletonLines,
		highlight = highlight,
		conn = nil,
	}

	local function hideAll()
		if espBox then espBox.Visible = false end
		if nameText then nameText.Visible = false end
		if hpText then hpText.Visible = false end
		if tracerLine then tracerLine.Visible = false end
		for _, l in ipairs(skeletonLines) do
			if l then l.Visible = false end
		end
		highlight.Enabled = false
	end

	entry.conn = trackConnection(RunService.RenderStepped:Connect(function()
		if isUnloaded or not Config.ESP then
			hideAll()
			return
		end

		local char = player.Character
		local rootPart = char and char:FindFirstChild("HumanoidRootPart")
		local head = char and char:FindFirstChild("Head")
		local hum = char and char:FindFirstChildOfClass("Humanoid")

		-- Highlight toggle
		if char then
			if highlight.Adornee ~= char then
				highlight.Adornee = char
				highlight.Parent = char
			end
			highlight.Enabled = Config.Highlight
		else
			highlight.Enabled = false
		end

		if rootPart and head and hum and hum.Health > 0 then
			local rootPos, rootVisible = Camera:WorldToViewportPoint(rootPart.Position)
			local headPos, headVisible = Camera:WorldToViewportPoint(head.Position + Vector3.new(0, 0.5, 0))

			if espBox then
				if rootVisible and headVisible then
					espBox.PointA = Vector2.new(rootPos.X - 15, rootPos.Y + 30)
					espBox.PointB = Vector2.new(rootPos.X + 15, rootPos.Y + 30)
					espBox.PointC = Vector2.new(headPos.X + 15, headPos.Y)
					espBox.PointD = Vector2.new(headPos.X - 15, headPos.Y)
					espBox.Visible = true
				else
					espBox.Visible = false
				end
			end

			if nameText then
				if Config.ESPPlayerName and headVisible then
					nameText.Text = player.Name
					nameText.Position = Vector2.new(headPos.X, headPos.Y - 18)
					nameText.Visible = true
				else
					nameText.Visible = false
				end
			end

			if hpText then
				if Config.ESPHP and rootVisible then
					local hpVal = math.clamp(math.floor(hum.Health), 0, math.floor(hum.MaxHealth))
					hpText.Text = "HP: " .. tostring(hpVal) .. "/" .. tostring(math.floor(hum.MaxHealth))
					hpText.Position = Vector2.new(rootPos.X, rootPos.Y + 34)
					hpText.Visible = true
				else
					hpText.Visible = false
				end
			end

			if tracerLine then
				if Config.ESPTracer and rootVisible then
					local vp = Camera.ViewportSize
					tracerLine.From = Vector2.new(vp.X / 2, vp.Y)
					tracerLine.To = Vector2.new(rootPos.X, rootPos.Y)
					tracerLine.Visible = true
				else
					tracerLine.Visible = false
				end
			end

			for idx, pair in ipairs(SKELETON_PAIRS) do
				local line = skeletonLines[idx]
				if line then
					if Config.ESPSkeleton then
						local pA = char:FindFirstChild(pair[1])
						local pB = char:FindFirstChild(pair[2])
						if pA and pB and pA:IsA("BasePart") and pB:IsA("BasePart") then
							local posA, visA = Camera:WorldToViewportPoint(pA.Position)
							local posB, visB = Camera:WorldToViewportPoint(pB.Position)
							if visA and visB then
								line.From = Vector2.new(posA.X, posA.Y)
								line.To = Vector2.new(posB.X, posB.Y)
								line.Visible = true
							else
								line.Visible = false
							end
						else
							line.Visible = false
						end
					else
						line.Visible = false
					end
				end
			end
		else
			hideAll()
		end
	end))

	espList[player.Name] = entry
end

local function removeESP(playerName)
	local entry = espList[playerName]
	if entry then
		if entry.conn then
			pcall(function() entry.conn:Disconnect() end)
		end
		if entry.box then pcall(function() entry.box:Remove() end) end
		if entry.nameText then pcall(function() entry.nameText:Remove() end) end
		if entry.hpText then pcall(function() entry.hpText:Remove() end) end
		if entry.tracer then pcall(function() entry.tracer:Remove() end) end
		for _, l in ipairs(entry.skeleton) do
			if l then pcall(function() l:Remove() end) end
		end
		if entry.highlight then pcall(function() entry.highlight:Destroy() end) end
		espList[playerName] = nil
	end
end

for _, player in pairs(Players:GetPlayers()) do
	createESP(player)
end

trackConnection(Players.PlayerAdded:Connect(function(player)
	createESP(player)
end))

trackConnection(Players.PlayerRemoving:Connect(function(player)
	removeESP(player.Name)
	if player.Character then
		local hrp = player.Character:FindFirstChild("HumanoidRootPart")
		if hrp then
			originalSizes[hrp] = nil
		end
	end
end))

-- ==========================================
-- CHARACTER MODS (WALKSPEED, JUMPHEIGHT, INF JUMP, NOCLIP)
-- ==========================================
local function applyCharacterStats()
	if isUnloaded then
		return
	end
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = Config.WalkSpeed
		if hum.UseJumpPower then
			hum.JumpPower = Config.JumpHeight
		else
			hum.JumpHeight = Config.JumpHeight
		end
	end
end

trackConnection(RunService.Heartbeat:Connect(function()
	if isUnloaded then
		return
	end
	applyCharacterStats()
end))

trackConnection(UserInputService.JumpRequest:Connect(function()
	if isUnloaded or not Config.InfiniteJump then
		return
	end
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		hum:ChangeState(Enum.HumanoidStateType.Jumping)
	end
end))

trackConnection(RunService.Stepped:Connect(function()
	if isUnloaded or not Config.Noclip then
		return
	end
	local char = LocalPlayer.Character
	if char then
		for _, part in pairs(char:GetDescendants()) do
			if part:IsA("BasePart") then
				part.CanCollide = false
			end
		end
	end
end))

-- ==========================================
-- CUSTOM UI CONSTRUCTION: Ocean Hub | RIVALS | update 1
-- ==========================================
local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(0, 620, 0, 410)
MainFrame.Position = UDim2.new(0.5, -310, 0.5, -205)
MainFrame.BackgroundColor3 = Color3.fromRGB(12, 21, 34)
MainFrame.BorderSizePixel = 0
MainFrame.Active = true
MainFrame.Draggable = true
MainFrame.Parent = ScreenGui

local MainCorner = Instance.new("UICorner")
MainCorner.CornerRadius = UDim.new(0, 10)
MainCorner.Parent = MainFrame

local MainStroke = Instance.new("UIStroke")
MainStroke.Color = Color3.fromRGB(36, 125, 200)
MainStroke.Thickness = 1.5
MainStroke.Parent = MainFrame

-- Top Bar
local TopBar = Instance.new("Frame")
TopBar.Name = "TopBar"
TopBar.Size = UDim2.new(1, 0, 0, 42)
TopBar.BackgroundColor3 = Color3.fromRGB(17, 31, 50)
TopBar.BorderSizePixel = 0
TopBar.Parent = MainFrame

local TopCorner = Instance.new("UICorner")
TopCorner.CornerRadius = UDim.new(0, 10)
TopCorner.Parent = TopBar

local TitleLabel = Instance.new("TextLabel")
TitleLabel.Size = UDim2.new(1, -24, 1, 0)
TitleLabel.Position = UDim2.new(0, 14, 0, 0)
TitleLabel.BackgroundTransparency = 1
TitleLabel.Font = Enum.Font.GothamBold
TitleLabel.TextSize = 15
TitleLabel.TextColor3 = Color3.fromRGB(130, 215, 255)
TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
TitleLabel.Text = UI_NAME
TitleLabel.Parent = TopBar

-- Left Tab Sidebar
local TabSidebar = Instance.new("Frame")
TabSidebar.Name = "TabSidebar"
TabSidebar.Size = UDim2.new(0, 145, 1, -42)
TabSidebar.Position = UDim2.new(0, 0, 0, 42)
TabSidebar.BackgroundColor3 = Color3.fromRGB(14, 25, 40)
TabSidebar.BorderSizePixel = 0
TabSidebar.Parent = MainFrame

local TabListLayout = Instance.new("UIListLayout")
TabListLayout.Padding = UDim.new(0, 6)
TabListLayout.Parent = TabSidebar

local TabPad = Instance.new("UIPadding")
TabPad.PaddingTop = UDim.new(0, 10)
TabPad.PaddingLeft = UDim.new(0, 8)
TabPad.PaddingRight = UDim.new(0, 8)
TabPad.Parent = TabSidebar

-- Content Area
local ContentArea = Instance.new("Frame")
ContentArea.Name = "ContentArea"
ContentArea.Size = UDim2.new(1, -145, 1, -42)
ContentArea.Position = UDim2.new(0, 145, 0, 42)
ContentArea.BackgroundTransparency = 1
ContentArea.Parent = MainFrame

local Tabs = {}
local TabButtons = {}

local function createTabPage(tabName)
	local page = Instance.new("ScrollingFrame")
	page.Name = tabName .. "_Page"
	page.Size = UDim2.new(1, -16, 1, -16)
	page.Position = UDim2.new(0, 8, 0, 8)
	page.BackgroundTransparency = 1
	page.ScrollBarThickness = 4
	page.ScrollBarImageColor3 = Color3.fromRGB(50, 150, 230)
	page.CanvasSize = UDim2.new(0, 0, 0, 0)
	page.AutomaticCanvasSize = Enum.AutomaticSize.Y
	page.Visible = false
	page.Parent = ContentArea

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.Parent = page

	local btn = Instance.new("TextButton")
	btn.Name = tabName .. "_Btn"
	btn.Size = UDim2.new(1, 0, 0, 34)
	btn.BackgroundColor3 = Color3.fromRGB(22, 40, 64)
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamSemibold
	btn.TextSize = 13
	btn.TextColor3 = Color3.fromRGB(190, 215, 235)
	btn.Text = tabName
	btn.Parent = TabSidebar

	local btnCorner = Instance.new("UICorner")
	btnCorner.CornerRadius = UDim.new(0, 6)
	btnCorner.Parent = btn

	btn.MouseButton1Click:Connect(function()
		for name, p in pairs(Tabs) do
			p.Visible = (name == tabName)
		end
		for name, b in pairs(TabButtons) do
			if name == tabName then
				b.BackgroundColor3 = Color3.fromRGB(38, 120, 195)
				b.TextColor3 = Color3.fromRGB(255, 255, 255)
			else
				b.BackgroundColor3 = Color3.fromRGB(22, 40, 64)
				b.TextColor3 = Color3.fromRGB(190, 215, 235)
			end
		end
	end)

	Tabs[tabName] = page
	TabButtons[tabName] = btn
	return page
end

local function createSectionHeader(parent, text)
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 0, 24)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.TextColor3 = Color3.fromRGB(95, 195, 255)
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = string.upper(text)
	lbl.Parent = parent
end

local function createToggle(parent, labelText, initialState, onChanged)
	local state = initialState
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, 0, 0, 34)
	frame.BackgroundColor3 = Color3.fromRGB(19, 35, 56)
	frame.BorderSizePixel = 0
	frame.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -74, 1, 0)
	lbl.Position = UDim2.new(0, 10, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Gotham
	lbl.TextSize = 13
	lbl.TextColor3 = Color3.fromRGB(230, 240, 250)
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = labelText
	lbl.Parent = frame

	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Size = UDim2.new(0, 54, 0, 22)
	toggleBtn.Position = UDim2.new(1, -62, 0.5, -11)
	toggleBtn.BorderSizePixel = 0
	toggleBtn.Font = Enum.Font.GothamBold
	toggleBtn.TextSize = 11
	toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	toggleBtn.Parent = frame

	local tCorner = Instance.new("UICorner")
	tCorner.CornerRadius = UDim.new(0, 5)
	tCorner.Parent = toggleBtn

	local function renderToggle()
		if state then
			toggleBtn.BackgroundColor3 = Color3.fromRGB(35, 155, 235)
			toggleBtn.Text = "ON"
		else
			toggleBtn.BackgroundColor3 = Color3.fromRGB(65, 75, 90)
			toggleBtn.Text = "OFF"
		end
	end
	renderToggle()

	toggleBtn.MouseButton1Click:Connect(function()
		state = not state
		renderToggle()
		if onChanged then
			onChanged(state)
		end
		notify(labelText, state and "Enabled" or "Disabled", 1.8)
	end)
end

local function createSlider(parent, labelText, minVal, maxVal, defaultVal, onChanged)
	local val = math.clamp(defaultVal, minVal, maxVal)
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, 0, 0, 48)
	frame.BackgroundColor3 = Color3.fromRGB(19, 35, 56)
	frame.BorderSizePixel = 0
	frame.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, -16, 0, 20)
	lbl.Position = UDim2.new(0, 10, 0, 4)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Gotham
	lbl.TextSize = 12
	lbl.TextColor3 = Color3.fromRGB(225, 238, 248)
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = labelText .. ": " .. tostring(math.floor(val * 10) / 10)
	lbl.Parent = frame

	local track = Instance.new("TextButton")
	track.Size = UDim2.new(1, -20, 0, 10)
	track.Position = UDim2.new(0, 10, 0, 29)
	track.BackgroundColor3 = Color3.fromRGB(32, 52, 78)
	track.BorderSizePixel = 0
	track.Text = ""
	track.AutoButtonColor = false
	track.Parent = frame

	local tCorner = Instance.new("UICorner")
	tCorner.CornerRadius = UDim.new(1, 0)
	tCorner.Parent = track

	local fill = Instance.new("Frame")
	fill.Size = UDim2.new((val - minVal) / (maxVal - minVal), 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(45, 165, 245)
	fill.BorderSizePixel = 0
	fill.Parent = track

	local fCorner = Instance.new("UICorner")
	fCorner.CornerRadius = UDim.new(1, 0)
	fCorner.Parent = fill

	local dragging = false

	local function updateFromInput(inputX)
		local rel = math.clamp((inputX - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X), 0, 1)
		local raw = minVal + (maxVal - minVal) * rel
		if maxVal - minVal >= 50 then
			val = math.floor(raw + 0.5)
		else
			val = math.floor(raw * 10 + 0.5) / 10
		end
		fill.Size = UDim2.new((val - minVal) / (maxVal - minVal), 0, 1, 0)
		lbl.Text = labelText .. ": " .. tostring(val)
		if onChanged then
			onChanged(val)
		end
	end

	track.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = true
			updateFromInput(input.Position.X)
		end
	end)

	track.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging = false
		end
	end)

	trackConnection(UserInputService.InputChanged:Connect(function(input)
		if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
			updateFromInput(input.Position.X)
		end
	end))
end

local function createTextBox(parent, labelText, defaultText, onChanged)
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(1, 0, 0, 38)
	frame.BackgroundColor3 = Color3.fromRGB(19, 35, 56)
	frame.BorderSizePixel = 0
	frame.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = frame

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(0.45, -10, 1, 0)
	lbl.Position = UDim2.new(0, 10, 0, 0)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.Gotham
	lbl.TextSize = 12
	lbl.TextColor3 = Color3.fromRGB(225, 238, 248)
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = labelText
	lbl.Parent = frame

	local box = Instance.new("TextBox")
	box.Size = UDim2.new(0.52, -10, 0, 26)
	box.Position = UDim2.new(0.46, 0, 0.5, -13)
	box.BackgroundColor3 = Color3.fromRGB(28, 48, 74)
	box.BorderSizePixel = 0
	box.Font = Enum.Font.Gotham
	box.TextSize = 12
	box.TextColor3 = Color3.fromRGB(255, 255, 255)
	box.ClearTextOnFocus = false
	box.Text = tostring(defaultText)
	box.Parent = frame

	local bCorner = Instance.new("UICorner")
	bCorner.CornerRadius = UDim.new(0, 5)
	bCorner.Parent = box

	box.FocusLost:Connect(function()
		local cleaned = string.gsub(box.Text, "%D", "")
		if cleaned == "" then
			cleaned = tostring(defaultText)
		end
		box.Text = cleaned
		if onChanged then
			onChanged(cleaned)
		end
		notify(labelText, "Set to " .. cleaned, 1.8)
	end)
end

local function createButton(parent, btnText, accentColor, onClick)
	local btn = Instance.new("TextButton")
	btn.Size = UDim2.new(1, 0, 0, 36)
	btn.BackgroundColor3 = accentColor or Color3.fromRGB(35, 135, 215)
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 13
	btn.TextColor3 = Color3.fromRGB(255, 255, 255)
	btn.Text = btnText
	btn.Parent = parent

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = btn

	btn.MouseButton1Click:Connect(function()
		if onClick then
			onClick()
		end
	end)
end

-- ==========================================
-- POPULATE TABS
-- ==========================================
-- Tab 1: Aim & Hitbox
local tab1 = createTabPage("Tab 1")
createSectionHeader(tab1, "section 1: aim")
createToggle(tab1, "aimbot ( moves the camera to the nearest player )", Config.Aimbot, function(v)
	Config.Aimbot = v
end)
createSlider(tab1, "smoothness", 0, 100, Config.Smoothness, function(v)
	Config.Smoothness = v
end)
createToggle(tab1, "silent aim", Config.SilentAim, function(v)
	Config.SilentAim = v
end)
createSlider(tab1, "camera range ( fov )", 100, 1000, Config.FOVRange, function(v)
	Config.FOVRange = v
end)
createToggle(tab1, "dont show fov circle", Config.HideFOVCircle, function(v)
	Config.HideFOVCircle = v
end)

createSectionHeader(tab1, "section 2: hitbox")
createToggle(tab1, "hitbox expander", Config.HitboxExpander, function(v)
	Config.HitboxExpander = v
	refreshAllHitboxes()
end)
createSlider(tab1, "increase multiplier", 1, 100, Config.HitboxMultiplier, function(v)
	Config.HitboxMultiplier = v
	refreshAllHitboxes()
end)

-- Tab 2: Visuals
local tab2 = createTabPage("Tab 2")
createSectionHeader(tab2, "visuals")
createToggle(tab2, "esp", Config.ESP, function(v)
	Config.ESP = v
end)
createToggle(tab2, "highlight", Config.Highlight, function(v)
	Config.Highlight = v
end)

createSectionHeader(tab2, "esp options")
createToggle(tab2, "playername", Config.ESPPlayerName, function(v)
	Config.ESPPlayerName = v
end)
createToggle(tab2, "tracer", Config.ESPTracer, function(v)
	Config.ESPTracer = v
end)
createToggle(tab2, "skeleton", Config.ESPSkeleton, function(v)
	Config.ESPSkeleton = v
end)
createToggle(tab2, "hp", Config.ESPHP, function(v)
	Config.ESPHP = v
end)

createSectionHeader(tab2, "notifications")
createToggle(tab2, "notifications", Config.Notifications, function(v)
	Config.Notifications = v
end)

-- Tab 3: Character
local tab3 = createTabPage("Tab 3")
createSectionHeader(tab3, "character")
createSlider(tab3, "walkspeed", 0, 1000, Config.WalkSpeed, function(v)
	Config.WalkSpeed = v
	applyCharacterStats()
end)
createSlider(tab3, "jumpheight", 0, 1000, Config.JumpHeight, function(v)
	Config.JumpHeight = v
	applyCharacterStats()
end)
createToggle(tab3, "infinite jump", Config.InfiniteJump, function(v)
	Config.InfiniteJump = v
end)
createToggle(tab3, "noclip", Config.Noclip, function(v)
	Config.Noclip = v
end)

-- Tab 4: UI
local tab4 = createTabPage("Tab 4")
createSectionHeader(tab4, "ui")
createToggle(tab4, "audio player", Config.AudioPlayer, function(v)
	Config.AudioPlayer = v
	updateAudioState()
end)
createTextBox(tab4, "songid", Config.SongId, function(v)
	Config.SongId = v
	updateAudioState()
end)
createToggle(tab4, "mute all audio", Config.MuteAllAudio, function(v)
	Config.MuteAllAudio = v
	updateAudioState()
end)

createButton(tab4, "unload ui", Color3.fromRGB(185, 45, 55), function()
	if isUnloaded then
		return
	end
	isUnloaded = true

	-- Restore hitboxes
	for hrp, size in pairs(originalSizes) do
		if hrp and hrp.Parent then
			pcall(function()
				hrp.Size = size
				hrp.Transparency = 1
			end)
		end
	end

	-- Restore character movement defaults
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		if originalWalkSpeed then
			hum.WalkSpeed = originalWalkSpeed
		end
		if originalJumpHeight then
			if hum.UseJumpPower then
				hum.JumpPower = originalJumpHeight
			else
				hum.JumpHeight = originalJumpHeight
			end
		end
	end

	-- Remove ESP drawings & highlights
	for name in pairs(espList) do
		removeESP(name)
	end

	-- Restore audio & destroy audio folder
	pcall(function()
		SoundService.Volume = 1
	end)
	if AudioFolder and AudioFolder.Parent then
		AudioFolder:Destroy()
	end

	-- Disconnect all tracked connections
	for _, conn in ipairs(Connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(Connections)

	-- Destroy UI
	if ScreenGui and ScreenGui.Parent then
		ScreenGui:Destroy()
	end
end)

-- Select Tab 1 by default
TabButtons["Tab 1"].BackgroundColor3 = Color3.fromRGB(38, 120, 195)
TabButtons["Tab 1"].TextColor3 = Color3.fromRGB(255, 255, 255)
Tabs["Tab 1"].Visible = true

-- Start audio if enabled by default
updateAudioState()

print("Ocean Hub | RIVALS | update 1 loaded successfully.")