-- Ocean Hub | MM2 (Gun Shoot/Lobby Cycle, Fixed Auto Chat Roles, Removed Changelog)
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local TeleportService = game:GetService("TeleportService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TextChatService = game:GetService("TextChatService")
local Stats = game:GetService("Stats")

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    task.wait()
    LocalPlayer = Players.LocalPlayer
end

-- Clean up any previous instance
local function getGuiParent()
    local ok, cg = pcall(function() return game:GetService("CoreGui") end)
    if ok and cg then
        local test = Instance.new("Folder")
        local pOk = pcall(function() test.Parent = cg end)
        if pOk then
            test:Destroy()
            return cg
        end
    end
    return LocalPlayer:WaitForChild("PlayerGui")
end

local guiParent = getGuiParent()
if guiParent:FindFirstChild("OceanHubMM2") then
    guiParent.OceanHubMM2:Destroy()
end
if SoundService:FindFirstChild("OceanHubAudio") then
    SoundService.OceanHubAudio:Destroy()
end

-- State & Configuration
local Config = {
    -- Visuals
    PlayerESP = true,
    VisualStyle = "Dot", -- "Dot" or "Box"
    CoinESP = true,
    FpsPing = true,
    Notifications = true,
    NotifSide = "Right", -- "Right" or "Left"

    -- Character
    WalkSpeed = 16,
    JumpHeight = 7.2,
    Noclip = false,
    InfJump = false,

    -- Coins
    CoinCollect = true,
    CoinSpeed = 20, -- 15 to 25 studs/s
    EvasionMode = false,
    EvasionDistance = 50, -- 30 to 50 studs, default 50
    AutoEndRoundAfterCoins = false,
    AutoEndRoles = {
        Innocent = true,
        Sheriff = true,
        Murderer = true,
    },

    -- Role Tasks
    SilentAim = true,
    GetGun = true,
    GetGunDuration = 0.15,
    AutoKillAll = true,
    AutoKillMurderer = true,

    -- Target
    SelectedTarget = nil,
    Flinging = false,
    AutoFlingMurderer = false,
    AutoFlingSheriff = false,
    AntiFling = false,
    Spectating = false,

    -- Misc
    AutoChatRoles = false,
    MuteGameAudioExceptPlayer = false,
    AudioMode = "Playlist", -- "Playlist", "Custom", "Off"
    CustomSongId = "1842304556", -- Soft Christmas Song (Silent Night)
}

local State = {
    Unloaded = false,
    Minimized = false,
    ActiveTab = "Role Tasks",
    UIScale = 1.0,
    RoundActive = false,
    RoundStartTime = 0,
    RoleCache = {},
    MurdererCache = { plr = nil, time = 0 },
    VisualObjects = {}, -- [plr] = { bb, boxBB, dot, box, boxStroke, lbl }
    CoinHighlights = {},
    CoinContainers = {},
    LastCoinScan = 0,
    Connections = {},
    Threads = {},
    NotifiedRolesThisRound = false,
    ChattedRolesThisRound = false,
    RolesFirstSeenTime = 0,
    NotifiedGunDrop = {},
    SelectedTarget = nil,
    Flinging = false,
    ActiveFlingMode = nil, -- "Manual", "Murderer", "Sheriff", "AutoEndInnocent"
    ActiveFlingTarget = nil,
    FlingStartCFrame = nil,
    ActiveCoinTween = nil,
    HasSeenCoinsThisRound = false,
    CoinsCollectedCount = 0,
    EmptyCoinStreak = 0,
    CoinsExhaustedThisRound = false,
    AutoEndTriggeredThisRound = false,
    InnocentFlungMurdererThisRound = false,
    Spectating = false,
    PlaylistIndex = 1,
    CustomSongId = "1842304556",
    RefreshVisualsDirty = false,
    RefreshTargetListDirty = true,
    LastEvadeTime = 0,
    LastSafeCFrame = nil,
}

local ROLE_COLORS = {
    Murderer = Color3.fromRGB(255, 55, 55),
    Sheriff = Color3.fromRGB(0, 150, 255),
    Hero = Color3.fromRGB(255, 200, 0),
    Innocent = Color3.fromRGB(56, 255, 112),
}

local CHRISTMAS_PLAYLIST = {
    { name = "Silent Night (Soft Piano)", id = "1842304556" },
    { name = "Christmas Tree", id = "1838667764" },
    { name = "Carol of the Bells", id = "1838666946" },
    { name = "Ode to Christmas", id = "1838667039" },
    { name = "Jingle Bells", id = "1846821658" },
}

-- Helpers for lifecycle cleanup
local function addConn(conn)
    if conn then
        table.insert(State.Connections, conn)
    end
    return conn
end

local function addThread(fn)
    local t = task.spawn(fn)
    table.insert(State.Threads, t)
    return t
end

local function HRP(plr)
    plr = plr or LocalPlayer
    local c = plr and plr.Character
    return c and c:FindFirstChild("HumanoidRootPart")
end

local function Hum(plr)
    plr = plr or LocalPlayer
    local c = plr and plr.Character
    return c and c:FindFirstChildOfClass("Humanoid")
end

local function requestVisualRefresh()
    State.RefreshVisualsDirty = true
    State.RefreshTargetListDirty = true
end

-- Ocean Theme Palette
local Theme = {
    Bg = Color3.fromRGB(10, 22, 38),
    Header = Color3.fromRGB(13, 30, 52),
    TabBar = Color3.fromRGB(12, 26, 45),
    Card = Color3.fromRGB(16, 36, 62),
    Accent = Color3.fromRGB(0, 168, 232),
    AccentDark = Color3.fromRGB(0, 119, 182),
    Text = Color3.fromRGB(235, 246, 255),
    SubText = Color3.fromRGB(144, 180, 210),
    Stroke = Color3.fromRGB(28, 68, 110),
    Danger = Color3.fromRGB(210, 45, 55),
    Success = Color3.fromRGB(35, 190, 110),
}

-- Main ScreenGui
local ScreenGui = Instance.new("ScreenGui")
ScreenGui.Name = "OceanHubMM2"
ScreenGui.ResetOnSpawn = false
ScreenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
ScreenGui.IgnoreGuiInset = true
ScreenGui.Parent = guiParent

-- Notification System (2s duration + white bottom progress line + Left/Right side)
local NotifContainer = Instance.new("Frame")
NotifContainer.Name = "NotifContainer"
NotifContainer.BackgroundTransparency = 1
NotifContainer.Size = UDim2.new(0, 250, 1, -40)
NotifContainer.Position = UDim2.new(1, -262, 0, 20)
NotifContainer.Parent = ScreenGui

local NotifLayout = Instance.new("UIListLayout")
NotifLayout.Padding = UDim.new(0, 8)
NotifLayout.VerticalAlignment = Enum.VerticalAlignment.Bottom
NotifLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
NotifLayout.SortOrder = Enum.SortOrder.LayoutOrder
NotifLayout.Parent = NotifContainer

local function updateNotifSide()
    if Config.NotifSide == "Left" then
        NotifContainer.Position = UDim2.new(0, 12, 0, 20)
        NotifLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
    else
        NotifContainer.Position = UDim2.new(1, -262, 0, 20)
        NotifLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
    end
end

local function Notify(title, text)
    if State.Unloaded or not Config.Notifications then return end
    updateNotifSide()

    local card = Instance.new("Frame")
    card.Size = UDim2.new(1, 0, 0, 56)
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
    bodyLbl.Size = UDim2.new(1, -16, 0, 24)
    bodyLbl.Position = UDim2.new(0, 10, 0, 24)
    bodyLbl.BackgroundTransparency = 1
    bodyLbl.Font = Enum.Font.Gotham
    bodyLbl.TextSize = 12
    bodyLbl.TextColor3 = Theme.Text
    bodyLbl.TextXAlignment = Enum.TextXAlignment.Left
    bodyLbl.TextWrapped = true
    bodyLbl.Text = tostring(text)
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
        if not card or not card.Parent then return end
        local out = TweenService:Create(card, TweenInfo.new(0.2), { BackgroundTransparency = 1 })
        TweenService:Create(stroke, TweenInfo.new(0.2), { Transparency = 1 }):Play()
        TweenService:Create(titleLbl, TweenInfo.new(0.2), { TextTransparency = 1 }):Play()
        TweenService:Create(bodyLbl, TweenInfo.new(0.2), { TextTransparency = 1 }):Play()
        out:Play()
        out.Completed:Wait()
        if card and card.Parent then
            card:Destroy()
        end
    end)
end

-- FPS & Ping Counter (Top Center, Toggleable, On by default, Draggable)
local StatsPill = Instance.new("Frame")
StatsPill.Name = "FpsPingPill"
StatsPill.Size = UDim2.new(0, 175, 0, 26)
StatsPill.Position = UDim2.new(0.5, -87, 0, 8)
StatsPill.BackgroundColor3 = Theme.Bg
StatsPill.BackgroundTransparency = 0.15
StatsPill.BorderSizePixel = 0
StatsPill.Visible = Config.FpsPing
StatsPill.Parent = ScreenGui

local pillCorner = Instance.new("UICorner")
pillCorner.CornerRadius = UDim.new(0, 8)
pillCorner.Parent = StatsPill

local pillStroke = Instance.new("UIStroke")
pillStroke.Color = Theme.Accent
pillStroke.Thickness = 1
pillStroke.Parent = StatsPill

local statsLbl = Instance.new("TextLabel")
statsLbl.Size = UDim2.new(1, 0, 1, 0)
statsLbl.BackgroundTransparency = 1
statsLbl.Font = Enum.Font.GothamBold
statsLbl.TextSize = 12
statsLbl.TextColor3 = Theme.Text
statsLbl.Text = "FPS: 60 | Ping: 45ms"
statsLbl.Parent = StatsPill

local function makeDraggable(dragHandle, targetFrame)
    local dragging = false
    local dragInput, dragStart, startPos
    addConn(dragHandle.InputBegan:Connect(function(input)
        if State.Unloaded then return end
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            dragStart = input.Position
            startPos = targetFrame.Position
            local endConn
            endConn = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    dragging = false
                    if endConn then endConn:Disconnect() end
                end
            end)
            addConn(endConn)
        end
    end))
    addConn(dragHandle.InputChanged:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
            dragInput = input
        end
    end))
    addConn(UserInputService.InputChanged:Connect(function(input)
        if dragging and input == dragInput and not State.Unloaded then
            local delta = input.Position - dragStart
            targetFrame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end))
end

makeDraggable(StatsPill, StatsPill)

-- FPS & Ping Loop
do
    local frames = 0
    local lastTick = tick()
    addConn(RunService.RenderStepped:Connect(function()
        if State.Unloaded then return end
        frames = frames + 1
        local now = tick()
        if now - lastTick >= 0.5 then
            local fps = math.floor(frames / (now - lastTick) + 0.5)
            frames = 0
            lastTick = now
            local ping = 0
            pcall(function()
                ping = math.floor(Stats.Network.ServerStatsItem["Data Ping"]:GetValue())
            end)
            if ping <= 0 then
                pcall(function()
                    ping = math.floor(LocalPlayer:GetNetworkPing() * 1000)
                end)
            end
            statsLbl.Text = string.format("FPS: %d | Ping: %dms", fps, math.max(0, ping))
        end
    end))
end

-- Role & Tool Detection Logic
local function hasTool(parent, keyword)
    if not parent then return false end
    for _, item in ipairs(parent:GetChildren()) do
        if item:IsA("Tool") and item.Name:lower():find(keyword, 1, true) then
            return true
        end
    end
    return false
