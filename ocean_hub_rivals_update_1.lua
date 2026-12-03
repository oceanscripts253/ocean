-- Ocean Hub | RIVALS | update 1
-- Built on the Ocean Hub Reference UI layout, theme, FPS/Ping pill, and notification system.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Stats = game:GetService("Stats")

local Camera = Workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait()
    LocalPlayer = Players.LocalPlayer
end

local function refreshCamera()
    Camera = Workspace.CurrentCamera or Camera
end

Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(refreshCamera)

local function getGuiParent()
    local ok, cg = pcall(function()
        return game:GetService("CoreGui")
    end)
    if ok and cg then
        local testFolder = Instance.new("Folder")
        local parentOk = pcall(function()
            testFolder.Parent = cg
        end)
        if parentOk then
            testFolder:Destroy()
            return cg
        end
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local guiParent = getGuiParent()
if guiParent:FindFirstChild("OceanHubRivalsUI") then
    guiParent.OceanHubRivalsUI:Destroy()
end
if guiParent:FindFirstChild("OceanHubReferenceUI") then
    guiParent.OceanHubReferenceUI:Destroy()
end

-- Theme & State Configuration
local Theme = {
    Bg = Color3.fromRGB(10, 22, 38),
    Header = Color3.fromRGB(13, 30, 52),
    TabBar = Color3.fromRGB(12, 26, 45),
    Card = Color3.fromRGB(16, 36, 62),
    Accent = Color3.fromRGB(0, 168, 232),
    AccentDark = Color3.fromRGB(0, 119, 182),
    Text = Color3.fromRGB(235, 246, 255),
    SubText = Color3.fromRGB(144, 180, 210),
    Danger = Color3.fromRGB(210, 45, 55),
}

local Config = {
    AimbotEnabled = true,
    Smoothness = 25, -- 0 to 100
    SilentAimEnabled = false,
    HitChance = 67, -- 0 to 100 (%)
    FovRange = 250, -- 100 to 1000
    HideFovCircle = true,
    WallCheckEnabled = true,
    TargetPart = "Random", -- "Head", "HRP", "Random"

    HitboxMultiplierEnabled = true,
    HitboxMultiplier = 25, -- 1 to 100

    EspEnabled = true,
    EspPlayerName = true,
    EspTracer = true,
    EspSkeleton = true,
    EspHp = true,

    NotificationsEnabled = true,
    NotificationSide = "Right",

    WalkSpeedValue = 16,
    JumpHeightValue = 7.2,
    InfiniteJumpEnabled = false,
    NoclipEnabled = false,

    AudioPlayerEnabled = true,
    SongId = "1846088038", -- Calm Christmas / holiday ambient track ID
    MuteAllAudio = false,
}

local DefaultCharacterValues = {
    WalkSpeed = 16,
    JumpHeight = 7.2,
}

do
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        DefaultCharacterValues.WalkSpeed = hum.WalkSpeed
        if hum.UseJumpPower then
            DefaultCharacterValues.JumpHeight = hum.JumpPower
        else
            DefaultCharacterValues.JumpHeight = hum.JumpHeight
        end
    end
    Config.WalkSpeedValue = DefaultCharacterValues.WalkSpeed
    Config.JumpHeightValue = DefaultCharacterValues.JumpHeight
end

local Connections = {}
local Unloaded = false
local EspVisuals = {}
local OriginalHitboxSizes = {}
local TrackedHealthConnections = {}
local LastNotifiedHp = {}

local function addConnection(conn)
    if conn then
        table.insert(Connections, conn)
    end
    return conn
end

local function makeDraggable(dragHandle, targetFrame)
    local dragging = false
    local dragInput, dragStart, startPos

    addConnection(dragHandle.InputBegan:Connect(function(input)
        if Unloaded then
            return
        end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = targetFrame.Position

            local endConn
            endConn = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                    if endConn then
                        endConn:Disconnect()
                    end
                end
            end)
            addConnection(endConn)
        end
    end))

    addConnection(dragHandle.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            dragInput = input
        end
    end))

    addConnection(UserInputService.InputChanged:Connect(function(input)
        if dragging and input == dragInput and not Unloaded then
            local delta = input.Position - dragStart
            targetFrame.Position = UDim2.new(
                startPos.X.Scale,
                startPos.X.Offset + delta.X,
                startPos.Y.Scale,
                startPos.Y.Offset + delta.Y
            )
        end
    end))
end

-- ScreenGui & Top-Center FPS / Ping Counter
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "OceanHubRivalsUI"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
ScreenGui.Parent = guiParent

local StatsPill = Instance.new("Frame")
StatsPill.Name = "FpsPingPill"
StatsPill.Size = UDim2.new(0, 180, 0, 26)
StatsPill.Position = UDim2.new(0.5, -90, 0, 8)
StatsPill.BackgroundColor3 = Theme.Bg
StatsPill.BackgroundTransparency = 0.15
StatsPill.BorderSizePixel = 0
StatsPill.Parent = ScreenGui

local pillCorner = Instance.new("UICorner")
pillCorner.CornerRadius = UDim.new(0, 8)
pillCorner.Parent = StatsPill

local pillStroke = Instance.new("UIStroke")
pillStroke.Color = Theme.Accent
pillStroke.Thickness = 1
pillStroke.Parent = StatsPill

local statsLabel = Instance.new("TextLabel")
statsLabel.Size = UDim2.new(1, 0, 1, 0)
statsLabel.BackgroundTransparency = 1
statsLabel.Font = Enum.Font.GothamBold
statsLabel.TextSize = 12
statsLabel.TextColor3 = Theme.Text
statsLabel.Text = "FPS: 60 | Ping: 45ms"
statsLabel.Parent = StatsPill

makeDraggable(StatsPill, StatsPill)

do
    local frameCount = 0
    local lastSampleTick = tick()
    addConnection(RunService.RenderStepped:Connect(function()
        if Unloaded then
            return
        end
        frameCount = frameCount + 1
        local now = tick()
        if now - lastSampleTick >= 0.5 then
            local fps = math.floor(frameCount / (now - lastSampleTick) + 0.5)
            frameCount = 0
            lastSampleTick = now

            local pingMs = 0
            pcall(function()
                pingMs = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue())
            end)
            if pingMs <= 0 then
                pcall(function()
                    pingMs = math.floor(LocalPlayer:GetNetworkPing() * 1000)
                end)
            end
            statsLabel.Text = string.format("FPS: %d | Ping: %dms", fps, math.max(0, pingMs))
        end
    end))
end

-- Notification System
local NotifContainer = Instance.new("Frame")
NotifContainer.Name = "NotifContainer"
NotifContainer.BackgroundTransparency = 1
NotifContainer.Size = UDim2.new(0, 260, 1, -40)
NotifContainer.Position = UDim2.new(1, -272, 0, 20)
NotifContainer.Parent = ScreenGui

local NotifLayout = Instance.new("UIListLayout")
NotifLayout.Padding = UDim.new(0, 8)
NotifLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
NotifLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
NotifLayout.SortOrder = Enum.SortOrder.LayoutOrder
NotifLayout.Parent = NotifContainer

