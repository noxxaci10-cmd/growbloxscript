-- ============================================================
-- GROWBLOX AUTO — Xeno
-- Fitur: Auto Collect Gems | Auto Farm (put & break) | GUI
-- Paste ke Xeno -> Execute -> GUI kanan atas
-- ============================================================
local Players=game:GetService("Players")
local Workspace=game:GetService("Workspace")
local VU=game:GetService("VirtualUser")
local UIS=game:GetService("UserInputService")
local LP=Players.LocalPlayer

local CFG={
  AutoFarm=false, AutoGems=false,
  FarmRadius=40, FarmDelay=0.35, WalkSpeed=32,
  GemRadius=120, GemScan=1.0,
  AntiAFK=true, HideKey=Enum.KeyCode.RightControl,
}

if CFG.AntiAFK then
  LP.Idled:Connect(function()
    VU:CaptureController(); VU:ClickButton2(Vector2.new())
  end)
end

local function char() return LP.Character or LP.CharacterAdded:Wait() end
local function root() local c=char(); return c and c:FindFirstChild("HumanoidRootPart") end
local function hum() local c=char(); return c and c:FindFirstChildOfClass("Humanoid") end
local function tp(cf) local r=root(); if r then r.CFrame=cf end end
local function setSpd(v) local h=hum(); if h then h.WalkSpeed=v end end

local function findNearest(kws,rad)
  local r=root(); if not r then return nil end
  local o=r.Position; local best,bd=nil,rad
  for _,obj in ipairs(Workspace:GetDescendants()) do
    local isP=obj:IsA("BasePart"); local isM=obj:IsA("Model")
    if isP or isM then
      local nm=obj.Name:lower()
      for _,kw in ipairs(kws) do
        if nm:find(kw) then
          local pos
          if isP then pos=obj.Position
          else local p=obj:FindFirstChild("HumanoidRootPart") or obj.PrimaryPart; if p then pos=p.Position end end
          if pos then local d=(pos-o).Magnitude; if d<bd then bd=d; best=obj end end
          break
        end
      end
    end
  end
  return best
end
local function posOf(o)
  if not o then return nil end
  if o:IsA("BasePart") then return o.Position end
  local p=o:FindFirstChild("HumanoidRootPart") or o.PrimaryPart
  return p and p.Position or nil
end
local function firePrompts(o)
  if not o then return end
  for _,d in ipairs(o:GetDescendants()) do
    if d:IsA("ProximityPrompt") then pcall(function() fireproximityprompt(d) end) end
  end
end

-- AUTO FARM: harvest ready -> else put/break pakai tool di inventory
local function getTool()
  local c=char(); if not c then return nil end
  local held=c:FindFirstChildOfClass("Tool"); if held then return held end
  for _,o in ipairs(LP:GetChildren()) do if o:IsA("Tool") then return o end end
  return nil
end
local function equip(t)
  if not t then return false end
  local c=char(); if not c then return false end
  if t.Parent==c then return true end
  t.Parent=c; task.wait(0.1); return t.Parent==c
end
local function findPlot()
  local p=findNearest({"plot","tile","soil","ground","dirt","farm","garden"},CFG.FarmRadius)
  if p then return p end
  local r=root(); if not r then return nil end
  local o=r.Position; local best,bd
  for _,obj in ipairs(Workspace:GetDescendants()) do
    if obj:IsA("BasePart") and obj.Size.Y<2 then
      local d=(obj.Position-o).Magnitude
      if d<CFG.FarmRadius and (not bd or d<bd) then best=obj; bd=d end
    end
  end
  return best
end
local function farmTick()
  local crop=findNearest({"crop","fruit","harvest","grown","ripe"},CFG.FarmRadius)
  if crop then
    local p=posOf(crop)
    if p then
      tp(CFrame.new(p+Vector3.new(0,3,0))); task.wait(0.12)
      firePrompts(crop); VU:ClickButton1(Vector2.new()); task.wait(0.1)
      return
    end
  end
  local tool=getTool()
  if tool then
    equip(tool)
    local plot=findPlot()
    if plot then
      local p=posOf(plot)
      if p then
        tp(CFrame.new(p+Vector3.new(0,3,0))); task.wait(0.15)
        firePrompts(plot)
        pcall(function() tool:Activate() end)
        VU:ClickButton1(Vector2.new()); task.wait(0.1)
      end
    end
  end
end

-- AUTO GEMS
local function gemsTick()
  local g=findNearest({"gem","gems","diamond","coin","cash","money","crystal","ruby"},CFG.GemRadius)
  if not g then return end
  local p=posOf(g); if not p then return end
  tp(CFrame.new(p+Vector3.new(0,3,0))); task.wait(0.1)
  firePrompts(g); VU:ClickButton1(Vector2.new()); task.wait(0.08)
end

local farmT, gemT
local function startFarm()
  if farmT then return end
  farmT=task.spawn(function()
    while CFG.AutoFarm do
      pcall(function() setSpd(CFG.WalkSpeed); farmTick() end)
      task.wait(CFG.FarmDelay)
    end
    farmT=nil
  end)
end
local function startGems()
  if gemT then return end
  gemT=task.spawn(function()
    while CFG.AutoGems do
      pcall(gemsTick); task.wait(CFG.GemScan)
    end
    gemT=nil
  end)
end

-- GUI
local gui=Instance.new("ScreenGui")
gui.Name="GrowbloxAuto"; gui.ResetOnSpawn=false
gui.Parent=LP:WaitForChild("PlayerGui")