end

local function scanRole(plr)
    if not plr then return nil end
    local char = plr.Character
    local bp = plr:FindFirstChildOfClass("Backpack")
    if hasTool(char, "knife") or hasTool(bp, "knife") then
        return "Murderer"
    end
    if hasTool(char, "gun") or hasTool(bp, "gun") then
        return "Sheriff"
    end
    return nil
end

local function getRole(plr)
    if not plr then return "Innocent" end
    if not State.RoundActive then
        return "Innocent"
    end
    local cached = State.RoleCache[plr.Name]
    if cached and cached.Role then
        return cached.Role
    end
    local scanned = scanRole(plr)
    if scanned then
        State.RoleCache[plr.Name] = { Role = scanned, Dead = false }
        return scanned
    end
    return "Innocent"
end

local function getMurderer()
    if not State.RoundActive then return nil end
    local now = tick()
    local c = State.MurdererCache.plr
    if c and c.Parent and c.Character and (now - State.MurdererCache.time) < 0.15 then
        local cached = State.RoleCache[c.Name]
        local hum = c.Character:FindFirstChildOfClass("Humanoid")
        if not (cached and cached.Dead) and (not hum or hum.Health > 0) then
            return c
        end
    end
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local cached = State.RoleCache[p.Name]
            local hum = p.Character:FindFirstChildOfClass("Humanoid")
            if not (cached and cached.Dead) and (not hum or hum.Health > 0) then
                if (cached and cached.Role == "Murderer") or scanRole(p) == "Murderer" then
                    State.MurdererCache = { plr = p, time = now }
                    return p
                end
            end
        end
    end
    return nil
end

local function getSheriff()
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p.Character then
            local cached = State.RoleCache[p.Name]
            local hum = p.Character:FindFirstChildOfClass("Humanoid")
            if not (cached and cached.Dead) and (not hum or hum.Health > 0) then
                if (cached and cached.Role == "Sheriff") or scanRole(p) == "Sheriff" then
                    return p
                end
            end
        end
    end
    return nil
end

local function isLocalMurderer()
    if not State.RoundActive then return false end
    return getRole(LocalPlayer) == "Murderer" or scanRole(LocalPlayer) == "Murderer"
end

local function isLocalSheriff()
    if not State.RoundActive then return false end
    return getRole(LocalPlayer) == "Sheriff" or scanRole(LocalPlayer) == "Sheriff"
end

local function isLocalInnocent()
    if not State.RoundActive then return false end
    return not isLocalMurderer() and not isLocalSheriff()
end

local function findTextChatChannel()
    local channels = TextChatService:FindFirstChild("TextChannels")
    if not channels then
        channels = TextChatService:WaitForChild("TextChannels", 2)
    end
    if channels then
        local rbxGeneral = channels:FindFirstChild("RBXGeneral")
        if rbxGeneral and rbxGeneral:IsA("TextChannel") then
            return rbxGeneral
        end
        for _, ch in ipairs(channels:GetChildren()) do
            if ch:IsA("TextChannel") then
                return ch
            end
        end
    end
    return nil
end

local function sendChatMessage(msg)
    if not msg or msg == "" then return end
    pcall(function()
        local ch = findTextChatChannel()
        if ch and ch.SendAsync then
            ch:SendAsync(msg)
            return
        end
    end)
    pcall(function()
        local defaultChat = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
        local sayMsg = defaultChat and defaultChat:FindFirstChild("SayMessageRequest")
        if sayMsg then
            sayMsg:FireServer(msg, "All")
        end
    end)
end

-- Cached CoinContainer Lookup (handles CoinContainer inside map models or workspace)
local function findCoinContainers(forceRefresh)
    local now = tick()
    if not forceRefresh and (now - State.LastCoinScan) < 1.0 and #State.CoinContainers > 0 then
        local valid = {}
        for _, c in ipairs(State.CoinContainers) do
            if c and c.Parent then
                table.insert(valid, c)
            end
        end
        if #valid > 0 then
            State.CoinContainers = valid
            return valid
        end
    end
    State.LastCoinScan = now
    local containers = {}
    for _, obj in ipairs(workspace:GetChildren()) do
        if obj.Name == "CoinContainer" then
            table.insert(containers, obj)
        elseif obj:IsA("Model") or obj:IsA("Folder") then
            local c = obj:FindFirstChild("CoinContainer")
            if c then
                table.insert(containers, c)
            end
        end
    end
    if #containers == 0 then
        for _, obj in ipairs(workspace:GetDescendants()) do
            if obj.Name == "CoinContainer" then
                table.insert(containers, obj)
            end
        end
    end
    State.CoinContainers = containers
    return containers
end

local function getCoinCollectPart(item)
    if not item or not item.Parent then return nil end
    local part = nil
    if item:IsA("BasePart") then
        part = item
    elseif item:IsA("Model") then
        part = item:FindFirstChildWhichIsA("BasePart")
    end
    if not part or not part.Parent then return nil end
    if part.Transparency >= 0.98 then return nil end
    local nameLower = item.Name:lower()
    local partLower = part.Name:lower()
    local isCoin = nameLower:find("coin", 1, true)
        or partLower:find("coin", 1, true)
        or item:GetAttribute("CoinID") ~= nil
        or part:GetAttribute("CoinID") ~= nil
    if not isCoin then return nil end
    if part:FindFirstChildWhichIsA("TouchTransmitter") or part:FindFirstChild("TouchInterest") or part.CanTouch then
        return part
    end
    return nil
end

local function isValidCoinPart(item)
    return getCoinCollectPart(item) ~= nil
end

local function countAvailableCoins()
    local count = 0
    for _, container in ipairs(findCoinContainers(true)) do
        for _, item in ipairs(container:GetDescendants()) do
            if getCoinCollectPart(item) then
                count = count + 1
            end
        end
    end
    return count
end

local function collectCoinPart(coinPart)
    if not coinPart or not coinPart.Parent then return end
    local curH = HRP()
    if not curH then return end
    pcall(function()
        if typeof(firetouchinterest) == "function" then
            firetouchinterest(curH, coinPart, 0)
            firetouchinterest(curH, coinPart, 1)
        end
    end)
    pcall(function()
        local rem = ReplicatedStorage:FindFirstChild("Remotes")
        local gp = rem and rem:FindFirstChild("Gameplay")
        local coinCollected = gp and gp:FindFirstChild("CoinCollected")
        if coinCollected and coinCollected:IsA("RemoteEvent") then
            coinCollected:FireServer(coinPart:GetAttribute("CoinID") or coinPart.Name)
        end
    end)
    State.CoinsCollectedCount = State.CoinsCollectedCount + 1
end

local function hasGun()
    local char = LocalPlayer.Character
    local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
    return hasTool(char, "gun") or hasTool(bp, "gun")
end

-- Only cancel active tween if one is actually running so we never lock jumping when idle!
local function stopCoinTween()
    if State.ActiveCoinTween then
        pcall(function() State.ActiveCoinTween:Cancel() end)
        State.ActiveCoinTween = nil
        local myHRP = HRP()
        if myHRP then
            myHRP.Velocity = Vector3.zero
            myHRP.RotVelocity = Vector3.zero
        end
    end
end

-- Visuals System (Smaller Dot default or Box + Coin ESP yellow)
local function clearPlayerVisuals(plr)
    local vis = State.VisualObjects[plr]
    if vis then
        if vis.bb and vis.bb.Parent then vis.bb:Destroy() end
        if vis.boxBB and vis.boxBB.Parent then vis.boxBB:Destroy() end
        State.VisualObjects[plr] = nil
    end
end

local function clearAllPlayerVisuals()
    for plr in pairs(State.VisualObjects) do
        clearPlayerVisuals(plr)
    end
end

local function applyPlayerVisuals(plr)
    if State.Unloaded or plr == LocalPlayer then return end
    local char = plr.Character
    if not char or not State.RoundActive or not Config.PlayerESP then
        clearPlayerVisuals(plr)
        return
    end
    local cached = State.RoleCache[plr.Name]
    if cached and cached.Dead then
        clearPlayerVisuals(plr)
        return
    end

    local role = getRole(plr)
    local color = ROLE_COLORS[role] or ROLE_COLORS.Innocent
    local head = char:FindFirstChild("Head")
    local hrp = char:FindFirstChild("HumanoidRootPart")
    if not head or not hrp then
        clearPlayerVisuals(plr)
        return
    end

    local vis = State.VisualObjects[plr]
    if not vis then
        vis = {}
        State.VisualObjects[plr] = vis
    end

    if not vis.bb or not vis.bb.Parent or vis.bb.Parent ~= head then
        if vis.bb then vis.bb:Destroy() end
        local bb = Instance.new("BillboardGui")
        bb.Name = "OceanRoleTag"
        bb.AlwaysOnTop = true
        bb.Size = UDim2.new(0, 180, 0, 26)
        bb.StudsOffset = Vector3.new(0, 2.3, 0)
        bb.Parent = head

        local lbl = Instance.new("TextLabel")
        lbl.Name = "Label"
        lbl.BackgroundTransparency = 1
        lbl.Size = UDim2.new(1, 0, 1, 0)
        lbl.Font = Enum.Font.GothamBold
        lbl.TextSize = 12
        lbl.TextStrokeTransparency = 0.2
        lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
        lbl.Parent = bb

        vis.bb = bb
        vis.lbl = lbl
    end
    vis.lbl.Text = string.format("%s [%s]", plr.Name, role)
    vis.lbl.TextColor3 = color

    if not vis.boxBB or not vis.boxBB.Parent or vis.boxBB.Parent ~= hrp then
        if vis.boxBB then vis.boxBB:Destroy() end
        local boxBB = Instance.new("BillboardGui")
        boxBB.Name = "OceanESPShape"
        boxBB.AlwaysOnTop = true
        boxBB.Parent = hrp

        local dotFrame = Instance.new("Frame")
        dotFrame.Name = "Dot"
        dotFrame.AnchorPoint = Vector2.new(0.5, 0.5)
        dotFrame.Position = UDim2.new(0.5, 0, 0.5, 0)
        dotFrame.Size = UDim2.new(0, 7, 0, 7)
        dotFrame.BorderSizePixel = 0
        dotFrame.Parent = boxBB

        local dotCorner = Instance.new("UICorner")
        dotCorner.CornerRadius = UDim.new(1, 0)
        dotCorner.Parent = dotFrame

        local dotStroke = Instance.new("UIStroke")
        dotStroke.Color = Color3.new(0, 0, 0)
        dotStroke.Thickness = 1.2
        dotStroke.Parent = dotFrame

        local boxFrame = Instance.new("Frame")
        boxFrame.Name = "Box"
        boxFrame.BackgroundTransparency = 1
        boxFrame.Size = UDim2.new(1, 0, 1, 0)
        boxFrame.Parent = boxBB

        local boxStroke = Instance.new("UIStroke")
        boxStroke.Name = "Stroke"
        boxStroke.Thickness = 1.8
        boxStroke.Parent = boxFrame

        vis.boxBB = boxBB
        vis.dot = dotFrame
        vis.box = boxFrame
        vis.boxStroke = boxStroke
    end

    if Config.VisualStyle == "Box" then
        vis.boxBB.Size = UDim2.new(4, 0, 5.2, 0)
        vis.dot.Visible = false
        vis.box.Visible = true
        vis.boxStroke.Color = color
    else
        vis.boxBB.Size = UDim2.new(0, 12, 0, 12)
        vis.box.Visible = false
        vis.dot.Visible = true
        vis.dot.BackgroundColor3 = color
    end
end