local function updateNotifSide()
    if Config.NotificationSide == "Left" then
        NotifContainer.Position = UDim2.new(0, 12, 0, 20)
        NotifLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
    else
        NotifContainer.Position = UDim2.new(1, -272, 0, 20)
        NotifLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
    end
end

local function notifyUser(title, message, ignoreToggle)
    if Unloaded then
        return
    end
    if not Config.NotificationsEnabled and not ignoreToggle then
        return
    end
    updateNotifSide()

    local card = Instance.new("Frame")
    card.Size = UDim2.new(1, 0, 0, 58)
    card.BackgroundColor3 = Theme.Header
    card.BackgroundTransparency = 1
    card.BorderSizePixel = 0
    card.ClipsDescendants = true
    card.Parent = NotifContainer

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 8)
    corner.Parent = card

    local stroke = Instance.new("UIStroke")
    stroke.Color = Theme.Accent
    stroke.Thickness = 1.2
    stroke.Transparency = 1
    stroke.Parent = card

    local titleLbl = Instance.new("TextLabel")
    titleLbl.Size = UDim2.new(1, -16, 0, 20)
    titleLbl.Position = UDim2.new(0, 10, 0, 5)
    titleLbl.BackgroundTransparency = 1
    titleLbl.Font = Enum.Font.GothamBold
    titleLbl.TextSize = 13
    titleLbl.TextColor3 = Theme.Accent
    titleLbl.TextXAlignment = Enum.TextXAlignment.Left
    titleLbl.Text = tostring(title)
    titleLbl.TextTransparency = 1
    titleLbl.Parent = card

    local bodyLbl = Instance.new("TextLabel")
    bodyLbl.Size = UDim2.new(1, -16, 0, 26)
    bodyLbl.Position = UDim2.new(0, 10, 0, 24)
    bodyLbl.BackgroundTransparency = 1
    bodyLbl.Font = Enum.Font.Gotham
    bodyLbl.TextSize = 12
    bodyLbl.TextColor3 = Theme.Text
    bodyLbl.TextXAlignment = Enum.TextXAlignment.Left
    bodyLbl.TextWrapped = true
    bodyLbl.Text = tostring(message)
    bodyLbl.TextTransparency = 1
    bodyLbl.Parent = card

    local timerLine = Instance.new("Frame")
    timerLine.Name = "TimerLine"
    timerLine.Size = UDim2.new(1, 0, 0, 3)
    timerLine.Position = UDim2.new(0, 0, 1, -3)
    timerLine.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
    timerLine.BorderSizePixel = 0
    timerLine.Parent = card

    TweenService:Create(card, TweenInfo.new(0.2), { BackgroundTransparency = 0.08 }):Play()
    TweenService:Create(stroke, TweenInfo.new(0.2), { Transparency = 0 }):Play()
    TweenService:Create(titleLbl, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()
    TweenService:Create(bodyLbl, TweenInfo.new(0.2), { TextTransparency = 0 }):Play()

    local lineTween = TweenService:Create(timerLine, TweenInfo.new(2, Enum.EasingStyle.Linear), { Size = UDim2.new(0, 0, 0, 3) })
    lineTween:Play()

    task.delay(2, function()
        if not card or not card.Parent then
            return
        end
        local outTween = TweenService:Create(card, TweenInfo.new(0.2), { BackgroundTransparency = 1 })
        TweenService:Create(stroke, TweenInfo.new(0.2), { Transparency = 1 }):Play()
        TweenService:Create(titleLbl, TweenInfo.new(0.2), { TextTransparency = 1 }):Play()
        TweenService:Create(bodyLbl, TweenInfo.new(0.2), { TextTransparency = 1 }):Play()
        outTween:Play()
        outTween.Completed:Wait()
        if card and card.Parent then
            card:Destroy()
        end
    end)
end

local function notifyOptionChange(optionName, stateValue)
    local stateText = (typeof(stateValue) == "boolean") and (stateValue and "ON" or "OFF") or tostring(stateValue)
    notifyUser("Ocean Hub", string.format("%s: %s", optionName, stateText))
end

-- Main Window & UI Builders
local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(0, 470, 0, 360)
MainFrame.Position = UDim2.new(0.5, -235, 0.5, -180)
MainFrame.BackgroundColor3 = Theme.Bg
MainFrame.BorderSizePixel = 0
MainFrame.ClipsDescendants = true
MainFrame.Parent = ScreenGui

local UIScaleObj = Instance.new("UIScale")
UIScaleObj.Scale = 1
UIScaleObj.Parent = MainFrame

local MainCorner = Instance.new("UICorner")
MainCorner.CornerRadius = UDim.new(0, 10)
MainCorner.Parent = MainFrame

local MainStroke = Instance.new("UIStroke")
MainStroke.Color = Theme.Accent
MainStroke.Thickness = 1.4
MainStroke.Parent = MainFrame

local TopBar = Instance.new("Frame")
TopBar.Name = "TopBar"
TopBar.Size = UDim2.new(1, 0, 0, 34)
TopBar.BackgroundColor3 = Theme.Header
TopBar.BorderSizePixel = 0
TopBar.Parent = MainFrame

local TitleLbl = Instance.new("TextLabel")
TitleLbl.Size = UDim2.new(1, -60, 1, 0)
TitleLbl.Position = UDim2.new(0, 12, 0, 0)
TitleLbl.BackgroundTransparency = 1
TitleLbl.Font = Enum.Font.GothamBold
TitleLbl.TextSize = 14
TitleLbl.TextColor3 = Theme.Text
TitleLbl.TextXAlignment = Enum.TextXAlignment.Left
TitleLbl.Text = "Ocean Hub | RIVALS | update 1"
TitleLbl.Parent = TopBar

local MinBtn = Instance.new("TextButton")
MinBtn.Name = "MinimizeBtn"
MinBtn.Size = UDim2.new(0, 26, 0, 24)
MinBtn.Position = UDim2.new(1, -32, 0, 5)
MinBtn.BackgroundColor3 = Theme.AccentDark
MinBtn.Font = Enum.Font.GothamBold
MinBtn.TextSize = 15
MinBtn.TextColor3 = Theme.Text
MinBtn.Text = "–"
MinBtn.BorderSizePixel = 0
MinBtn.Parent = TopBar

local minCorner = Instance.new("UICorner")
minCorner.CornerRadius = UDim.new(0, 6)
minCorner.Parent = MinBtn

makeDraggable(TopBar, MainFrame)

local SquareToggle = Instance.new("TextButton")
SquareToggle.Name = "OceanSquareToggle"
SquareToggle.Size = UDim2.new(0, 44, 0, 44)
SquareToggle.Position = UDim2.new(1, -54, 0.5, -22)
SquareToggle.BackgroundColor3 = Theme.Header
SquareToggle.Font = Enum.Font.GothamBold
SquareToggle.TextSize = 12
SquareToggle.TextColor3 = Theme.Accent
SquareToggle.Text = "OH"
SquareToggle.Visible = false
SquareToggle.BorderSizePixel = 0
SquareToggle.Parent = ScreenGui

local sqCorner = Instance.new("UICorner")
sqCorner.CornerRadius = UDim.new(0, 8)
sqCorner.Parent = SquareToggle

local sqStroke = Instance.new("UIStroke")
sqStroke.Color = Theme.Accent
sqStroke.Thickness = 1.5
sqStroke.Parent = SquareToggle

makeDraggable(SquareToggle, SquareToggle)

local function setMinimized(minimized)
    MainFrame.Visible = not minimized
    SquareToggle.Visible = minimized
end

addConnection(MinBtn.MouseButton1Click:Connect(function()
    setMinimized(true)
end))
addConnection(SquareToggle.MouseButton1Click:Connect(function()
    setMinimized(false)
end))

local TabBar = Instance.new("ScrollingFrame")
TabBar.Name = "TabBar"
TabBar.Size = UDim2.new(1, -16, 0, 30)
TabBar.Position = UDim2.new(0, 8, 0, 38)
TabBar.BackgroundColor3 = Theme.TabBar
TabBar.BorderSizePixel = 0
TabBar.ScrollBarThickness = 2
TabBar.CanvasSize = UDim2.new(0, 0, 0, 0)
TabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
TabBar.ScrollingDirection = Enum.ScrollingDirection.X
TabBar.Parent = MainFrame

local tabBarCorner = Instance.new("UICorner")
tabBarCorner.CornerRadius = UDim.new(0, 6)
tabBarCorner.Parent = TabBar

local tabList = Instance.new("UIListLayout")
tabList.FillDirection = Enum.FillDirection.Horizontal
tabList.Padding = UDim.new(0, 4)
tabList.VerticalAlignment = Enum.VerticalAlignment.Center
tabList.SortOrder = Enum.SortOrder.LayoutOrder
tabList.Parent = TabBar

local tabPad = Instance.new("UIPadding")
tabPad.PaddingLeft = UDim.new(0, 4)
tabPad.PaddingRight = UDim.new(0, 4)
tabPad.Parent = TabBar

local PagesHolder = Instance.new("Frame")
PagesHolder.Name = "PagesHolder"
PagesHolder.Size = UDim2.new(1, -16, 1, -84)
PagesHolder.Position = UDim2.new(0, 8, 0, 72)
PagesHolder.BackgroundTransparency = 1
PagesHolder.Parent = MainFrame

local ResizeHandle = Instance.new("TextButton")
ResizeHandle.Name = "ResizeHandle"
ResizeHandle.Size = UDim2.new(0, 16, 0, 16)
ResizeHandle.Position = UDim2.new(1, -16, 1, -16)
ResizeHandle.BackgroundColor3 = Theme.AccentDark
ResizeHandle.Text = "◢"
ResizeHandle.TextSize = 10
ResizeHandle.TextColor3 = Theme.Text
ResizeHandle.BorderSizePixel = 0
ResizeHandle.Parent = MainFrame

do
    local resizing = false
    local startMouse, startSize
    addConnection(ResizeHandle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            resizing = true
            startMouse = input.Position
            startSize = MainFrame.Size
            local endC
            endC = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    resizing = false
                    if endC then
                        endC:Disconnect()
                    end
                end
            end)
            addConnection(endC)
        end
    end))
    addConnection(UserInputService.InputChanged:Connect(function(input)
        if resizing and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - startMouse
            local newW = math.clamp(startSize.X.Offset + delta.X, 360, 760)
            local newH = math.clamp(startSize.Y.Offset + delta.Y, 260, 620)
            MainFrame.Size = UDim2.new(0, newW, 0, newH)
        end
    end))