local main=Instance.new("Frame")
main.Size=UDim2.new(0,230,0,250)
main.Position=UDim2.new(1,-240,0,60)
main.BackgroundColor3=Color3.fromRGB(18,18,24)
main.BorderSizePixel=0; main.Active=true; main.Parent=gui
Instance.new("UICorner",main).CornerRadius=UDim.new(0,8)
local st=Instance.new("UIStroke",main)
st.Color=Color3.fromRGB(60,220,140); st.Thickness=1.2

local title=Instance.new("TextLabel",main)
title.Size=UDim2.new(1,0,0,34)
title.BackgroundColor3=Color3.fromRGB(28,28,38)
title.Text="GROWBLOX AUTO"
title.TextColor3=Color3.fromRGB(80,255,160)
title.Font=Enum.Font.GothamBold; title.TextSize=14
Instance.new("UICorner",title).CornerRadius=UDim.new(0,8)

local status=Instance.new("TextLabel",main)
status.Size=UDim2.new(1,-20,0,22)
status.Position=UDim2.new(0,10,0,40)
status.BackgroundTransparency=1; status.Text="Idle"
status.TextColor3=Color3.fromRGB(160,160,170)
status.Font=Enum.Font.Gotham; status.TextSize=11
status.TextXAlignment=Enum.TextXAlignment.Left

local function toggle(text,y,get,set)
  local b=Instance.new("TextButton",main)
  b.Size=UDim2.new(0,210,0,34); b.Position=UDim2.new(0,10,0,y)
  b.BackgroundColor3=Color3.fromRGB(40,40,52)
  b.TextColor3=Color3.fromRGB(220,220,230)
  b.Font=Enum.Font.Gotham; b.TextSize=12
  Instance.new("UICorner",b).CornerRadius=UDim.new(0,6)
  local function rf()
    local on=get()
    b.Text=text..": "..(on and "ON" or "OFF")
    b.BackgroundColor3=on and Color3.fromRGB(36,150,90) or Color3.fromRGB(40,40,52)
    b.TextColor3=on and Color3.fromRGB(255,255,255) or Color3.fromRGB(220,220,230)
  end
  rf()
  b.MouseButton1Click:Connect(function() set(); rf() end)
end
toggle("Auto Farm",70,function() return CFG.AutoFarm end,function()
  CFG.AutoFarm=not CFG.AutoFarm
  if CFG.AutoFarm then startFarm() end
end)
toggle("Auto Collect Gems",110,function() return CFG.AutoGems end,function()
  CFG.AutoGems=not CFG.AutoGems
  if CFG.AutoGems then startGems() end
end)

local spdL=Instance.new("TextLabel",main)
spdL.Size=UDim2.new(0,210,0,18); spdL.Position=UDim2.new(0,10,0,152)
spdL.BackgroundTransparency=1; spdL.Text="Walkspeed: "..CFG.WalkSpeed
spdL.TextColor3=Color3.fromRGB(200,200,210)
spdL.Font=Enum.Font.Gotham; spdL.TextSize=11
spdL.TextXAlignment=Enum.TextXAlignment.Left

local spdB=Instance.new("TextButton",main)
spdB.Size=UDim2.new(0,210,0,28); spdB.Position=UDim2.new(0,10,0,172)
spdB.BackgroundColor3=Color3.fromRGB(40,40,52)
spdB.TextColor3=Color3.fromRGB(220,220,230)
spdB.Font=Enum.Font.Gotham; spdB.TextSize=11
spdB.Text="Speed +8 (klik kanan -8)"
Instance.new("UICorner",spdB).CornerRadius=UDim.new(0,6)
spdB.MouseButton1Click:Connect(function()
  CFG.WalkSpeed=math.clamp(CFG.WalkSpeed+8,16,120)
  spdL.Text="Walkspeed: "..CFG.WalkSpeed
  if CFG.AutoFarm then setSpd(CFG.WalkSpeed) end
end)
spdB.MouseButton2Click:Connect(function()
  CFG.WalkSpeed=math.clamp(CFG.WalkSpeed-8,16,120)
  spdL.Text="Walkspeed: "..CFG.WalkSpeed
  if CFG.AutoFarm then setSpd(CFG.WalkSpeed) end
end)

task.spawn(function()
  while gui.Parent do
    local p={}
    if CFG.AutoFarm then p[#p+1]="Farm" end
    if CFG.AutoGems then p[#p+1]="Gems" end
    status.Text=(#p==0) and "Idle" or ("Running: "..table.concat(p," + "))
    task.wait(0.5)
  end
end)

-- drag
local drag,di,ds,sp
main.InputBegan:Connect(function(i)
  if i.UserInputType==Enum.UserInputType.MouseButton1 then
      drag=true; ds=i.Position; sp=main.Position
    i.Changed:Connect(function() if i.UserInputState==Enum.UserInputState.End then drag=false end end)
  end
end)
main.InputChanged:Connect(function(i) if i.UserInputType==Enum.UserInputType.MouseMovement then di=i end end)
UIS.InputChanged:Connect(function(i)
  if drag and i==di then
    local d=i.Position-ds
    main.Position=UDim2.new(sp.X.Scale,sp.X.Offset+d.X,sp.Y.Scale,sp.Y.Offset+d.Y)
  end
end)
UIS.InputBegan:Connect(function(i,p)
  if p then return end
  if i.KeyCode==CFG.HideKey then gui.Enabled=not gui.Enabled end
end)

print("[GROWBLOX AUTO] loaded. RightCtrl = hide GUI.")