local function clearCoinESP()
    for obj, hl in pairs(State.CoinHighlights) do
        if hl and hl.Parent then hl:Destroy() end
    end
    State.CoinHighlights = {}
end

local function updateCoinESP()
    if not Config.CoinESP or State.Unloaded then
        clearCoinESP()
        return
    end
    for obj, hl in pairs(State.CoinHighlights) do
        if not obj or not obj.Parent or not hl or not hl.Parent then
            if hl and hl.Parent then hl:Destroy() end
            State.CoinHighlights[obj] = nil
        end
    end
    for _, container in ipairs(findCoinContainers(false)) do
        for _, item in ipairs(container:GetDescendants()) do
            if item:IsA("BasePart") and (item.Name:lower():find("coin") or item:GetAttribute("CoinID")) then
                if not State.CoinHighlights[item] then
                    local hl = Instance.new("Highlight")
                    hl.Name = "OceanCoinESP"
                    hl.Adornee = item
                    hl.FillColor = Color3.fromRGB(255, 225, 0)
                    hl.OutlineColor = Color3.fromRGB(255, 245, 100)
                    hl.FillTransparency = 0.25
                    hl.OutlineTransparency = 0
                    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
                    hl.Parent = item
                    State.CoinHighlights[item] = hl
                end
            end
        end
    end
end

local function refreshAllVisuals()
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            applyPlayerVisuals(plr)
        end
    end
    updateCoinESP()
end

-- Role Notifications & Chat Announcement
local function announceRolesIfReady(forceChat)
    if not State.RoundActive then return end
    local m = getMurderer()
    local s = getSheriff()
    if not m and not s then return end

    if State.RolesFirstSeenTime == 0 then
        State.RolesFirstSeenTime = tick()
    end

    local bothFound = (m ~= nil and s ~= nil)
    local waitedEnough = (tick() - State.RolesFirstSeenTime) >= 1.5

    if not State.NotifiedRolesThisRound and (bothFound or waitedEnough) then
        State.NotifiedRolesThisRound = true
        local mName = m and m.Name or "Unknown"
        local sName = s and s.Name or "Unknown"
        Notify("Round Roles", string.format("OceanHubMM2Gui [SCRIPT BOT]: Murderer: %s | Sheriff: %s", mName, sName))
        State.RefreshTargetListDirty = true
    end

    if Config.AutoChatRoles and (forceChat or bothFound or waitedEnough) and not State.ChattedRolesThisRound then
        if m then
            State.ChattedRolesThisRound = true
            local mName = m and m.Name or "Unknown"
            local sName = s and s.Name or "Unknown"
            task.delay(0.25, function()
                if not State.Unloaded and Config.AutoChatRoles and State.RoundActive then
                    sendChatMessage(string.format("OceanHubMM2Gui [SCRIPT BOT]: Murderer: %s | Sheriff: %s", mName, sName))
                end
            end)
        end
    end
end

-- Gun & Combat Helpers + Reliable Sheriff Silent Aim
local function resolveGunDropPart(obj)
    if not obj or not obj.Parent then return nil end
    if obj:IsA("BasePart") then
        return obj
    end
    if obj:IsA("Model") then
        if obj.PrimaryPart and obj.PrimaryPart:IsA("BasePart") then
            return obj.PrimaryPart
        end
        local handle = obj:FindFirstChild("Handle", true)
        if handle and handle:IsA("BasePart") then
            return handle
        end
        return obj:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

local function findGunDrop()
    for _, o in ipairs(workspace:GetChildren()) do
        local nameLower = o.Name:lower()
        if o.Name == "GunDrop" or o.Name == "DroppedGun" or nameLower:find("gundrop", 1, true) then
            local p = resolveGunDropPart(o)
            if p then return p end
        end
    end
    for _, o in ipairs(workspace:GetDescendants()) do
        local nameLower = o.Name:lower()
        if o.Name == "GunDrop" or o.Name == "DroppedGun" or nameLower:find("gundrop", 1, true) then
            local p = resolveGunDropPart(o)
            if p then return p end
        end
    end
    return nil
end

local function targetPart(char)
    if not char then return nil end
    return char:FindFirstChild("Head") or char:FindFirstChild("UpperTorso") or char:FindFirstChild("HumanoidRootPart")
end

local function predict(part, shooterPart)
    if not part then return nil end
    local ok, ping = pcall(function() return LocalPlayer:GetNetworkPing() end)
    if not ok or not ping then ping = 0.05 end
    local relVel = part.AssemblyLinearVelocity
    if shooterPart then
        relVel = relVel - shooterPart.AssemblyLinearVelocity
    end
    return CFrame.new(part.Position + relVel * (ping * 1.15))
end

local function equippedGun()
    local c = LocalPlayer.Character
    if not c then return nil end
    for _, t in ipairs(c:GetChildren()) do
        if t:IsA("Tool") and t.Name:lower():find("gun", 1, true) then
            return t
        end
    end
    local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
    if bp then
        for _, t in ipairs(bp:GetChildren()) do
            if t:IsA("Tool") and t.Name:lower():find("gun", 1, true) then
                local h = Hum()
                if h then pcall(function() h:EquipTool(t) end) end
                return c:FindFirstChild(t.Name) or t
            end
        end
    end
    return nil
end

local function shootRemote(gun)
    if not gun then return nil end
    local direct = gun:FindFirstChild("Shoot")
    if direct and direct:IsA("RemoteEvent") then return direct end
    local ev = gun:FindFirstChild("Events")
    if ev then
        local e2 = ev:FindFirstChild("Shoot")
        if e2 and e2:IsA("RemoteEvent") then return e2 end
    end
    for _, d in ipairs(gun:GetDescendants()) do
        if d.Name == "Shoot" and d:IsA("RemoteEvent") then
            return d
        end
    end
    return nil
end

local function shootMurdererDirect(m)
    if not m or not m.Character then return false end
    local tp = targetPart(m.Character)
    local my = HRP()
    if not tp or not my then return false end
    local gun = equippedGun()
    if not gun then return false end
    local rem = shootRemote(gun)
    if not rem then return false end
    local origin = CFrame.new(my.Position + Vector3.new(0, 1.5, 0), tp.Position)
    local cf = predict(tp, my) or CFrame.new(tp.Position)
    return pcall(function()
        rem:FireServer(origin, cf)
    end)
end

-- Sheriff Silent Aim: redirect Shoot remote arguments toward the Murderer reliably
local function getSilentAimTargetCFrame()
    local m = getMurderer()
    if not m or not m.Character then return nil, nil end
    local mHum = m.Character:FindFirstChildOfClass("Humanoid")
    if mHum and mHum.Health <= 0 then return nil, nil end
    local tp = targetPart(m.Character)
    if not tp then return nil, nil end
    local my = HRP()
    local pred = predict(tp, my) or CFrame.new(tp.Position)
    local origin = my and CFrame.new(my.Position + Vector3.new(0, 1.5, 0), pred.Position) or nil
    return pred, origin
end

local oldNamecall
pcall(function()
    oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
        if not State.Unloaded and Config.SilentAim and getnamecallmethod() == "FireServer" and not checkcaller() then
            if typeof(self) == "Instance" and self:IsA("RemoteEvent") and self.Name == "Shoot" then
                local pred, origin = getSilentAimTargetCFrame()
                if pred then
                    local args = table.pack(...)
                    if args.n >= 2 and typeof(args[2]) == "CFrame" then
                        args[2] = pred
                        if typeof(args[1]) == "CFrame" and origin then
                            args[1] = origin
                        end
                    elseif args.n >= 2 and typeof(args[2]) == "Vector3" then
                        args[2] = pred.Position
                    elseif args.n >= 1 and typeof(args[1]) == "CFrame" then
                        args[1] = pred
                    elseif args.n >= 1 and typeof(args[1]) == "Vector3" then
                        args[1] = pred.Position
                    else
                        args[args.n + 1] = pred
                    end
                    return oldNamecall(self, table.unpack(args, 1, args.n))
                end
            end
        end
        return oldNamecall(self, ...)
    end))
end)

-- Also intercept manual tool activation while holding gun if Silent Aim is active
addConn(UserInputService.InputBegan:Connect(function(input, gp)
    if gp or State.Unloaded or not Config.SilentAim then return end
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        local char = LocalPlayer.Character
        if not char then return end
        local tool = char:FindFirstChildOfClass("Tool")
        if tool and tool.Name:lower():find("gun", 1, true) then
            local m = getMurderer()
            if m and m.Character then
                task.delay(0.05, function()
                    if not State.Unloaded and Config.SilentAim and tool.Parent == char then
                        shootMurdererDirect(m)
                    end
                end)
            end
        end
    end
end))

-- Get Gun Handler (Teleport accurately to GunDrop / dead sheriff position for Config.GetGunDuration then teleport back)
local function handleSheriffDeath(plr, deathPos)
    if State.Unloaded or plr == LocalPlayer then return end
    if State.NotifiedGunDrop[plr.Name] and (tick() - State.NotifiedGunDrop[plr.Name]) < 4 then
        return
    end
    State.NotifiedGunDrop[plr.Name] = tick()

    Notify("Gun Dropped!", "Gun Dropped! Original Sheriff: " .. plr.Name)

    if Config.GetGun and State.RoundActive and LocalPlayer:GetAttribute("Alive") ~= false then
        task.spawn(function()
            local myHRP = HRP()
            if not myHRP then return end
            local savedCFrame = myHRP.CFrame

            -- Brief wait so the server can spawn GunDrop at the exact drop location if it wasn't created on the exact frame of death
            local drop = findGunDrop()
            if not drop and deathPos then
                for _ = 1, 6 do
                    drop = findGunDrop()
                    if drop then break end
                    task.wait(0.03)
                end
            end

            local fallbackPos = deathPos
            if not drop and not fallbackPos then return end

            local startT = tick()
            while (tick() - startT) < Config.GetGunDuration and not State.Unloaded do
                local curHRP = HRP()
                local curDrop = findGunDrop()
                if curHRP then
                    curHRP.AssemblyLinearVelocity = Vector3.zero
                    curHRP.AssemblyAngularVelocity = Vector3.zero
                    curHRP.Velocity = Vector3.zero
                    if curDrop then
                        curHRP.CFrame = CFrame.new(curDrop.Position + Vector3.new(0, 0.5, 0))
                        pcall(function()
                            if typeof(firetouchinterest) == "function" then
                                firetouchinterest(curHRP, curDrop, 0)
                                firetouchinterest(curHRP, curDrop, 1)
                            end
                        end)
                    elseif fallbackPos then
                        curHRP.CFrame = CFrame.new(fallbackPos + Vector3.new(0, 1.0, 0))
                    end
                end
                RunService.Heartbeat:Wait()
            end

            local endHRP = HRP()
            if endHRP then
                endHRP.AssemblyLinearVelocity = Vector3.zero
                endHRP.AssemblyAngularVelocity = Vector3.zero
                endHRP.Velocity = Vector3.zero
                endHRP.CFrame = savedCFrame
            end
        end)
    end
end

-- Forward declarations
local syncFlingButtonUI
local startFling
local stopFling

local function resetRoundTracking(active)
    State.RoundActive = active
    State.RoundStartTime = active and tick() or 0
    State.HasSeenCoinsThisRound = false
    State.CoinsCollectedCount = 0
    State.EmptyCoinStreak = 0
    State.CoinsExhaustedThisRound = false
    State.AutoEndTriggeredThisRound = false
    State.InnocentFlungMurdererThisRound = false
    State.CoinContainers = {}
    State.LastCoinScan = 0
    if not active then
        stopCoinTween()
        if State.ActiveFlingMode == "Murderer" or State.ActiveFlingMode == "Sheriff" or State.ActiveFlingMode == "AutoEndInnocent" then
            stopFling(true)
        end
    end