end

local Tabs = {}
local TabButtons = {}

local function selectTab(name)
    for tabName, page in pairs(Tabs) do
        page.Visible = (tabName == name)
    end
    for tabName, btn in pairs(TabButtons) do
        if tabName == name then
            btn.BackgroundColor3 = Theme.Accent
            btn.TextColor3 = Color3.fromRGB(8, 18, 30)
        else
            btn.BackgroundColor3 = Theme.Card
            btn.TextColor3 = Theme.SubText
        end
    end
end

local function createTab(name, order)
    local btn = Instance.new("TextButton")
    btn.Name = name .. "TabBtn"
    btn.LayoutOrder = order
    btn.Size = UDim2.new(0, 96, 0, 22)
    btn.BackgroundColor3 = Theme.Card
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 11
    btn.TextColor3 = Theme.SubText
    btn.Text = name
    btn.BorderSizePixel = 0
    btn.Parent = TabBar

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 5)
    corner.Parent = btn

    local page = Instance.new("ScrollingFrame")
    page.Name = name .. "Page"
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.BorderSizePixel = 0
    page.ScrollBarThickness = 3
    page.ScrollBarImageColor3 = Theme.Accent
    page.CanvasSize = UDim2.new(0, 0, 0, 0)
    page.AutomaticCanvasSize = Enum.AutomaticSize.Y
    page.Visible = false
    page.Parent = PagesHolder

    local layout = Instance.new("UIListLayout")
    layout.Padding = UDim.new(0, 6)
    layout.SortOrder = Enum.SortOrder.LayoutOrder
    layout.Parent = page

    local pad = Instance.new("UIPadding")
    pad.PaddingBottom = UDim.new(0, 10)
    pad.PaddingRight = UDim.new(0, 4)
    pad.Parent = page

    Tabs[name] = page
    TabButtons[name] = btn

    addConnection(btn.MouseButton1Click:Connect(function()
        selectTab(name)
    end))

    return page
end

local function addSectionHeader(parent, sectionTitle)
    local headerFrame = Instance.new("Frame")
    headerFrame.Size = UDim2.new(1, 0, 0, 22)
    headerFrame.BackgroundTransparency = 1
    headerFrame.Parent = parent

    local label = Instance.new("TextLabel")
    label.Size = UDim2.new(1, -8, 1, 0)
    label.Position = UDim2.new(0, 4, 0, 0)
    label.BackgroundTransparency = 1
    label.Font = Enum.Font.GothamBold
    label.TextSize = 11
    label.TextColor3 = Theme.Accent
    label.TextXAlignment = Enum.TextXAlignment.Left
    label.Text = string.upper(sectionTitle)
    label.Parent = headerFrame

    local divider = Instance.new("Frame")
    divider.Size = UDim2.new(1, 0, 0, 1)
    divider.Position = UDim2.new(0, 0, 1, -1)
    divider.BackgroundColor3 = Theme.AccentDark
    divider.BackgroundTransparency = 0.45
    divider.BorderSizePixel = 0
    divider.Parent = headerFrame
end

local function addToggle(parent, labelText, defaultVal, callback)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 30)
    row.BackgroundColor3 = Theme.Card
    row.BorderSizePixel = 0
    row.Parent = parent

    local rc = Instance.new("UICorner")
    rc.CornerRadius = UDim.new(0, 6)
    rc.Parent = row

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -66, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 12
    lbl.TextColor3 = Theme.Text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = labelText
    lbl.Parent = row

    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(0, 48, 0, 20)
    btn.Position = UDim2.new(1, -56, 0.5, -10)
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 11
    btn.BorderSizePixel = 0
    btn.Parent = row

    local bc = Instance.new("UICorner")
    bc.CornerRadius = UDim.new(0, 5)
    bc.Parent = btn

    local val = defaultVal
    local function setVal(newVal, suppressCallback)
        val = newVal
        btn.Text = val and "ON" or "OFF"
        btn.BackgroundColor3 = val and Theme.Accent or Color3.fromRGB(30, 50, 75)
        btn.TextColor3 = val and Color3.fromRGB(8, 18, 30) or Theme.SubText
        if callback and not suppressCallback then
            callback(val)
        end
    end

    setVal(defaultVal, true)
    addConnection(btn.MouseButton1Click:Connect(function()
        setVal(not val, false)
    end))
