--[[
    olliE Fly Cheat — Roblox (Mobile + Desktop)
    Language : Lua (Luau subset)
    Runtime  : Any executor with drawing/GUI libs (Synapse X, KRNL, Solara, Fluxus)
    Mobile   : On-screen buttons injected into PlayerGui
    Desktop  : Keyboard controls preserved alongside
]]

------------------------------------------------------------------------
-- CONFIG
------------------------------------------------------------------------
local CFG = {
    FlySpeed     = 80,
    SprintMult   = 2.5,
    ToggleKey    = Enum.KeyCode.F,
    UpKey        = Enum.KeyCode.Space,
    DownKey      = Enum.KeyCode.LeftControl,
}

------------------------------------------------------------------------
-- SERVICES
------------------------------------------------------------------------
local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")

local lp    = Players.LocalPlayer
local char  = lp.Character or lp.CharacterAdded:Wait()
local root  = char:WaitForChild("HumanoidRootPart")
local hum   = char:WaitForChild("Humanoid")

------------------------------------------------------------------------
-- PLATFORM DETECT
------------------------------------------------------------------------
local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

------------------------------------------------------------------------
-- STATE
------------------------------------------------------------------------
local flying    = false
local bodyGyro  = nil
local bodyVel   = nil
local flyConn   = nil

local vBtn = {
    up      = false,
    down    = false,
    forward = false,
    back    = false,
    left    = false,
    right   = false,
    sprint  = false,
}

------------------------------------------------------------------------
-- MOBILE GUI
------------------------------------------------------------------------
local gui, toggleBtn

local function buildMobileGui()
    local old = lp.PlayerGui:FindFirstChild("olliEFlyGui")
    if old then old:Destroy() end

    gui = Instance.new("ScreenGui")
    gui.Name            = "olliEFlyGui"
    gui.ResetOnSpawn    = false
    gui.IgnoreGuiInset  = true
    gui.ZIndexBehavior  = Enum.ZIndexBehavior.Sibling
    gui.Parent          = lp.PlayerGui

    local function makeBtn(label, pos, size, color)
        local frame = Instance.new("Frame")
        frame.Size                   = UDim2.fromOffset(size, size)
        frame.Position               = pos
        frame.BackgroundColor3       = color
        frame.BackgroundTransparency = 0.35
        frame.BorderSizePixel        = 0
        frame.Parent                 = gui

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 8)
        corner.Parent       = frame

        local lbl = Instance.new("TextLabel")
        lbl.Size                    = UDim2.fromScale(1, 1)
        lbl.BackgroundTransparency  = 1
        lbl.Text                    = label
        lbl.TextColor3              = Color3.new(1, 1, 1)
        lbl.TextScaled              = true
        lbl.Font                    = Enum.Font.GothamBold
        lbl.Parent                  = frame

        return frame
    end

    toggleBtn = makeBtn("FLY\nOFF", UDim2.new(1, -90, 0, 20), 70, Color3.fromRGB(220, 60, 60))

    local padX, padY = 20, -230
    local btnSz = 68

    local btnFwd  = makeBtn("▲", UDim2.new(0, padX + btnSz,     1, padY),           btnSz, Color3.fromRGB(50,100,200))
    local btnBack = makeBtn("▼", UDim2.new(0, padX + btnSz,     1, padY + btnSz*2), btnSz, Color3.fromRGB(50,100,200))
    local btnLeft = makeBtn("◄", UDim2.new(0, padX,             1, padY + btnSz),   btnSz, Color3.fromRGB(50,100,200))
    local btnRght = makeBtn("►", UDim2.new(0, padX + btnSz*2,   1, padY + btnSz),   btnSz, Color3.fromRGB(50,100,200))

    local rX = -230
    local btnUp  = makeBtn("↑ UP",  UDim2.new(1, rX, 1, padY),           btnSz, Color3.fromRGB(80,180,80))
    local btnDn  = makeBtn("↓ DN",  UDim2.new(1, rX, 1, padY + btnSz*2), btnSz, Color3.fromRGB(180,80,80))
    local btnSpr = makeBtn("⚡SPD", UDim2.new(1, rX, 1, padY + btnSz),   btnSz, Color3.fromRGB(180,140,0))

    local function wire(btn, key)
        btn.InputBegan:Connect(function(inp)
            if inp.UserInputType == Enum.UserInputType.Touch then
                vBtn[key] = true
            end
        end)
        btn.InputEnded:Connect(function(inp)
            if inp.UserInputType == Enum.UserInputType.Touch then
                vBtn[key] = false
            end
        end)
    end

    wire(btnFwd,  "forward")
    wire(btnBack, "back")
    wire(btnLeft, "left")
    wire(btnRght, "right")
    wire(btnUp,   "up")
    wire(btnDn,   "down")
    wire(btnSpr,  "sprint")

    toggleBtn.InputBegan:Connect(function(inp)
        if inp.UserInputType == Enum.UserInputType.Touch then
            flying = not flying
            if flying then
                startFly()
                toggleBtn:FindFirstChildOfClass("TextLabel").Text = "FLY\nON"
                toggleBtn.BackgroundColor3 = Color3.fromRGB(60,180,80)
            else
                stopFly()
                toggleBtn:FindFirstChildOfClass("TextLabel").Text = "FLY\nOFF"
                toggleBtn.BackgroundColor3 = Color3.fromRGB(220,60,60)
            end
        end
    end)