end

-- Player & Round Hooks
local function bindPlayer(plr)
    local function onToolAdded(child)
        if child:IsA("Tool") and State.RoundActive then
            task.wait(0.05)
            local r = scanRole(plr)
            if r then
                State.RoleCache[plr.Name] = { Role = r, Dead = false }
                announceRolesIfReady()
                requestVisualRefresh()
            end
        end
    end

    local function onChar(char)
        local hum = char:WaitForChild("Humanoid", 5)
        if hum then
            addConn(hum.Died:Connect(function()
                local wasSheriff = (getRole(plr) == "Sheriff") or hasTool(char, "gun") or hasTool(plr:FindFirstChildOfClass("Backpack"), "gun")
                local wasMurderer = (getRole(plr) == "Murderer") or hasTool(char, "knife") or hasTool(plr:FindFirstChildOfClass("Backpack"), "knife")
                local hrp = char:FindFirstChild("HumanoidRootPart")
                local pos = hrp and hrp.Position

                State.RoleCache[plr.Name] = { Role = getRole(plr), Dead = true }
                clearPlayerVisuals(plr)
                State.RefreshTargetListDirty = true

                if wasSheriff and plr ~= LocalPlayer then
                    handleSheriffDeath(plr, pos)
                end

                if wasMurderer and plr ~= LocalPlayer then
                    Notify("Eliminated", "Murderer (" .. plr.Name .. ") has been killed!")
                elseif Config.AutoKillAll and isLocalMurderer() and plr ~= LocalPlayer then
                    Notify("Auto Kill All", "Killed " .. plr.Name)
                end
            end))
        end
        addConn(char.ChildAdded:Connect(onToolAdded))
        if State.RoundActive then
            task.wait(0.1)
            applyPlayerVisuals(plr)
        end
        State.RefreshTargetListDirty = true
    end

    addConn(plr.CharacterAdded:Connect(onChar))
    if plr.Character then
        task.spawn(onChar, plr.Character)
    end

    local bp = plr:FindFirstChildOfClass("Backpack")
    if bp then addConn(bp.ChildAdded:Connect(onToolAdded)) end
    addConn(plr.ChildAdded:Connect(function(child)
        if child:IsA("Backpack") then
            addConn(child.ChildAdded:Connect(onToolAdded))
        end
    end))
end

for _, plr in ipairs(Players:GetPlayers()) do
    bindPlayer(plr)
end
addConn(Players.PlayerAdded:Connect(function(plr)
    bindPlayer(plr)
    State.RefreshTargetListDirty = true
end))
addConn(Players.PlayerRemoving:Connect(function(plr)
    State.RoleCache[plr.Name] = nil
    clearPlayerVisuals(plr)
    if State.SelectedTarget == plr then
        State.SelectedTarget = nil
    end
    State.RefreshTargetListDirty = true
end))

-- Remotes for Round Start / End / Role Data
do
    local rem = ReplicatedStorage:FindFirstChild("Remotes")
    local gp = rem and rem:FindFirstChild("Gameplay")
    if gp then
        local fade = gp:FindFirstChild("Fade")
        if fade then
            addConn(fade.OnClientEvent:Connect(function(...)
                State.RoleCache = {}
                State.MurdererCache = { plr = nil, time = 0 }
                resetRoundTracking(true)
                State.NotifiedRolesThisRound = false
                State.ChattedRolesThisRound = false
                State.RolesFirstSeenTime = 0
                State.NotifiedGunDrop = {}
                for _, arg in ipairs({ ... }) do
                    if type(arg) == "table" then
                        for name, info in pairs(arg) do
                            if type(info) == "table" and info.Role then
                                State.RoleCache[name] = { Role = info.Role, Dead = info.Dead or false }
                            end
                        end
                    end
                end
                announceRolesIfReady()
                requestVisualRefresh()
            end))
        end
        local roundStart = gp:FindFirstChild("RoundStart")
        if roundStart then
            addConn(roundStart.OnClientEvent:Connect(function()
                resetRoundTracking(true)
                State.NotifiedRolesThisRound = false
                State.ChattedRolesThisRound = false
                State.RolesFirstSeenTime = 0
                State.NotifiedGunDrop = {}
                findCoinContainers(true)
                task.wait(0.4)
                announceRolesIfReady()
                requestVisualRefresh()
            end))
        end
        local roundEnd = gp:FindFirstChild("RoundEndFade")
        if roundEnd then
            addConn(roundEnd.OnClientEvent:Connect(function()
                resetRoundTracking(false)
                State.RoleCache = {}
                State.NotifiedRolesThisRound = false
                State.ChattedRolesThisRound = false
                State.RolesFirstSeenTime = 0
                clearAllPlayerVisuals()
                State.RefreshTargetListDirty = true
            end))
        end
    end
end

-- Map & Visual Refresh Loop
addThread(function()
    local noMapTime = 0
    while not State.Unloaded do
        task.wait(0.5)
        local hasMap = false
        for _, obj in ipairs(workspace:GetChildren()) do
            if obj:GetAttribute("MapID") then
                hasMap = true
                break
            end
        end
        if hasMap then
            noMapTime = 0
            if not State.RoundActive then
                for _, plr in ipairs(Players:GetPlayers()) do
                    if scanRole(plr) then
                        resetRoundTracking(true)
                        State.RefreshTargetListDirty = true
                        break
                    end
                end
            end
            if State.RoundActive then
                announceRolesIfReady()
            end
        else
            noMapTime = noMapTime + 0.5
            if noMapTime >= 1 and State.RoundActive then
                resetRoundTracking(false)
                State.RoleCache = {}
                clearAllPlayerVisuals()
                State.RefreshTargetListDirty = true
            end
        end
        if State.RefreshVisualsDirty or State.RoundActive then
            refreshAllVisuals()
            State.RefreshVisualsDirty = false
        end
    end
end)

-- Character Modifiers (WalkSpeed, JumpHeight, Noclip, Infinite Jump, Anti Fling)
addConn(RunService.Stepped:Connect(function()
    if State.Unloaded then return end
    local char = LocalPlayer.Character
    if not char then return end
    local hum = char:FindFirstChildOfClass("Humanoid")
    if hum then
        if Config.WalkSpeed ~= 16 then
            hum.WalkSpeed = Config.WalkSpeed
        end
        hum.UseJumpPower = false
        if Config.JumpHeight ~= 7.2 then
            hum.JumpHeight = Config.JumpHeight
        end
    end

    if Config.AntiFling and not State.Flinging then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then
                for _, part in ipairs(plr.Character:GetDescendants()) do
                    if part:IsA("BasePart") then
                        part.CanCollide = false
                        if part.AssemblyAngularVelocity.Magnitude > 50 or part.AssemblyLinearVelocity.Magnitude > 140 then
                            part.AssemblyAngularVelocity = Vector3.zero
                            part.AssemblyLinearVelocity = Vector3.zero
                        end
                    end
                end
            end
        end
    end

    if Config.Noclip or State.Flinging then
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then
                part.CanCollide = false
            end
        end
    else
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" and not part.CanCollide then
                part.CanCollide = true
            end
        end
    end
end))

addConn(RunService.Heartbeat:Connect(function()
    if State.Unloaded or not Config.AntiFling or State.Flinging then return end
    local myHRP = HRP()
    if not myHRP then return end
    local linVel = myHRP.AssemblyLinearVelocity
    local angVel = myHRP.AssemblyAngularVelocity
    if linVel.Magnitude > 145 or angVel.Magnitude > 35 then
        myHRP.AssemblyLinearVelocity = Vector3.zero
        myHRP.AssemblyAngularVelocity = Vector3.zero
        if State.LastSafeCFrame then
            myHRP.CFrame = State.LastSafeCFrame
        end
    else
        State.LastSafeCFrame = myHRP.CFrame
    end
end))

addConn(UserInputService.JumpRequest:Connect(function()
    if State.Unloaded or not Config.InfJump then return end
    local hum = Hum()
    if hum then
        hum:ChangeState(Enum.HumanoidStateType.Jumping)
    end
end))

-- Auto End Round After Coin Collection Trigger (Strictly requires coins to have been seen & finished collecting!)
local function canTriggerAutoEnd()
    if not Config.AutoEndRoundAfterCoins or not State.RoundActive or LocalPlayer:GetAttribute("Alive") == false then
        return false
    end
    if not State.HasSeenCoinsThisRound or State.CoinsCollectedCount <= 0 or not State.CoinsExhaustedThisRound then
        return false
    end
    -- Double-check live coin count right before triggering so we never fire early
    if countAvailableCoins() > 0 then
        State.CoinsExhaustedThisRound = false
        State.EmptyCoinStreak = 0
        return false
    end
    return true
end

local function triggerAutoEndAfterCoins()
    if not canTriggerAutoEnd() then
        return false
    end

    if isLocalInnocent() and Config.AutoEndRoles.Innocent and not State.InnocentFlungMurdererThisRound then
        local m = getMurderer()
        if m and m ~= LocalPlayer and m.Character then
            State.InnocentFlungMurdererThisRound = true
            if not State.AutoEndTriggeredThisRound then
                State.AutoEndTriggeredThisRound = true
                Notify("Auto End Round", "All coins collected! Flinging Murderer (" .. m.Name .. ") once...")
            end
            if not State.Flinging or State.ActiveFlingTarget ~= m then
                startFling(m, "AutoEndInnocent")
            end
            return true
        end
    elseif isLocalSheriff() and Config.AutoEndRoles.Sheriff then
        local m = getMurderer()
        if m and m.Character then
            local mHRP = m.Character:FindFirstChild("HumanoidRootPart")
            local myHRP = HRP()
            if mHRP and myHRP then
                if not State.AutoEndTriggeredThisRound then
                    State.AutoEndTriggeredThisRound = true
                    Notify("Auto End Round", "All coins collected! Eliminating Murderer...")
                end
                local targetOffsetPos = mHRP.Position + Vector3.new(0, 3.5, 0)
                myHRP.Velocity = Vector3.zero
                myHRP.CFrame = CFrame.new(targetOffsetPos, mHRP.Position)
                shootMurdererDirect(m)
                return true
            end
        end
    elseif isLocalMurderer() and Config.AutoEndRoles.Murderer then
        local char = LocalPlayer.Character
        local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
        local knife = nil
        if char then
            for _, t in ipairs(char:GetChildren()) do
                if t:IsA("Tool") and t.Name:lower():find("knife") then knife = t break end
            end
        end
        if not knife and bp then
            for _, t in ipairs(bp:GetChildren()) do
                if t:IsA("Tool") and t.Name:lower():find("knife") then
                    local h = Hum()
                    if h then pcall(function() h:EquipTool(t) end) end
                    knife = t
                    break
                end
            end
        end
        local myHRP = HRP()
        local nearestPlr = nil
        local nearestDist = math.huge
        for _, p in ipairs(Players:GetPlayers()) do
            if p ~= LocalPlayer and p.Character then
                local cached = State.RoleCache[p.Name]
                if not (cached and cached.Dead) then
                    local pHum = p.Character:FindFirstChildOfClass("Humanoid")
                    local pHRP = p.Character:FindFirstChild("HumanoidRootPart")
                    if pHum and pHum.Health > 0 and pHRP and myHRP then
                        local d = (myHRP.Position - pHRP.Position).Magnitude
                        if d < nearestDist then
                            nearestDist = d
                            nearestPlr = p
                        end
                    end
                end
            end
        end
        if knife and nearestPlr and nearestPlr.Character and myHRP then
            local tHRP = nearestPlr.Character:FindFirstChild("HumanoidRootPart")
            if tHRP then
                if not State.AutoEndTriggeredThisRound then
                    State.AutoEndTriggeredThisRound = true
                    Notify("Auto End Round", "All coins collected! Eliminating remaining players...")
                end
                myHRP.Velocity = Vector3.zero
                myHRP.CFrame = CFrame.new(tHRP.Position + Vector3.new(0, 3.5, 0), tHRP.Position)
                pcall(function() knife:Activate() end)
                local ev = knife:FindFirstChild("Events")
                local stab = ev and ev:FindFirstChild("KnifeStabbed")
                local touch = ev and ev:FindFirstChild("HandleTouched")
                if stab then pcall(function() stab:FireServer() end) end
                if touch then pcall(function() touch:FireServer(tHRP) end) end
                return true
            end
        end
    end

    return false