end

local function addSlider(parent, labelText, minVal, maxVal, defaultVal, step, suffix, callback)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 42)
    row.BackgroundColor3 = Theme.Card
    row.BorderSizePixel = 0
    row.Parent = parent

    local rc = Instance.new("UICorner")
    rc.CornerRadius = UDim.new(0, 6)
    rc.Parent = row

    local suffixStr = tostring(suffix or "")

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -20, 0, 18)
    lbl.Position = UDim2.new(0, 10, 0, 3)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 12
    lbl.TextColor3 = Theme.Text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = string.format("%s: %s%s", labelText, tostring(defaultVal), suffixStr)
    lbl.Parent = row

    local trackBg = Instance.new("Frame")
    trackBg.Size = UDim2.new(1, -20, 0, 8)
    trackBg.Position = UDim2.new(0, 10, 0, 26)
    trackBg.BackgroundColor3 = Color3.fromRGB(22, 46, 75)
    trackBg.BorderSizePixel = 0
    trackBg.Parent = row

    local tc = Instance.new("UICorner")
    tc.CornerRadius = UDim.new(1, 0)
    tc.Parent = trackBg

    local span = math.max(maxVal - minVal, 1e-5)
    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(math.clamp((defaultVal - minVal) / span, 0, 1), 0, 1, 0)
    fill.BackgroundColor3 = Theme.Accent
    fill.BorderSizePixel = 0
    fill.Parent = trackBg

    local fc = Instance.new("UICorner")
    fc.CornerRadius = UDim.new(1, 0)
    fc.Parent = fill

    local dragging = false
    local function updateFromX(xPos)
        local rel = math.clamp((xPos - trackBg.AbsolutePosition.X) / math.max(trackBg.AbsoluteSize.X, 1), 0, 1)
        local raw = minVal + (maxVal - minVal) * rel
        local snapped = math.floor((raw / step) + 0.5) * step
        snapped = math.clamp(tonumber(string.format("%.2f", snapped)), minVal, maxVal)
        if step >= 1 then
            snapped = math.floor(snapped + 0.5)
        end
        fill.Size = UDim2.new((snapped - minVal) / span, 0, 1, 0)
        lbl.Text = string.format("%s: %s%s", labelText, tostring(snapped), suffixStr)
        if callback then
            callback(snapped)
        end
    end

    addConnection(trackBg.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            updateFromX(input.Position.X)
        end
    end))
    addConnection(UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            updateFromX(input.Position.X)
        end
    end))
    addConnection(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
end

local function addSelector(parent, labelText, optionsList, defaultOption, callback)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 32)
    row.BackgroundColor3 = Theme.Card
    row.BorderSizePixel = 0
    row.Parent = parent

    local rc = Instance.new("UICorner")
    rc.CornerRadius = UDim.new(0, 6)
    rc.Parent = row

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.45, -10, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 12
    lbl.TextColor3 = Theme.Text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = labelText
    lbl.Parent = row

    local currentIndex = 1
    for i, opt in ipairs(optionsList) do
        if opt == defaultOption then
            currentIndex = i
            break
        end
    end

    local cycleBtn = Instance.new("TextButton")
    cycleBtn.Size = UDim2.new(0.55, -16, 0, 22)
    cycleBtn.Position = UDim2.new(0.45, 6, 0.5, -11)
    cycleBtn.BackgroundColor3 = Theme.AccentDark
    cycleBtn.Font = Enum.Font.GothamBold
    cycleBtn.TextSize = 11
    cycleBtn.TextColor3 = Theme.Text
    cycleBtn.Text = optionsList[currentIndex] .. " ▾"
    cycleBtn.BorderSizePixel = 0
    cycleBtn.Parent = row

    local bc = Instance.new("UICorner")
    bc.CornerRadius = UDim.new(0, 5)
    bc.Parent = cycleBtn

    addConnection(cycleBtn.MouseButton1Click:Connect(function()
        currentIndex = (currentIndex % #optionsList) + 1
        local selected = optionsList[currentIndex]
        cycleBtn.Text = selected .. " ▾"
        if callback then
            callback(selected)
        end
    end))
end

local function addTextBox(parent, labelText, defaultText, placeholderText, callback)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 34)
    row.BackgroundColor3 = Theme.Card
    row.BorderSizePixel = 0
    row.Parent = parent

    local rc = Instance.new("UICorner")
    rc.CornerRadius = UDim.new(0, 6)
    rc.Parent = row

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(0.42, -10, 1, 0)
    lbl.Position = UDim2.new(0, 10, 0, 0)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 12
    lbl.TextColor3 = Theme.Text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = labelText
    lbl.Parent = row

    local box = Instance.new("TextBox")
    box.Size = UDim2.new(0.58, -16, 0, 22)
    box.Position = UDim2.new(0.42, 4, 0.5, -11)
    box.BackgroundColor3 = Color3.fromRGB(22, 46, 75)
    box.BorderSizePixel = 0
    box.Font = Enum.Font.GothamBold
    box.TextSize = 11
    box.TextColor3 = Theme.Text
    box.PlaceholderText = placeholderText or ""
    box.PlaceholderColor3 = Theme.SubText
    box.Text = tostring(defaultText or "")
    box.ClearTextOnFocus = false
    box.Parent = row

    local bc = Instance.new("UICorner")
    bc.CornerRadius = UDim.new(0, 5)
    bc.Parent = box

    addConnection(box.FocusLost:Connect(function(enterPressed)
        if callback then
            callback(box.Text, enterPressed)
        end
    end))

    return box
end

local function addButton(parent, text, bgColor, callback)
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, 0, 0, 30)
    btn.BackgroundColor3 = bgColor or Theme.AccentDark
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 12
    btn.TextColor3 = Theme.Text
    btn.Text = text
    btn.BorderSizePixel = 0
    btn.Parent = parent

    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 6)
    c.Parent = btn

    addConnection(btn.MouseButton1Click:Connect(function()
        if callback then
            callback(btn)
        end
    end))
    return btn
end

-- ============================================================================
-- FEATURE MODULES: COMBAT (WALLCHECK, TARGET PART, HIT CHANCE, AIM & HITBOX)
-- ============================================================================
local hasDrawingApi = (typeof(Drawing) == "table" or typeof(Drawing) == "userdata") and (typeof(Drawing.new) == "function")

local FovCircleDrawing = nil
if hasDrawingApi then
    pcall(function()
        FovCircleDrawing = Drawing.new("Circle")
        FovCircleDrawing.Thickness = 1.5
        FovCircleDrawing.NumSides = 64
        FovCircleDrawing.Color = Theme.Accent
        FovCircleDrawing.Transparency = 0.85
        FovCircleDrawing.Filled = false
        FovCircleDrawing.Visible = false
    end)