end

------------------------------------------------------------------------
-- HELPERS
------------------------------------------------------------------------
local function cleanUp()
    if bodyGyro then bodyGyro:Destroy();   bodyGyro  = nil end
    if bodyVel  then bodyVel:Destroy();    bodyVel   = nil end
    if flyConn  then flyConn:Disconnect(); flyConn   = nil end
end

------------------------------------------------------------------------
-- FLY LOOP
------------------------------------------------------------------------
function startFly()
    char  = lp.Character
    root  = char and char:FindFirstChild("HumanoidRootPart")
    hum   = char and char:FindFirstChildOfClass("Humanoid")
    if not root or not hum then return end

    hum.PlatformStand   = true

    bodyGyro            = Instance.new("BodyGyro")
    bodyGyro.MaxTorque  = Vector3.new(1e5, 1e5, 1e5)
    bodyGyro.P          = 1e4
    bodyGyro.D          = 1e3
    bodyGyro.Parent     = root

    bodyVel             = Instance.new("BodyVelocity")
    bodyVel.MaxForce    = Vector3.new(1e5, 1e5, 1e5)
    bodyVel.Velocity    = Vector3.zero
    bodyVel.Parent      = root

    flyConn = RunService.Heartbeat:Connect(function()
        char = lp.Character
        if not char then cleanUp(); flying = false; return end
        root = char:FindFirstChild("HumanoidRootPart")
        hum  = char:FindFirstChildOfClass("Humanoid")
        if not root or not hum then return end

        local cam   = workspace.CurrentCamera
        local cf    = cam.CFrame
        local dir   = Vector3.zero
        local speed = CFG.FlySpeed

        local sprinting = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or vBtn.sprint
        if sprinting then speed = speed * CFG.SprintMult end

        local fwd = vBtn.forward or UserInputService:IsKeyDown(Enum.KeyCode.W)
        local bck = vBtn.back    or UserInputService:IsKeyDown(Enum.KeyCode.S)
        local lft = vBtn.left    or UserInputService:IsKeyDown(Enum.KeyCode.A)
        local rgt = vBtn.right   or UserInputService:IsKeyDown(Enum.KeyCode.D)
        local up  = vBtn.up      or UserInputService:IsKeyDown(CFG.UpKey)
        local dn  = vBtn.down    or UserInputService:IsKeyDown(CFG.DownKey)

        if fwd then dir = dir + cf.LookVector  end
        if bck then dir = dir - cf.LookVector  end
        if lft then dir = dir - cf.RightVector end
        if rgt then dir = dir + cf.RightVector end
        if up  then dir = dir + Vector3.yAxis  end
        if dn  then dir = dir - Vector3.yAxis  end

        if dir.Magnitude > 0 then dir = dir.Unit end

        bodyVel.Velocity = dir * speed
        bodyGyro.CFrame  = cf
    end)
end

function stopFly()
    if hum then hum.PlatformStand = false end
    cleanUp()
    if root then root.AssemblyLinearVelocity = Vector3.zero end
    for k in pairs(vBtn) do vBtn[k] = false end
end

------------------------------------------------------------------------
-- DESKTOP TOGGLE
------------------------------------------------------------------------
UserInputService.InputBegan:Connect(function(inp, gpe)
    if gpe then return end
    if inp.KeyCode == CFG.ToggleKey then
        flying = not flying
        if flying then
            startFly()
            if toggleBtn then
                toggleBtn:FindFirstChildOfClass("TextLabel").Text = "FLY\nON"
                toggleBtn.BackgroundColor3 = Color3.fromRGB(60,180,80)
            end
        else
            stopFly()
            if toggleBtn then
                toggleBtn:FindFirstChildOfClass("TextLabel").Text = "FLY\nOFF"
                toggleBtn.BackgroundColor3 = Color3.fromRGB(220,60,60)
            end
        end
    end
end)

------------------------------------------------------------------------
-- RESPAWN
------------------------------------------------------------------------
lp.CharacterAdded:Connect(function(newChar)
    char   = newChar
    root   = newChar:WaitForChild("HumanoidRootPart")
    hum    = newChar:WaitForChild("Humanoid")
    flying = false
    cleanUp()
    for k in pairs(vBtn) do vBtn[k] = false end
    if toggleBtn then
        toggleBtn:FindFirstChildOfClass("TextLabel").Text = "FLY\nOFF"
        toggleBtn.BackgroundColor3 = Color3.fromRGB(220,60,60)
    end
end)

------------------------------------------------------------------------
-- INIT
------------------------------------------------------------------------
buildMobileGui()
print("[olliE] fly loaded — mobile buttons active | desktop: F / WASD / Space / LCtrl / LShift")