end

-- Evasion Mode Helper: Evade when within Config.EvasionDistance of Murderer
local function tryEvasionStep()
    if not Config.EvasionMode or not State.RoundActive or LocalPlayer:GetAttribute("Alive") == false then
        return false
    end
    local m = getMurderer()
    if not m or m == LocalPlayer or not m.Character then
        return false
    end
    local mHRP = m.Character:FindFirstChild("HumanoidRootPart")
    local myHRP = HRP()
    if not mHRP or not myHRP then
        return false
    end

    local safeDist = Config.EvasionDistance
    if (myHRP.Position - mHRP.Position).Magnitude > safeDist then
        return false
    end

    if Config.CoinCollect and not hasGun() then
        local bestCoin = nil
        local bestDist = 2500
        for _, container in ipairs(findCoinContainers(false)) do
            for _, item in ipairs(container:GetDescendants()) do
                if isValidCoinPart(item) then
                    if (item.Position - mHRP.Position).Magnitude >= safeDist then
                        local d = (myHRP.Position - item.Position).Magnitude
                        if d < bestDist then
                            bestDist = d
                            bestCoin = item
                        end
                    end
                end
            end
        end

        if bestCoin and isValidCoinPart(bestCoin) then
            State.HasSeenCoinsThisRound = true
            State.EmptyCoinStreak = 0
            State.CoinsExhaustedThisRound = false
            local dist = (myHRP.Position - bestCoin.Position).Magnitude
            local duration = math.max(dist / math.clamp(Config.CoinSpeed, 15, 25), 0.05)
            stopCoinTween()
            local tw = TweenService:Create(myHRP, TweenInfo.new(duration, Enum.EasingStyle.Linear), { CFrame = CFrame.new(bestCoin.Position) })
            State.ActiveCoinTween = tw
            tw:Play()
            local tStart = tick()
            while (tick() - tStart) < duration and Config.EvasionMode and Config.CoinCollect and State.RoundActive and not State.Unloaded and isValidCoinPart(bestCoin) do
                local curH = HRP()
                if curH then
                    curH.Velocity = Vector3.zero
                end
                RunService.Heartbeat:Wait()
            end
            stopCoinTween()
            local curH = HRP()
            if curH and isValidCoinPart(bestCoin) then
                pcall(function()
                    firetouchinterest(curH, bestCoin, 0)
                    firetouchinterest(curH, bestCoin, 1)
                end)
                State.CoinsCollectedCount = State.CoinsCollectedCount + 1
            end
            return true
        end
    end

    -- Fallback or Coin Collection disabled: teleport to nearest player >= safeDist away from Murderer
    stopCoinTween()
    if (tick() - State.LastEvadeTime) < 0.25 then
        return true
    end

    local bestPlrHRP = nil
    local bestPlrDist = math.huge
    for _, p in ipairs(Players:GetPlayers()) do
        if p ~= LocalPlayer and p ~= m and p.Character then
            local cached = State.RoleCache[p.Name]
            local pHum = p.Character:FindFirstChildOfClass("Humanoid")
            local pHRP = p.Character:FindFirstChild("HumanoidRootPart")
            if not (cached and cached.Dead) and (not pHum or pHum.Health > 0) and pHRP then
                if (pHRP.Position - mHRP.Position).Magnitude >= safeDist then
                    local d = (myHRP.Position - pHRP.Position).Magnitude
                    if d < bestPlrDist then
                        bestPlrDist = d
                        bestPlrHRP = pHRP
                    end
                end
            end
        end
    end

    if bestPlrHRP then
        myHRP.Velocity = Vector3.zero
        myHRP.CFrame = bestPlrHRP.CFrame + Vector3.new(0, 2, 0)
        State.LastEvadeTime = tick()
        return true
    end

    return false
end

-- Coin Collection Loop (Moves smoothly to nearest coin, fires touch/collect safely, never locks jump, and only marks exhausted once coins spawned and were cleared)
addThread(function()
    while not State.Unloaded do
        task.wait(0.06)
        if not State.RoundActive or LocalPlayer:GetAttribute("Alive") == false then
            stopCoinTween()
            continue
        end

        if Config.CoinCollect and not hasGun() then
            if Config.EvasionMode and tryEvasionStep() then
                continue
            end
            local myHRP = HRP()
            local myHum = Hum()
            if myHRP and myHum and myHum.Health > 0 then
                local bestCoin = nil
                local bestDist = 5000
                for _, container in ipairs(findCoinContainers(false)) do
                    for _, item in ipairs(container:GetDescendants()) do
                        local cPart = getCoinCollectPart(item)
                        if cPart then
                            local d = (myHRP.Position - cPart.Position).Magnitude
                            if d < bestDist then
                                bestDist = d
                                bestCoin = cPart
                            end
                        end
                    end
                end

                if not bestCoin then
                    for _, container in ipairs(findCoinContainers(true)) do
                        for _, item in ipairs(container:GetDescendants()) do
                            local cPart = getCoinCollectPart(item)
                            if cPart then
                                local d = (myHRP.Position - cPart.Position).Magnitude
                                if d < bestDist then
                                    bestDist = d
                                    bestCoin = cPart
                                end
                            end
                        end
                    end
                end

                if bestCoin and getCoinCollectPart(bestCoin) then
                    State.HasSeenCoinsThisRound = true
                    State.EmptyCoinStreak = 0
                    State.CoinsExhaustedThisRound = false

                    local goalCF = CFrame.new(bestCoin.Position)
                    local dist = (myHRP.Position - goalCF.Position).Magnitude
                    local speed = math.clamp(Config.CoinSpeed, 15, 25)
                    local duration = math.max(dist / speed, 0.02)

                    stopCoinTween()
                    local tw = TweenService:Create(myHRP, TweenInfo.new(duration, Enum.EasingStyle.Linear), { CFrame = goalCF })
                    State.ActiveCoinTween = tw
                    tw:Play()

                    local tStart = tick()
                    while (tick() - tStart) < (duration + 0.15) and Config.CoinCollect and State.RoundActive and not State.Unloaded and bestCoin.Parent and getCoinCollectPart(bestCoin) do
                        local curH = HRP()
                        if curH then
                            curH.AssemblyLinearVelocity = Vector3.zero
                            curH.AssemblyAngularVelocity = Vector3.zero
                            if (curH.Position - bestCoin.Position).Magnitude <= 6 then
                                collectCoinPart(bestCoin)
                                if not bestCoin.Parent or not getCoinCollectPart(bestCoin) then
                                    break
                                end
                            end
                        end
                        RunService.Heartbeat:Wait()
                    end

                    stopCoinTween()
                    local finalH = HRP()
                    if finalH and bestCoin and bestCoin.Parent then
                        finalH.CFrame = CFrame.new(bestCoin.Position)
                        collectCoinPart(bestCoin)
                    end
                else
                    stopCoinTween()
                    -- Require that coins were actually seen in this round and 12 consecutive empty scans (~0.72s) pass before considering coin collection finished
                    if State.HasSeenCoinsThisRound and State.CoinsCollectedCount > 0 then
                        State.EmptyCoinStreak = State.EmptyCoinStreak + 1
                        if State.EmptyCoinStreak >= 12 then
                            State.CoinsExhaustedThisRound = true
                            triggerAutoEndAfterCoins()
                        end
                    end
                end
            end
        else
            stopCoinTween()
            if State.CoinsExhaustedThisRound then
                triggerAutoEndAfterCoins()
            end
        end
    end
end)