end

local function isValidEnemyCharacter(player)
    if player == LocalPlayer then
        return false
    end
    local char = player.Character
    if not char then
        return false
    end
    local hum = char:FindFirstChildOfClass("Humanoid")
    local root = char:FindFirstChild("HumanoidRootPart")
    local head = char:FindFirstChild("Head")
    if not hum or hum.Health <= 0 or not root or not head then
        return false
    end
    return true
end

local function resolveTargetPart(character)
    if not character then
        return nil
    end
    local head = character:FindFirstChild("Head")
    local hrp = character:FindFirstChild("HumanoidRootPart")
    local mode = Config.TargetPart

    if mode == "Head" then
        return head or hrp
    elseif mode == "HRP" then
        return hrp or head
    else
        -- "Random"
        if head and hrp then
            return (math.random(1, 2) == 1) and head or hrp
        end
        return head or hrp
    end
end

local function isPartVisible(targetPart, targetCharacter)
    if not Config.WallCheckEnabled then
        return true
    end
    refreshCamera()
    if not Camera or not targetPart then
        return false
    end

    local origin = Camera.CFrame.Position
    local direction = targetPart.Position - origin

    local rayParams = RaycastParams.new()
    rayParams.FilterType = Enum.RaycastFilterType.Exclude
    local ignoreList = {}
    if LocalPlayer.Character then
        table.insert(ignoreList, LocalPlayer.Character)
    end
    if Camera then
        table.insert(ignoreList, Camera)
    end
    rayParams.FilterDescendantsInstances = ignoreList
    rayParams.IgnoreWater = true

    local result = Workspace:Raycast(origin, direction, rayParams)
    if not result then
        return true
    end
    if targetCharacter and result.Instance and result.Instance:IsDescendantOf(targetCharacter) then
        return true
    end
    return false
end

local function passesHitChance()
    if Config.HitChance >= 100 then
        return true
    end
    if Config.HitChance <= 0 then
        return false
    end
    return (math.random(1, 100) <= Config.HitChance)
end

-- Nearest target part by 3D distance (preserving reference silent-aim logic + wallcheck)
local function getNearestTargetPart()
    local localChar = LocalPlayer.Character
    local localRoot = localChar and localChar:FindFirstChild("HumanoidRootPart")
    if not localRoot then
        return nil, nil
    end

    local closestPlayer = nil
    local shortestDistance = math.huge

    for _, player in ipairs(Players:GetPlayers()) do
        if isValidEnemyCharacter(player) then
            local candidatePart = resolveTargetPart(player.Character)
            if candidatePart and isPartVisible(candidatePart, player.Character) then
                local targetRoot = player.Character:FindFirstChild("HumanoidRootPart")
                local distance = (targetRoot.Position - localRoot.Position).Magnitude
                if distance < shortestDistance then
                    shortestDistance = distance
                    closestPlayer = player
                end
            end
        end
    end

    if closestPlayer and closestPlayer.Character then
        return resolveTargetPart(closestPlayer.Character), closestPlayer
    end

    return nil, nil
end

-- Nearest target part inside configured FOV range (for camera aimbot)
local function getNearestTargetPartInFov()
    refreshCamera()
    if not Camera then
        return nil, nil
    end

    local viewportCenter = Vector2.new(Camera.ViewportSize.X * 0.5, Camera.ViewportSize.Y * 0.5)
    local bestPart = nil
    local bestPlayer = nil
    local bestScreenDist = Config.FovRange

    for _, player in ipairs(Players:GetPlayers()) do
        if isValidEnemyCharacter(player) then
            local candidatePart = resolveTargetPart(player.Character)
            if candidatePart and isPartVisible(candidatePart, player.Character) then
                local screenPos, onScreen = Camera:WorldToViewportPoint(candidatePart.Position)
                if onScreen and screenPos.Z > 0 then
                    local screenDist = (Vector2.new(screenPos.X, screenPos.Y) - viewportCenter).Magnitude
                    if screenDist <= bestScreenDist then
                        bestScreenDist = screenDist
                        bestPart = candidatePart
                        bestPlayer = player
                    end
                end
            end
        end
    end

    return bestPart, bestPlayer
end

local function triggerSilentAimShot()
    if not passesHitChance() then
        return
    end
    local targetPart = getNearestTargetPart()
    if not targetPart then
        return
    end
    refreshCamera()
    if Camera then
        Camera.CFrame = CFrame.new(Camera.CFrame.Position, targetPart.Position)
    end
    pcall(function()
        local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
        local attackRemote = remotesFolder and remotesFolder:FindFirstChild("Attack")
        if attackRemote and attackRemote:IsA("RemoteEvent") then
            attackRemote:FireServer(targetPart)
        end
    end)
end

addConnection(UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if Unloaded or gameProcessed then
        return
    end
    if input.UserInputType == Enum.UserInputType.MouseButton1 and Config.SilentAimEnabled then
        triggerSilentAimShot()
    end
end))

addConnection(RunService.RenderStepped:Connect(function()
    if Unloaded then
        return
    end
    refreshCamera()

    if FovCircleDrawing then
        local showCircle = (not Config.HideFovCircle) and (Config.AimbotEnabled or Config.SilentAimEnabled) and (Camera ~= nil)
        FovCircleDrawing.Visible = showCircle
        if showCircle then
            FovCircleDrawing.Position = Vector2.new(Camera.ViewportSize.X * 0.5, Camera.ViewportSize.Y * 0.5)
            FovCircleDrawing.Radius = Config.FovRange
        end
    end

    if Config.AimbotEnabled and Camera then
        local targetPart = getNearestTargetPartInFov()
        if targetPart then
            local desiredCFrame = CFrame.new(Camera.CFrame.Position, targetPart.Position)
            if Config.Smoothness <= 0 then
                Camera.CFrame = desiredCFrame
            else
                local alpha = math.clamp(1 - (Config.Smoothness / 105), 0.04, 1)
                Camera.CFrame = Camera.CFrame:Lerp(desiredCFrame, alpha)
            end
        end
    end
end))