-- Role Tasks: Evasion Mode (when CoinCollect off), Auto Kill All (Murderer), & Auto Kill Murderer (Sheriff/Gun)
addThread(function()
    local lastShot = 0
    while not State.Unloaded do
        RunService.Heartbeat:Wait()
        if not State.RoundActive or LocalPlayer:GetAttribute("Alive") == false then
            continue
        end

        if Config.EvasionMode and not Config.CoinCollect then
            tryEvasionStep()
        end

        if State.CoinsExhaustedThisRound and Config.AutoEndRoundAfterCoins then
            triggerAutoEndAfterCoins()
        end

        -- 1. Auto Kill All (Murderer)
        if Config.AutoKillAll and isLocalMurderer() then
            local char = LocalPlayer.Character
            local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
            local knife = nil
            if char then
                for _, t in ipairs(char:GetChildren()) do
                    if t:IsA("Tool") and t.Name:lower():find("knife") then knife = t break end
                end
            end
            if not knife and bp then
                for _, t in ipairs(bp:GetChildren()) do
                    if t:IsA("Tool") and t.Name:lower():find("knife") then
                        local h = Hum()
                        if h then pcall(function() h:EquipTool(t) end) end
                        knife = t
                        break
                    end
                end
            end

            if knife and char then
                local myHRP = HRP()
                local nearestPlr = nil
                local nearestDist = 2500
                for _, p in ipairs(Players:GetPlayers()) do
                    if p ~= LocalPlayer and p.Character then
                        local cached = State.RoleCache[p.Name]
                        if not (cached and cached.Dead) then
                            local pHum = p.Character:FindFirstChildOfClass("Humanoid")
                            local pHRP = p.Character:FindFirstChild("HumanoidRootPart")
                            if pHum and pHum.Health > 0 and pHRP then
                                local d = (myHRP.Position - pHRP.Position).Magnitude
                                if d <= nearestDist then
                                    nearestDist = d
                                    nearestPlr = p
                                end
                            end
                        end
                    end
                end

                if nearestPlr and nearestPlr.Character and myHRP then
                    local tHRP = nearestPlr.Character:FindFirstChild("HumanoidRootPart")
                    if tHRP then
                        myHRP.Velocity = Vector3.zero
                        myHRP.CFrame = CFrame.new(tHRP.Position + Vector3.new(0, 3.5, 0), tHRP.Position)
                        pcall(function() knife:Activate() end)
                        local ev = knife:FindFirstChild("Events")
                        local stab = ev and ev:FindFirstChild("KnifeStabbed")
                        local touch = ev and ev:FindFirstChild("HandleTouched")
                        if stab then pcall(function() stab:FireServer() end) end
                        if touch then pcall(function() touch:FireServer(tHRP) end) end
                    end
                end
            end
        end

        -- 2. Gun Cycle (when you have gun): shoot for 0.35s, go to lobby for 4s (no teleporting to murderer), then TP to murderer & shoot 0.35s repeatedly until murderer dies
        if Config.AutoKillMurderer and hasGun() then
            local m = getMurderer()
            if m and m.Character then
                local mHum = m.Character:FindFirstChildOfClass("Humanoid")
                local mHRP = m.Character:FindFirstChild("HumanoidRootPart")
                local myHRP = HRP()
                if mHum and mHum.Health > 0 and mHRP and myHRP then
                    -- Phase A: Shoot for 0.35s while positioned at target offset
                    local shootStart = tick()
                    while (tick() - shootStart) < 0.35 and not State.Unloaded and Config.AutoKillMurderer and hasGun() and State.RoundActive do
                        local curM = getMurderer()
                        if not curM or not curM.Character then break end
                        local curMHum = curM.Character:FindFirstChildOfClass("Humanoid")
                        local curMHRP = curM.Character:FindFirstChild("HumanoidRootPart")
                        local curHRP = HRP()
                        if not curMHum or curMHum.Health <= 0 or not curMHRP or not curHRP then break end

                        local targetOffsetPos = curMHRP.Position + Vector3.new(0, 3.5, 0)
                        curHRP.AssemblyLinearVelocity = Vector3.zero
                        curHRP.AssemblyAngularVelocity = Vector3.zero
                        curHRP.Velocity = Vector3.zero
                        curHRP.CFrame = CFrame.new(targetOffsetPos, curMHRP.Position)

                        if (tick() - lastShot) >= 0.12 then
                            if shootMurdererDirect(curM) then
                                lastShot = tick()
                            end
                        end
                        RunService.Heartbeat:Wait()
                    end

                    -- Check if murderer is still alive before going to lobby for 4 seconds
                    local checkM = getMurderer()
                    local checkMHum = checkM and checkM.Character and checkM.Character:FindFirstChildOfClass("Humanoid")
                    if checkM and checkMHum and checkMHum.Health > 0 and not State.Unloaded and Config.AutoKillMurderer and hasGun() and State.RoundActive then
                        local lobbyPos = Vector3.new(0, 150, 0)
                        local lobbySpawn = workspace:FindFirstChild("Lobby")
                        if lobbySpawn and lobbySpawn:IsA("BasePart") then
                            lobbyPos = lobbySpawn.Position + Vector3.new(0, 4, 0)
                        elseif lobbySpawn and lobbySpawn:IsA("Model") then
                            local sp = lobbySpawn:FindFirstChildWhichIsA("SpawnLocation", true) or lobbySpawn:FindFirstChildWhichIsA("BasePart", true)
                            if sp then
                                lobbyPos = sp.Position + Vector3.new(0, 4, 0)
                            end
                        end

                        local lobbyStart = tick()
                        while (tick() - lobbyStart) < 4.0 and not State.Unloaded and Config.AutoKillMurderer and hasGun() and State.RoundActive do
                            local curHRP = HRP()
                            if curHRP then
                                curHRP.AssemblyLinearVelocity = Vector3.zero
                                curHRP.AssemblyAngularVelocity = Vector3.zero
                                curHRP.Velocity = Vector3.zero
                                curHRP.CFrame = CFrame.new(lobbyPos)
                            end
                            local liveM = getMurderer()
                            local liveMHum = liveM and liveM.Character and liveM.Character:FindFirstChildOfClass("Humanoid")
                            if not liveM or not liveMHum or liveMHum.Health <= 0 then
                                break
                            end
                            RunService.Heartbeat:Wait()
                        end
                    end
                end
            end
        end
    end
end)

-- Restore character physics/collisions cleanly so flinging never leaves you noclipping through the floor
local function restoreCharacterCollisions(char)
    if not char then return end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            if part.Name == "HumanoidRootPart" then
                part.CanCollide = false
            else
                part.CanCollide = true
            end
            part.AssemblyLinearVelocity = Vector3.zero
            part.AssemblyAngularVelocity = Vector3.zero
        end
    end
end

-- Fling Engine (Supports Manual Target Fling, Auto Fling Murderer, Auto Fling Sheriff, and AutoEndInnocent; returns +10 studs above start CFrame when stopped)
startFling = function(targetPlr, mode)
    if not targetPlr or not targetPlr.Parent or not targetPlr.Character then return false end
    local myHRP = HRP()
    if not myHRP then return false end
    stopCoinTween()
    if not State.Flinging or not State.FlingStartCFrame then
        State.FlingStartCFrame = myHRP.CFrame
    end
    State.Flinging = true
    State.ActiveFlingMode = mode or "Manual"
    State.ActiveFlingTarget = targetPlr
    if syncFlingButtonUI then
        syncFlingButtonUI()
    end
    return true
end

stopFling = function(returnToStart)
    local wasFlinging = State.Flinging
    State.Flinging = false
    State.ActiveFlingMode = nil
    State.ActiveFlingTarget = nil
    local char = LocalPlayer.Character
    local myHRP = HRP()
    local hum = Hum()
    if myHRP then
        myHRP.AssemblyLinearVelocity = Vector3.zero
        myHRP.AssemblyAngularVelocity = Vector3.zero
        myHRP.Velocity = Vector3.zero
        myHRP.RotVelocity = Vector3.zero
        if returnToStart and State.FlingStartCFrame then
            myHRP.CFrame = State.FlingStartCFrame + Vector3.new(0, 10, 0)
        end
    end
    if hum then
        pcall(function()
            hum:ChangeState(Enum.HumanoidStateType.GettingUp)
            hum:ChangeState(Enum.HumanoidStateType.Running)
        end)
    end
    if not Config.Noclip and char then
        restoreCharacterCollisions(char)
        task.delay(0.05, function()
            if not State.Unloaded and not Config.Noclip and not State.Flinging then
                restoreCharacterCollisions(LocalPlayer.Character)
            end
        end)
    end
    State.FlingStartCFrame = nil
    if wasFlinging and syncFlingButtonUI then
        syncFlingButtonUI()
    end
end

addThread(function()
    local lastPos = nil
    local lastCheckTime = tick()
    local trackedTarget = nil
    while not State.Unloaded do
        RunService.Heartbeat:Wait()

        -- Auto Fling Murderer / Sheriff triggers during active rounds
        if State.RoundActive and LocalPlayer:GetAttribute("Alive") ~= false then
            if State.ActiveFlingMode ~= "Manual" and State.ActiveFlingMode ~= "AutoEndInnocent" then
                local autoTarget = nil
                local autoMode = nil
                if Config.AutoFlingMurderer then
                    local m = getMurderer()
                    if m and m ~= LocalPlayer and m.Character then
                        autoTarget = m
                        autoMode = "Murderer"
                    end
                end
                if not autoTarget and Config.AutoFlingSheriff then
                    local s = getSheriff()
                    if s and s ~= LocalPlayer and s.Character then
                        autoTarget = s
                        autoMode = "Sheriff"
                    end
                end

                if autoTarget then
                    if not State.Flinging or State.ActiveFlingTarget ~= autoTarget then
                        if State.Flinging and State.ActiveFlingTarget ~= autoTarget then
                            lastPos = nil
                        end
                        startFling(autoTarget, autoMode)
                    end
                elseif State.Flinging and (State.ActiveFlingMode == "Murderer" or State.ActiveFlingMode == "Sheriff") then
                    stopFling(true)
                    lastPos = nil
                end
            end
        elseif State.Flinging and (State.ActiveFlingMode == "Murderer" or State.ActiveFlingMode == "Sheriff" or State.ActiveFlingMode == "AutoEndInnocent") then
            stopFling(true)
            lastPos = nil
        end

        if State.Flinging then
            local target = (State.ActiveFlingMode == "Manual") and State.SelectedTarget or State.ActiveFlingTarget
            if not target or not target.Parent or not target.Character then
                local wasAuto = (State.ActiveFlingMode ~= "Manual")
                if State.ActiveFlingMode == "AutoEndInnocent" then
                    State.InnocentFlungMurdererThisRound = true
                end
                stopFling(true)
                lastPos = nil
                trackedTarget = nil
                if not wasAuto then
                    Notify("Target Fling", "Target left. Returned 10 studs above start.")
                end
                continue
            end

            if trackedTarget ~= target then
                trackedTarget = target
                lastPos = nil
            end

            local tHum = target.Character:FindFirstChildOfClass("Humanoid")
            if tHum and tHum.Health <= 0 then
                local wasAuto = (State.ActiveFlingMode ~= "Manual")
                stopFling(true)
                lastPos = nil
                trackedTarget = nil
                if not wasAuto then
                    Notify("Target Fling", "Target eliminated. Returned 10 studs above start.")
                end
                continue
            end

            local tHRP = target.Character:FindFirstChild("HumanoidRootPart")
            local myHRP = HRP()
            if not tHRP or not myHRP then
                continue
            end

            if not State.FlingStartCFrame then
                State.FlingStartCFrame = myHRP.CFrame
            end

            local now = tick()
            if not lastPos then
                lastPos = tHRP.Position
                lastCheckTime = now
            elseif (now - lastCheckTime) >= 1.0 then
                local displacement = (tHRP.Position - lastPos).Magnitude
                if displacement >= 200 then
                    local modeLabel = State.ActiveFlingMode or "Target"
                    if modeLabel == "AutoEndInnocent" then
                        State.InnocentFlungMurdererThisRound = true
                    end
                    stopFling(true)
                    lastPos = nil
                    trackedTarget = nil
                    Notify("Fling Complete", modeLabel .. " flung (" .. math.floor(displacement) .. " studs/s)! Returned +10 studs above start.")
                    continue
                end
                lastPos = tHRP.Position
                lastCheckTime = now
            end

            myHRP.CFrame = tHRP.CFrame * CFrame.Angles(math.rad(math.random(-180, 180)), math.rad(math.random(-180, 180)), math.rad(math.random(-180, 180)))
            myHRP.AssemblyLinearVelocity = Vector3.new(9e5, 9e5, 9e5)
            myHRP.AssemblyAngularVelocity = Vector3.new(9e5, 9e5, 9e5)
            myHRP.Velocity = Vector3.new(9e5, 9e5, 9e5)
            myHRP.RotVelocity = Vector3.new(9e5, 9e5, 9e5)
        else
            lastPos = nil
            trackedTarget = nil
        end
    end
end)

-- Audio Player System & Game Audio Muting (keeps OceanHubAudio playing)
local Audio = Instance.new("Sound")
Audio.Name = "OceanHubAudio"
Audio.Volume = 0.5
Audio.Looped = false
Audio.Parent = SoundService

local MutedSoundVolumes = {}

local function shouldKeepSound(snd)
    if not snd or not snd:IsA("Sound") then return true end
    if snd == Audio or snd.Name == "OceanHubAudio" then return true end
    if snd:IsDescendantOf(SoundService) and snd.Name == "OceanHubAudio" then return true end
    return false
end

local function applyGameAudioMuteState()
    if Config.MuteGameAudioExceptPlayer and not State.Unloaded then
        for _, obj in ipairs(game:GetDescendants()) do
            if obj:IsA("Sound") and not shouldKeepSound(obj) then
                if MutedSoundVolumes[obj] == nil then
                    MutedSoundVolumes[obj] = obj.Volume
                end
                pcall(function()
                    obj.Volume = 0
                end)
            end
        end
    else
        for snd, prevVol in pairs(MutedSoundVolumes) do
            if snd and snd.Parent and snd:IsA("Sound") and not shouldKeepSound(snd) then
                pcall(function()
                    snd.Volume = prevVol
                end)
            end
        end
        table.clear(MutedSoundVolumes)
    end
end

addConn(game.DescendantAdded:Connect(function(desc)
    if State.Unloaded or not Config.MuteGameAudioExceptPlayer then return end
    if desc:IsA("Sound") and not shouldKeepSound(desc) then
        if MutedSoundVolumes[desc] == nil then
            MutedSoundVolumes[desc] = desc.Volume
        end
        pcall(function()
            desc.Volume = 0
        end)
    end
end))