-- Hitbox Multiplier (strictly excludes LocalPlayer's character)
local function restoreHitboxForPart(part)
    if part and part:IsA("BasePart") and OriginalHitboxSizes[part] then
        local saved = OriginalHitboxSizes[part]
        pcall(function()
            part.Size = saved.Size
            part.Transparency = saved.Transparency
            part.CanCollide = saved.CanCollide
        end)
        OriginalHitboxSizes[part] = nil
    end
end

local function isOwnCharacterPart(part)
    local localChar = LocalPlayer.Character
    return localChar ~= nil and part:IsDescendantOf(localChar)
end

local function applyHitboxToCharacter(character)
    if not character or character == LocalPlayer.Character then
        return
    end
    local targetParts = {
        character:FindFirstChild("Head"),
        character:FindFirstChild("HumanoidRootPart"),
    }
    for _, part in ipairs(targetParts) do
        if part and part:IsA("BasePart") and not isOwnCharacterPart(part) then
            if not OriginalHitboxSizes[part] then
                OriginalHitboxSizes[part] = {
                    Size = part.Size,
                    Transparency = part.Transparency,
                    CanCollide = part.CanCollide,
                }
            end
            if Config.HitboxMultiplierEnabled then
                local scaleFactor = math.clamp(Config.HitboxMultiplier / 10, 0.2, 10)
                local baseSize = OriginalHitboxSizes[part].Size
                pcall(function()
                    part.Size = baseSize * scaleFactor
                    part.Transparency = math.max(OriginalHitboxSizes[part].Transparency, 0.65)
                    part.CanCollide = false
                end)
            else
                restoreHitboxForPart(part)
            end
        end
    end
end

local function refreshAllHitboxes()
    for part in pairs(OriginalHitboxSizes) do
        if not part or not part.Parent or isOwnCharacterPart(part) then
            if isOwnCharacterPart(part) then
                restoreHitboxForPart(part)
            else
                OriginalHitboxSizes[part] = nil
            end
        elseif not Config.HitboxMultiplierEnabled then
            restoreHitboxForPart(part)
        end
    end

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer and player.Character then
            applyHitboxToCharacter(player.Character)
        end
    end
end

addConnection(RunService.Heartbeat:Connect(function()
    if Unloaded then
        return
    end
    -- Ensure LocalPlayer's own character parts are never expanded
    if LocalPlayer.Character then
        for _, desc in ipairs(LocalPlayer.Character:GetDescendants()) do
            if desc:IsA("BasePart") and OriginalHitboxSizes[desc] then
                restoreHitboxForPart(desc)
            end
        end
    end
    if Config.HitboxMultiplierEnabled then
        for _, player in ipairs(Players:GetPlayers()) do
            if player ~= LocalPlayer and player.Character then
                applyHitboxToCharacter(player.Character)
            end
        end
    end
end))

-- ============================================================================
-- FEATURE MODULE: VISUALS (HIGHLIGHT + DRAWING ESP + HIT NOTIFICATIONS)
-- ============================================================================
local SKELETON_BONES = {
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
    -- R6 fallback bones
    { "Head", "Torso" },
    { "Torso", "Left Arm" },
    { "Torso", "Right Arm" },
    { "Torso", "Left Leg" },
    { "Torso", "Right Leg" },
}

local function removePlayerEsp(playerName)
    local entry = EspVisuals[playerName]
    if not entry then
        return
    end
    if entry.Highlight then
        pcall(function()
            entry.Highlight:Destroy()
        end)
    end
    if entry.NameText then
        pcall(function()
            entry.NameText:Remove()
        end)
    end
    if entry.HpText then
        pcall(function()
            entry.HpText:Remove()
        end)
    end
    if entry.TracerLine then
        pcall(function()
            entry.TracerLine:Remove()
        end)
    end
    if entry.SkeletonLines then
        for _, line in ipairs(entry.SkeletonLines) do
            pcall(function()
                line:Remove()
            end)
        end
    end
    EspVisuals[playerName] = nil
end

local function createPlayerEsp(player)
    if player == LocalPlayer or EspVisuals[player.Name] then
        return
    end

    local highlight = Instance.new("Highlight")
    highlight.Name = "OceanHubEspHighlight"
    highlight.FillColor = Theme.Accent
    highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
    highlight.FillTransparency = 0.65
    highlight.OutlineTransparency = 0.1
    highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    highlight.Enabled = false
    highlight.Parent = guiParent

    local nameText, hpText, tracerLine, skeletonLines
    if hasDrawingApi then
        pcall(function()
            nameText = Drawing.new("Text")
            nameText.Size = 13
            nameText.Center = true
            nameText.Outline = true
            nameText.Color = Theme.Text
            nameText.Visible = false

            hpText = Drawing.new("Text")
            hpText.Size = 12
            hpText.Center = true
            hpText.Outline = true
            hpText.Color = Color3.fromRGB(80, 255, 140)
            hpText.Visible = false

            tracerLine = Drawing.new("Line")
            tracerLine.Thickness = 1.5
            tracerLine.Color = Theme.Accent
            tracerLine.Transparency = 0.85
            tracerLine.Visible = false

            skeletonLines = {}
            for _ = 1, #SKELETON_BONES do
                local boneLine = Drawing.new("Line")
                boneLine.Thickness = 1.4
                boneLine.Color = Color3.fromRGB(255, 255, 255)
                boneLine.Transparency = 0.85
                boneLine.Visible = false
                table.insert(skeletonLines, boneLine)
            end
        end)
    end

    EspVisuals[player.Name] = {
        Player = player,
        Highlight = highlight,
        NameText = nameText,
        HpText = hpText,
        TracerLine = tracerLine,
        SkeletonLines = skeletonLines,
    }
end

local function hideEspEntry(entry)
    if entry.Highlight then
        entry.Highlight.Enabled = false
    end
    if entry.NameText then
        entry.NameText.Visible = false
    end
    if entry.HpText then
        entry.HpText.Visible = false
    end
    if entry.TracerLine then
        entry.TracerLine.Visible = false
    end
    if entry.SkeletonLines then
        for _, line in ipairs(entry.SkeletonLines) do
            line.Visible = false
        end
    end
end

local function watchPlayerHitNotifications(player)
    if player == LocalPlayer then
        return
    end

    local function bindCharacter(char)
        if not char then
            return
        end
        local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 5)
        if not hum then
            return
        end
        LastNotifiedHp[player.Name] = hum.Health

        local hpConn = hum.HealthChanged:Connect(function(newHp)
            if Unloaded then
                return
            end
            local prevHp = LastNotifiedHp[player.Name]
            LastNotifiedHp[player.Name] = newHp

            if prevHp and newHp < prevHp then
                local damageDealt = math.floor((prevHp - newHp) + 0.5)
                local localChar = LocalPlayer.Character
                local localRoot = localChar and localChar:FindFirstChild("HumanoidRootPart")
                local targetRoot = char:FindFirstChild("HumanoidRootPart")
                local nearTarget = true
                if localRoot and targetRoot then
                    nearTarget = (localRoot.Position - targetRoot.Position).Magnitude <= 350
                end
                if nearTarget and damageDealt > 0 then
                    notifyUser("Hit Registered", string.format("Hit %s for %d HP (%d left)", player.Name, damageDealt, math.max(0, math.floor(newHp + 0.5))))
                end
            end
        end)
        table.insert(TrackedHealthConnections, hpConn)
        addConnection(hpConn)
    end

    if player.Character then
        task.spawn(bindCharacter, player.Character)
    end
    addConnection(player.CharacterAdded:Connect(function(char)
        task.spawn(bindCharacter, char)
    end))
end

for _, plr in ipairs(Players:GetPlayers()) do
    createPlayerEsp(plr)
    watchPlayerHitNotifications(plr)
end

addConnection(Players.PlayerAdded:Connect(function(plr)
    createPlayerEsp(plr)
    watchPlayerHitNotifications(plr)
end))

addConnection(Players.PlayerRemoving:Connect(function(plr)
    removePlayerEsp(plr.Name)
    LastNotifiedHp[plr.Name] = nil
end))

addConnection(RunService.RenderStepped:Connect(function()
    if Unloaded then
        return
    end
    refreshCamera()

    for _, entry in pairs(EspVisuals) do
        local plr = entry.Player
        local char = plr and plr.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local head = char and char:FindFirstChild("Head")

        if not Config.EspEnabled or not char or not hum or hum.Health <= 0 or not root or not Camera then
            hideEspEntry(entry)
        else
            if entry.Highlight then
                entry.Highlight.Adornee = char
                entry.Highlight.Enabled = true
            end

            local rootPos, rootVisible = Camera:WorldToViewportPoint(root.Position)
            local headPos = head and Camera:WorldToViewportPoint(head.Position + Vector3.new(0, 0.85, 0)) or rootPos

            if entry.NameText then
                if Config.EspPlayerName and rootVisible and rootPos.Z > 0 then
                    entry.NameText.Text = string.format("%s [%s]", plr.DisplayName, plr.Name)
                    entry.NameText.Position = Vector2.new(headPos.X, headPos.Y - 14)
                    entry.NameText.Visible = true
                else
                    entry.NameText.Visible = false
                end
            end

            if entry.HpText then
                if Config.EspHp and rootVisible and rootPos.Z > 0 then
                    local hpVal = math.floor(hum.Health + 0.5)
                    local maxHpVal = math.max(1, math.floor(hum.MaxHealth + 0.5))
                    local ratio = math.clamp(hpVal / maxHpVal, 0, 1)
                    entry.HpText.Text = string.format("HP: %d/%d", hpVal, maxHpVal)
                    entry.HpText.Color = Color3.fromRGB(255 * (1 - ratio), 255 * ratio, 90)
                    entry.HpText.Position = Vector2.new(headPos.X, headPos.Y + 2)
                    entry.HpText.Visible = true
                else
                    entry.HpText.Visible = false
                end
            end

            if entry.TracerLine then
                if Config.EspTracer and rootVisible and rootPos.Z > 0 then
                    entry.TracerLine.From = Vector2.new(Camera.ViewportSize.X * 0.5, Camera.ViewportSize.Y)
                    entry.TracerLine.To = Vector2.new(rootPos.X, rootPos.Y)
                    entry.TracerLine.Visible = true
                else
                    entry.TracerLine.Visible = false
                end
            end

            if entry.SkeletonLines then
                for idx, bonePair in ipairs(SKELETON_BONES) do
                    local boneLine = entry.SkeletonLines[idx]
                    if boneLine then
                        local partA = char:FindFirstChild(bonePair[1])
                        local partB = char:FindFirstChild(bonePair[2])
                        if Config.EspSkeleton and partA and partB and partA:IsA("BasePart") and partB:IsA("BasePart") then
                            local posA, visA = Camera:WorldToViewportPoint(partA.Position)
                            local posB, visB = Camera:WorldToViewportPoint(partB.Position)
                            if (visA or visB) and posA.Z > 0 and posB.Z > 0 then
                                boneLine.From = Vector2.new(posA.X, posA.Y)
                                boneLine.To = Vector2.new(posB.X, posB.Y)
                                boneLine.Visible = true
                            else
                                boneLine.Visible = false
                            end
                        else
                            boneLine.Visible = false
                        end
                    end
                end
            end
        end
    end
end))

-- ============================================================================
-- FEATURE MODULE: CHARACTER (WALKSPEED, JUMPHEIGHT, INF JUMP, NOCLIP)
-- ============================================================================
local function applyCharacterMovement()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then
        return
    end
    pcall(function()
        hum.WalkSpeed = Config.WalkSpeedValue
        if hum.UseJumpPower then
            hum.JumpPower = Config.JumpHeightValue
        else
            hum.JumpHeight = Config.JumpHeightValue
        end
    end)
end

addConnection(LocalPlayer.CharacterAdded:Connect(function()
    task.wait(0.15)
    applyCharacterMovement()
    if Config.HitboxMultiplierEnabled then
        refreshAllHitboxes()
    end
end))

addConnection(UserInputService.JumpRequest:Connect(function()
    if Unloaded or not Config.InfiniteJumpEnabled then
        return
    end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then
        pcall(function()
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end)
    end
end))

addConnection(RunService.Stepped:Connect(function()
    if Unloaded then
        return
    end
    if Config.NoclipEnabled then
        local char = LocalPlayer.Character
        if char then
            for _, desc in ipairs(char:GetDescendants()) do
                if desc:IsA("BasePart") then
                    desc.CanCollide = false
                end
            end
        end
    end
end))

-- ============================================================================
-- FEATURE MODULE: UI AUDIO PLAYER & MUTE ALL AUDIO
-- ============================================================================
local HubAudioSound = Instance.new("Sound")
HubAudioSound.Name = "OceanHubMusicPlayer"
HubAudioSound.Looped = true
HubAudioSound.Volume = 0.45
HubAudioSound.Parent = SoundService

local function sanitizeAssetId(rawId)
    local digits = tostring(rawId or ""):match("%d+")
    if digits and #digits > 0 then
        return "rbxassetid://" .. digits
    end
    return ""
end

local function updateAudioPlayer()
    if Unloaded then
        HubAudioSound:Stop()
        return
    end

    if Config.MuteAllAudio then
        pcall(function()
            SoundService.AmbientReverb = Enum.ReverbType.NoReverb
        end)
        for _, desc in ipairs(Workspace:GetDescendants()) do
            if desc:IsA("Sound") and desc ~= HubAudioSound then
                if desc:GetAttribute("OceanPrevVol") == nil then
                    desc:SetAttribute("OceanPrevVol", desc.Volume)
                end
                desc.Volume = 0
            end
        end
        for _, desc in ipairs(SoundService:GetDescendants()) do
            if desc:IsA("Sound") and desc ~= HubAudioSound then
                if desc:GetAttribute("OceanPrevVol") == nil then
                    desc:SetAttribute("OceanPrevVol", desc.Volume)
                end
                desc.Volume = 0
            end
        end
    else
        for _, desc in ipairs(Workspace:GetDescendants()) do
            if desc:IsA("Sound") and desc ~= HubAudioSound then
                local prev = desc:GetAttribute("OceanPrevVol")
                if prev ~= nil then
                    desc.Volume = prev
                    desc:SetAttribute("OceanPrevVol", nil)
                end
            end
        end
        for _, desc in ipairs(SoundService:GetDescendants()) do
            if desc:IsA("Sound") and desc ~= HubAudioSound then
                local prev = desc:GetAttribute("OceanPrevVol")
                if prev ~= nil then
                    desc.Volume = prev
                    desc:SetAttribute("OceanPrevVol", nil)
                end
            end
        end
    end

    if Config.AudioPlayerEnabled then
        local assetUrl = sanitizeAssetId(Config.SongId)
        if assetUrl ~= "" then
            if HubAudioSound.SoundId ~= assetUrl then
                HubAudioSound.SoundId = assetUrl
            end
            HubAudioSound.Volume = Config.MuteAllAudio and 0 or 0.45
            if not HubAudioSound.IsPlaying then
                pcall(function()
                    HubAudioSound:Play()
                end)
            end
        else
            HubAudioSound:Stop()
        end
    else
        HubAudioSound:Stop()
    end
end

-- ============================================================================
-- TAB 1: COMBAT (AIM & HITBOX)
-- ============================================================================
local CombatTab = createTab("Combat", 1)

addSectionHeader(CombatTab, "Aim")