local function normalizeId(raw)
    local digits = string.match(tostring(raw or ""), "%d+")
    if digits and #digits > 0 then
        return "rbxassetid://" .. digits
    end
    return "rbxassetid://1842304556"
end

local function updateAudioPlayback()
    if State.Unloaded then return end
    if Config.AudioMode == "Off" then
        Audio:Stop()
    elseif Config.AudioMode == "Playlist" then
        local track = CHRISTMAS_PLAYLIST[State.PlaylistIndex] or CHRISTMAS_PLAYLIST[1]
        Audio.Looped = false
        Audio.SoundId = normalizeId(track.id)
        Audio:Play()
    elseif Config.AudioMode == "Custom" then
        Audio.Looped = true
        Audio.SoundId = normalizeId(Config.CustomSongId)
        Audio:Play()
    end
end

addConn(Audio.Ended:Connect(function()
    if State.Unloaded then return end
    if Config.AudioMode == "Playlist" then
        State.PlaylistIndex = (State.PlaylistIndex % #CHRISTMAS_PLAYLIST) + 1
        updateAudioPlayback()
    end
end))

updateAudioPlayback()

-- ============================================================================
-- OCEAN HUB | MM2 GUI CONSTRUCTION
-- ============================================================================
local MainFrame = Instance.new("Frame")
MainFrame.Name = "MainFrame"
MainFrame.Size = UDim2.new(0, 440, 0, 310)
MainFrame.Position = UDim2.new(0.5, -220, 0.5, -155)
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
TitleLbl.Text = "Ocean Hub | MM2"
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

local function setMinimized(min)
    State.Minimized = min
    MainFrame.Visible = not min
    SquareToggle.Visible = min
end

addConn(MinBtn.MouseButton1Click:Connect(function()
    setMinimized(true)
end))
addConn(SquareToggle.MouseButton1Click:Connect(function()
    setMinimized(false)
end))

-- Horizontal Tab Bar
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

-- Pages Container
local PagesHolder = Instance.new("Frame")
PagesHolder.Name = "PagesHolder"
PagesHolder.Size = UDim2.new(1, -16, 1, -84)
PagesHolder.Position = UDim2.new(0, 8, 0, 72)
PagesHolder.BackgroundTransparency = 1
PagesHolder.Parent = MainFrame

-- Bottom-Right Resize Handle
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
    addConn(ResizeHandle.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            resizing = true
            startMouse = input.Position
            startSize = MainFrame.Size
            local endC
            endC = input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then
                    resizing = false
                    if endC then endC:Disconnect() end
                end
            end)
            addConn(endC)
        end
    end))
    addConn(UserInputService.InputChanged:Connect(function(input)
        if resizing and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            local delta = input.Position - startMouse
            local newW = math.clamp(startSize.X.Offset + delta.X, 340, 720)
            local newH = math.clamp(startSize.Y.Offset + delta.Y, 240, 560)
            MainFrame.Size = UDim2.new(0, newW, 0, newH)
        end
    end))
end

local Tabs = {}
local TabButtons = {}

local function selectTab(name)
    State.ActiveTab = name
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
    btn.Size = UDim2.new(0, 78, 0, 22)
    btn.BackgroundColor3 = Theme.Card
    btn.Font = Enum.Font.GothamBold
    btn.TextSize = 11
    btn.TextColor3 = Theme.SubText
    btn.Text = name
    btn.BorderSizePixel = 0
    btn.Parent = TabBar

    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 5)
    c.Parent = btn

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
    pad.PaddingBottom = UDim.new(0, 8)
    pad.PaddingRight = UDim.new(0, 4)
    pad.Parent = page

    Tabs[name] = page
    TabButtons[name] = btn

    addConn(btn.MouseButton1Click:Connect(function()
        selectTab(name)
    end))

    return page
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
    local function setVal(newVal, silent)
        val = newVal
        btn.Text = val and "ON" or "OFF"
        btn.BackgroundColor3 = val and Theme.Accent or Color3.fromRGB(30, 50, 75)
        btn.TextColor3 = val and Color3.fromRGB(8, 18, 30) or Theme.SubText
        if not silent and callback then
            callback(val)
        end
    end

    setVal(defaultVal, true)
    addConn(btn.MouseButton1Click:Connect(function()
        setVal(not val, false)
    end))

    return { Set = setVal, Get = function() return val end }
end

local function addSlider(parent, labelText, minVal, maxVal, defaultVal, step, callback)
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, 0, 0, 42)
    row.BackgroundColor3 = Theme.Card
    row.BorderSizePixel = 0
    row.Parent = parent

    local rc = Instance.new("UICorner")
    rc.CornerRadius = UDim.new(0, 6)
    rc.Parent = row

    local lbl = Instance.new("TextLabel")
    lbl.Size = UDim2.new(1, -20, 0, 18)
    lbl.Position = UDim2.new(0, 10, 0, 3)
    lbl.BackgroundTransparency = 1
    lbl.Font = Enum.Font.GothamMedium
    lbl.TextSize = 12
    lbl.TextColor3 = Theme.Text
    lbl.TextXAlignment = Enum.TextXAlignment.Left
    lbl.Text = string.format("%s: %s", labelText, tostring(defaultVal))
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

    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(math.clamp((defaultVal - minVal) / (maxVal - minVal), 0, 1), 0, 1, 0)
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
        fill.Size = UDim2.new((snapped - minVal) / (maxVal - minVal), 0, 1, 0)
        lbl.Text = string.format("%s: %s", labelText, tostring(snapped))
        if callback then callback(snapped) end
    end

    addConn(trackBg.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = true
            updateFromX(input.Position.X)
        end
    end))
    addConn(UserInputService.InputChanged:Connect(function(input)
        if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            updateFromX(input.Position.X)
        end
    end))
    addConn(UserInputService.InputEnded:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            dragging = false
        end
    end))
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

    addConn(btn.MouseButton1Click:Connect(function()
        if callback then callback(btn) end
    end))
    return btn
end

-- ============================================================================
-- TABS:
-- Role Tasks, Coin, Visuals, Target, Character, Misc
-- ============================================================================
local RoleTasksPage = createTab("Role Tasks", 1)
local CoinPage = createTab("Coin", 2)
local VisualsPage = createTab("Visuals", 3)
local TargetPage = createTab("Target", 4)
local CharacterPage = createTab("Character", 5)
local MiscPage = createTab("Misc", 6)

-- TAB 1: ROLE TASKS
addToggle(RoleTasksPage, "Silent Aim", Config.SilentAim, function(v)
    Config.SilentAim = v
end)
addToggle(RoleTasksPage, "Get Gun (TP to Dead Sheriff)", Config.GetGun, function(v)
    Config.GetGun = v
end)
addSlider(RoleTasksPage, "Get Gun TP Duration (s)", 0.05, 1.0, Config.GetGunDuration, 0.05, function(v)
    Config.GetGunDuration = v
end)
addToggle(RoleTasksPage, "Auto Kill All (Murderer)", Config.AutoKillAll, function(v)
    Config.AutoKillAll = v
end)
addToggle(RoleTasksPage, "Auto Kill Murderer (Sheriff/Gun)", Config.AutoKillMurderer, function(v)
    Config.AutoKillMurderer = v
end)

-- TAB 2: COIN
addToggle(CoinPage, "Coin Collection (2500 Studs)", Config.CoinCollect, function(v)
    Config.CoinCollect = v
    if not v then
        stopCoinTween()
    end
end)
addSlider(CoinPage, "Collection Speed (Studs/s)", 15, 25, Config.CoinSpeed, 1, function(v)
    Config.CoinSpeed = v
end)
addToggle(CoinPage, "Evasion Mode", Config.EvasionMode, function(v)
    Config.EvasionMode = v
end)
addSlider(CoinPage, "Evasion Distance (Studs)", 30, 50, Config.EvasionDistance, 1, function(v)
    Config.EvasionDistance = v
end)
addToggle(CoinPage, "Auto End Round After Coin Collection", Config.AutoEndRoundAfterCoins, function(v)
    Config.AutoEndRoundAfterCoins = v
    if v and canTriggerAutoEnd() then
        triggerAutoEndAfterCoins()
    end
end)
addToggle(CoinPage, "  • Innocent: Flings Murderer", Config.AutoEndRoles.Innocent, function(v)
    Config.AutoEndRoles.Innocent = v
end)
addToggle(CoinPage, "  • Sheriff: Kills Murderer", Config.AutoEndRoles.Sheriff, function(v)
    Config.AutoEndRoles.Sheriff = v
end)
addToggle(CoinPage, "  • Murderer: Kills All", Config.AutoEndRoles.Murderer, function(v)
    Config.AutoEndRoles.Murderer = v
end)

-- TAB 3: VISUALS
addToggle(VisualsPage, "Player Role ESP", Config.PlayerESP, function(v)
    Config.PlayerESP = v
    refreshAllVisuals()
end)
addButton(VisualsPage, "Visual Style: Dot (Click to Switch)", Theme.Card, function(btn)
    Config.VisualStyle = (Config.VisualStyle == "Dot") and "Box" or "Dot"
    btn.Text = "Visual Style: " .. Config.VisualStyle .. " (Click to Switch)"
    refreshAllVisuals()
end)
addToggle(VisualsPage, "Coin ESP (Yellow)", Config.CoinESP, function(v)
    Config.CoinESP = v
    updateCoinESP()
end)
addToggle(VisualsPage, "FPS & Ping Counter (Top Center)", Config.FpsPing, function(v)
    Config.FpsPing = v
    StatsPill.Visible = v
end)
addToggle(VisualsPage, "Notifications", Config.Notifications, function(v)
    Config.Notifications = v
end)
addButton(VisualsPage, "Notification Side: Right (Click to Switch)", Theme.Card, function(btn)
    Config.NotifSide = (Config.NotifSide == "Right") and "Left" or "Right"
    btn.Text = "Notification Side: " .. Config.NotifSide .. " (Click to Switch)"
    updateNotifSide()
end)

-- TAB 4: TARGET (Row layout: [Button] [Username] [Role] + Fling Murderer/Sheriff + Anti Fling)
local PlayerListFrame = Instance.new("Frame")
PlayerListFrame.Name = "PlayerListFrame"
PlayerListFrame.Size = UDim2.new(1, 0, 0, 110)
PlayerListFrame.BackgroundColor3 = Theme.TabBar
PlayerListFrame.BorderSizePixel = 0
PlayerListFrame.Parent = TargetPage

local plCorner = Instance.new("UICorner")
plCorner.CornerRadius = UDim.new(0, 6)
plCorner.Parent = PlayerListFrame

local PlayerScroll = Instance.new("ScrollingFrame")
PlayerScroll.Size = UDim2.new(1, -6, 1, -6)
PlayerScroll.Position = UDim2.new(0, 3, 0, 3)
PlayerScroll.BackgroundTransparency = 1
PlayerScroll.BorderSizePixel = 0
PlayerScroll.ScrollBarThickness = 2
PlayerScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
PlayerScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
PlayerScroll.Parent = PlayerListFrame

local psLayout = Instance.new("UIListLayout")
psLayout.Padding = UDim.new(0, 4)
psLayout.SortOrder = Enum.SortOrder.LayoutOrder
psLayout.Parent = PlayerScroll

local playerRowButtons = {}