addToggle(CombatTab, "Aimbot", Config.AimbotEnabled, function(val)
    Config.AimbotEnabled = val
    notifyOptionChange("Aimbot", val)
end)

addSlider(CombatTab, "Smoothness", 0, 100, Config.Smoothness, 1, "", function(val)
    Config.Smoothness = val
end)

addToggle(CombatTab, "Silent Aim", Config.SilentAimEnabled, function(val)
    Config.SilentAimEnabled = val
    notifyOptionChange("Silent Aim", val)
end)

addSlider(CombatTab, "Hit Chance", 0, 100, Config.HitChance, 1, "%", function(val)
    Config.HitChance = val
end)

addSlider(CombatTab, "Camera Range", 100, 1000, Config.FovRange, 5, "", function(val)
    Config.FovRange = val
end)

addToggle(CombatTab, "Hide FOV Circle", Config.HideFovCircle, function(val)
    Config.HideFovCircle = val
    notifyOptionChange("Hide FOV Circle", val)
end)

addToggle(CombatTab, "WallCheck", Config.WallCheckEnabled, function(val)
    Config.WallCheckEnabled = val
    notifyOptionChange("WallCheck", val)
end)

addSelector(CombatTab, "Target Part", { "Head", "HRP", "Random" }, Config.TargetPart, function(selected)
    Config.TargetPart = selected
    notifyOptionChange("Target Part", selected)
end)

addSectionHeader(CombatTab, "Hitbox")

addToggle(CombatTab, "Hitbox Multiplier", Config.HitboxMultiplierEnabled, function(val)
    Config.HitboxMultiplierEnabled = val
    refreshAllHitboxes()
    notifyOptionChange("Hitbox Multiplier", val)
end)

addSlider(CombatTab, "Increase Multiplier", 1, 100, Config.HitboxMultiplier, 1, "", function(val)
    Config.HitboxMultiplier = val
    if Config.HitboxMultiplierEnabled then
        refreshAllHitboxes()
    end
end)

-- ============================================================================
-- TAB 2: VISUALS
-- ============================================================================
local VisualsTab = createTab("Visuals", 2)

addSectionHeader(VisualsTab, "ESP & Highlight")

addToggle(VisualsTab, "ESP (Highlight)", Config.EspEnabled, function(val)
    Config.EspEnabled = val
    notifyOptionChange("ESP", val)
end)

addToggle(VisualsTab, "Player Name", Config.EspPlayerName, function(val)
    Config.EspPlayerName = val
    notifyOptionChange("Player Name ESP", val)
end)

addToggle(VisualsTab, "Tracer", Config.EspTracer, function(val)
    Config.EspTracer = val
    notifyOptionChange("Tracer ESP", val)
end)

addToggle(VisualsTab, "Skeleton", Config.EspSkeleton, function(val)
    Config.EspSkeleton = val
    notifyOptionChange("Skeleton ESP", val)
end)

addToggle(VisualsTab, "HP", Config.EspHp, function(val)
    Config.EspHp = val
    notifyOptionChange("HP ESP", val)
end)

addSectionHeader(VisualsTab, "Alerts")

addToggle(VisualsTab, "Notifications", Config.NotificationsEnabled, function(val)
    Config.NotificationsEnabled = val
    notifyUser("Ocean Hub", val and "Notifications: ON" or "Notifications: OFF", true)
end)

-- ============================================================================
-- TAB 3: CHARACTER
-- ============================================================================
local CharacterTab = createTab("Character", 3)

addSectionHeader(CharacterTab, "Character")

addSlider(CharacterTab, "Walkspeed", 0, 1000, Config.WalkSpeedValue, 1, "", function(val)
    Config.WalkSpeedValue = val
    applyCharacterMovement()
end)

addSlider(CharacterTab, "Jumpheight", 0, 1000, Config.JumpHeightValue, 0.5, "", function(val)
    Config.JumpHeightValue = val
    applyCharacterMovement()
end)

addToggle(CharacterTab, "Infinite Jump", Config.InfiniteJumpEnabled, function(val)
    Config.InfiniteJumpEnabled = val
    notifyOptionChange("Infinite Jump", val)
end)

addToggle(CharacterTab, "Noclip", Config.NoclipEnabled, function(val)
    Config.NoclipEnabled = val
    notifyOptionChange("Noclip", val)
end)

-- ============================================================================
-- TAB 4: UI
-- ============================================================================
local UiTab = createTab("UI", 4)

addSectionHeader(UiTab, "Audio Player")

addToggle(UiTab, "Audio Player", Config.AudioPlayerEnabled, function(val)
    Config.AudioPlayerEnabled = val
    updateAudioPlayer()
    notifyOptionChange("Audio Player", val)
end)

addTextBox(UiTab, "Song ID", Config.SongId, "Enter Roblox Audio ID", function(enteredText)
    local cleaned = tostring(enteredText or ""):match("%d+")
    if cleaned and #cleaned > 0 then
        Config.SongId = cleaned
        updateAudioPlayer()
        notifyUser("Audio Player", "Loaded Song ID: " .. Config.SongId)
    else
        notifyUser("Audio Player", "Invalid Song ID format")
    end
end)

addToggle(UiTab, "Mute All Audio", Config.MuteAllAudio, function(val)
    Config.MuteAllAudio = val
    updateAudioPlayer()
    notifyOptionChange("Mute All Audio", val)
end)

addSectionHeader(UiTab, "Interface")

addToggle(UiTab, "FPS & Ping Counter", true, function(val)
    StatsPill.Visible = val
    notifyOptionChange("FPS & Ping Counter", val)
end)

addButton(UiTab, "Notification Side: Right (Click to Switch)", Theme.Card, function(btn)
    Config.NotificationSide = (Config.NotificationSide == "Right") and "Left" or "Right"
    btn.Text = "Notification Side: " .. Config.NotificationSide .. " (Click to Switch)"
    updateNotifSide()
    notifyUser("Ocean Hub", "Notification Side: " .. Config.NotificationSide)
end)

addButton(UiTab, "Unload UI", Theme.Danger, function()
    Unloaded = true
    Config.AimbotEnabled = false
    Config.SilentAimEnabled = false
    Config.HitboxMultiplierEnabled = false
    Config.EspEnabled = false
    Config.NoclipEnabled = false
    Config.AudioPlayerEnabled = false

    refreshAllHitboxes()

    for playerName in pairs(EspVisuals) do
        removePlayerEsp(playerName)
    end

    if FovCircleDrawing then
        pcall(function()
            FovCircleDrawing:Remove()
        end)
        FovCircleDrawing = nil
    end

    pcall(function()
        HubAudioSound:Stop()
        HubAudioSound:Destroy()
    end)

    for _, conn in ipairs(Connections) do
        if conn and conn.Connected then
            pcall(function()
                conn:Disconnect()
            end)
        end
    end
    table.clear(Connections)

    if ScreenGui then
        pcall(function()
            ScreenGui:Destroy()
        end)
    end
end)

-- Initialize defaults & startup state
applyCharacterMovement()
updateAudioPlayer()
selectTab("Combat")
notifyUser("Ocean Hub", "Ocean Hub | RIVALS | update 1 loaded")