local function rebuildPlayerRows()
    for _, item in ipairs(playerRowButtons) do
        if item and item.Parent then item:Destroy() end
    end
    table.clear(playerRowButtons)

    local idx = 0
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer then
            idx = idx + 1
            local role = getRole(plr)
            local isSelected = (State.SelectedTarget == plr)

            local row = Instance.new("Frame")
            row.Name = "TargetRow_" .. plr.Name
            row.LayoutOrder = idx
            row.Size = UDim2.new(1, 0, 0, 26)
            row.BackgroundColor3 = isSelected and Color3.fromRGB(22, 54, 88) or Theme.Card
            row.BorderSizePixel = 0
            row.Parent = PlayerScroll

            local rc = Instance.new("UICorner")
            rc.CornerRadius = UDim.new(0, 5)
            rc.Parent = row

            local selBtn = Instance.new("TextButton")
            selBtn.Size = UDim2.new(0, 68, 0, 20)
            selBtn.Position = UDim2.new(0, 4, 0.5, -10)
            selBtn.BackgroundColor3 = isSelected and Theme.Accent or Theme.AccentDark
            selBtn.Font = Enum.Font.GothamBold
            selBtn.TextSize = 10
            selBtn.TextColor3 = isSelected and Color3.fromRGB(8, 18, 30) or Theme.Text
            selBtn.Text = isSelected and "Selected" or "Select"
            selBtn.BorderSizePixel = 0
            selBtn.Parent = row

            local sbc = Instance.new("UICorner")
            sbc.CornerRadius = UDim.new(0, 4)
            sbc.Parent = selBtn

            local nameLbl = Instance.new("TextLabel")
            nameLbl.Size = UDim2.new(0.52, -76, 1, 0)
            nameLbl.Position = UDim2.new(0, 76, 0, 0)
            nameLbl.BackgroundTransparency = 1
            nameLbl.Font = Enum.Font.GothamMedium
            nameLbl.TextSize = 11
            nameLbl.TextColor3 = Theme.Text
            nameLbl.TextXAlignment = Enum.TextXAlignment.Left
            nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
            nameLbl.Text = plr.Name
            nameLbl.Parent = row

            local roleLbl = Instance.new("TextLabel")
            roleLbl.Size = UDim2.new(0.45, -6, 1, 0)
            roleLbl.Position = UDim2.new(0.55, 0, 0, 0)
            roleLbl.BackgroundTransparency = 1
            roleLbl.Font = Enum.Font.GothamBold
            roleLbl.TextSize = 11
            roleLbl.TextColor3 = ROLE_COLORS[role] or ROLE_COLORS.Innocent
            roleLbl.TextXAlignment = Enum.TextXAlignment.Right
            roleLbl.Text = role
            roleLbl.Parent = row

            addConn(selBtn.MouseButton1Click:Connect(function()
                State.SelectedTarget = plr
                rebuildPlayerRows()
                Notify("Target Selected", plr.Name .. " [" .. role .. "]")
            end))

            table.insert(playerRowButtons, row)
        end
    end
end

rebuildPlayerRows()

addThread(function()
    while not State.Unloaded do
        task.wait(1)
        if State.RefreshTargetListDirty or State.ActiveTab == "Target" then
            rebuildPlayerRows()
            State.RefreshTargetListDirty = false
        end
    end
end)

local flingBtn = addButton(TargetPage, "Fling Target: OFF", Theme.AccentDark, function(btn)
    if State.Flinging and State.ActiveFlingMode == "Manual" then
        stopFling(true)
        Notify("Target Fling", "Stopped and returned +10 studs above start.")
        return
    end
    if not State.SelectedTarget or not State.SelectedTarget.Parent then
        Notify("Target", "Select a target player first.")
        return
    end
    if startFling(State.SelectedTarget, "Manual") then
        Notify("Target Fling", "Flinging " .. State.SelectedTarget.Name)
    end
end)

syncFlingButtonUI = function()
    if not flingBtn then return end
    if State.Flinging and State.ActiveFlingMode == "Manual" and State.ActiveFlingTarget then
        flingBtn.Text = "Fling Target: ON (" .. State.ActiveFlingTarget.Name .. ")"
        flingBtn.BackgroundColor3 = Theme.Danger
    else
        flingBtn.Text = "Fling Target: OFF"
        flingBtn.BackgroundColor3 = Theme.AccentDark
    end
end

addToggle(TargetPage, "Fling Murderer", Config.AutoFlingMurderer, function(v)
    Config.AutoFlingMurderer = v
    if not v and State.ActiveFlingMode == "Murderer" then
        stopFling(true)
    end
end)

addToggle(TargetPage, "Fling Sheriff", Config.AutoFlingSheriff, function(v)
    Config.AutoFlingSheriff = v
    if not v and State.ActiveFlingMode == "Sheriff" then
        stopFling(true)
    end
end)

addToggle(TargetPage, "Anti Fling", Config.AntiFling, function(v)
    Config.AntiFling = v
    if not v then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then
                for _, part in ipairs(plr.Character:GetDescendants()) do
                    if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
                        part.CanCollide = true
                    end
                end
            end
        end
    end
end)

addButton(TargetPage, "Teleport to Target", Theme.Card, function()
    local t = State.SelectedTarget
    local myHRP = HRP()
    if t and t.Character and myHRP then
        local tHRP = t.Character:FindFirstChild("HumanoidRootPart")
        if tHRP then
            myHRP.CFrame = tHRP.CFrame + Vector3.new(0, 3, 2)
            Notify("Teleport", "Teleported to " .. t.Name)
        end
    else
        Notify("Target", "Target has no character.")
    end
end)

addButton(TargetPage, "Spectate Target: OFF", Theme.Card, function(btn)
    local t = State.SelectedTarget
    State.Spectating = not State.Spectating
    if State.Spectating and t and t.Character then
        local hum = t.Character:FindFirstChildOfClass("Humanoid")
        if hum then
            workspace.CurrentCamera.CameraSubject = hum
            btn.Text = "Spectate Target: ON (" .. t.Name .. ")"
            return
        end
    end
    State.Spectating = false
    local myHum = Hum()
    if myHum then
        workspace.CurrentCamera.CameraSubject = myHum
    end
    btn.Text = "Spectate Target: OFF"
end)

-- TAB 5: CHARACTER
addSlider(CharacterPage, "WalkSpeed", 16, 150, Config.WalkSpeed, 1, function(v)
    Config.WalkSpeed = v
    local h = Hum()
    if h then h.WalkSpeed = v end
end)
addSlider(CharacterPage, "JumpHeight", 7.2, 100, Config.JumpHeight, 0.5, function(v)
    Config.JumpHeight = v
    local h = Hum()
    if h then
        h.UseJumpPower = false
        h.JumpHeight = v
    end
end)
addToggle(CharacterPage, "Noclip", Config.Noclip, function(v)
    Config.Noclip = v
    if not v and LocalPlayer.Character then
        for _, p in ipairs(LocalPlayer.Character:GetDescendants()) do
            if p:IsA("BasePart") and p.Name ~= "HumanoidRootPart" then
                p.CanCollide = true
            end
        end
    end
end)
addToggle(CharacterPage, "Infinite Jump", Config.InfJump, function(v)
    Config.InfJump = v
end)
addSlider(CharacterPage, "UI Scale", 0.75, 1.5, 1.0, 0.05, function(v)
    UIScaleObj.Scale = v
end)

-- TAB 6: MISC (Auto Chat Roles, Mute All Audio Except Player, Audio Player mutually exclusive options, Custom Song ID, Server Hop, Red Unload)
addToggle(MiscPage, "Auto Chat Roles", Config.AutoChatRoles, function(v)
    Config.AutoChatRoles = v
    if v and State.RoundActive then
        announceRolesIfReady(true)
    end
end)

addToggle(MiscPage, "Mute Other Audio (Keep Player)", Config.MuteGameAudioExceptPlayer, function(v)
    Config.MuteGameAudioExceptPlayer = v
    applyGameAudioMuteState()
end)

local audioPlaylistToggle, audioCustomToggle, audioOffToggle

local function setAudioMode(mode)
    Config.AudioMode = mode
    if audioPlaylistToggle then audioPlaylistToggle.Set(mode == "Playlist", true) end
    if audioCustomToggle then audioCustomToggle.Set(mode == "Custom", true) end
    if audioOffToggle then audioOffToggle.Set(mode == "Off", true) end
    updateAudioPlayback()
end

audioPlaylistToggle = addToggle(MiscPage, "Play New Christmas Playlist", true, function(v)
    if v then
        setAudioMode("Playlist")
    else
        setAudioMode("Off")
    end
end)

audioCustomToggle = addToggle(MiscPage, "Custom SongID", false, function(v)
    if v then
        setAudioMode("Custom")
    else
        setAudioMode("Off")
    end
end)

audioOffToggle = addToggle(MiscPage, "OFF", false, function(v)
    if v then
        setAudioMode("Off")
    else
        setAudioMode("Playlist")
    end
end)

do
    local boxRow = Instance.new("Frame")
    boxRow.Size = UDim2.new(1, 0, 0, 32)
    boxRow.BackgroundColor3 = Theme.Card
    boxRow.BorderSizePixel = 0
    boxRow.Parent = MiscPage

    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 6)
    c.Parent = boxRow

    local idBox = Instance.new("TextBox")
    idBox.Size = UDim2.new(1, -16, 1, -6)
    idBox.Position = UDim2.new(0, 8, 0, 3)
    idBox.BackgroundTransparency = 1
    idBox.Font = Enum.Font.GothamMedium
    idBox.TextSize = 12
    idBox.TextColor3 = Theme.Text
    idBox.PlaceholderText = "Custom Song ID (Default: 1842304556)"
    idBox.Text = Config.CustomSongId
    idBox.ClearTextOnFocus = false
    idBox.Parent = boxRow

    addConn(idBox.FocusLost:Connect(function()
        local digits = string.match(idBox.Text or "", "%d+")
        if digits and #digits > 0 then
            Config.CustomSongId = digits
            idBox.Text = digits
        else
            idBox.Text = Config.CustomSongId
        end
        if Config.AudioMode == "Custom" then
            updateAudioPlayback()
        end
    end))
end

addButton(MiscPage, "Server Hop", Theme.AccentDark, function()
    Notify("Server Hop", "Finding a new server...")
    pcall(function()
        TeleportService:Teleport(game.PlaceId, LocalPlayer)
    end)
end)

-- Red Unload Button
addButton(MiscPage, "Unload", Theme.Danger, function()
    State.Unloaded = true
    stopCoinTween()
    stopFling(false)
    Config.CoinCollect = false
    Config.AutoEndRoundAfterCoins = false
    Config.AutoKillAll = false
    Config.AutoKillMurderer = false
    Config.AutoFlingMurderer = false
    Config.AutoFlingSheriff = false
    Config.AntiFling = false
    Config.EvasionMode = false
    Config.SilentAim = false
    Config.MuteGameAudioExceptPlayer = false
    applyGameAudioMuteState()

    for _, conn in ipairs(State.Connections) do
        if conn and conn.Connected then
            pcall(function() conn:Disconnect() end)
        end
    end
    table.clear(State.Connections)

    clearAllPlayerVisuals()
    clearCoinESP()

    local myHum = Hum()
    if myHum then
        workspace.CurrentCamera.CameraSubject = myHum
        myHum.WalkSpeed = 16
        myHum.JumpHeight = 7.2
    end

    if Audio then
        pcall(function()
            Audio:Stop()
            Audio:Destroy()
        end)
    end

    if ScreenGui then
        pcall(function()
            ScreenGui:Destroy()
        end)
    end
end)

selectTab("Role Tasks")
Notify("Ocean Hub | MM2", "Loaded successfully!")
