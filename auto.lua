-- ============================================================
-- GROWBLOX AUTO v5.0 — Kzoyz Engine Full + Draggable Logo
-- Lua 5.1 murni (no += / -=) — Xeno Ready
-- ============================================================
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local VirtualUser       = game:GetService("VirtualUser")
local UserInputService  = game:GetService("UserInputService")
local LocalPlayer       = Players.LocalPlayer
local PlayerGui         = LocalPlayer:WaitForChild("PlayerGui")

local G = (getgenv and getgenv()) or _G
if G.__GrowbloxAutoV5 and G.__GrowbloxAutoV5.Destroy then pcall(G.__GrowbloxAutoV5.Destroy) end
local Session = { Destroy = function() end }
G.__GrowbloxAutoV5 = Session

-- SERVICES
local Shared         = ReplicatedStorage:WaitForChild("Shared")
local WorldRemotes   = ReplicatedStorage:WaitForChild("WorldRemotes")
local SetTileRemote  = WorldRemotes:FindFirstChild("SetTile")
local TakeDropRemote = WorldRemotes:FindFirstChild("TakeDrop")
local ItemDB         = require(Shared.ItemDB)
local InventoryModule= require(Shared.Inventory)
local NetOk, Net     = pcall(require, Shared.Net)
local GameGui        = PlayerGui:WaitForChild("GameGui")

-- CFG
local CFG = {
  AutoFarm=false, AutoGems=false, AutoPut=true, AutoBreak=true,
  PlaceMs=220, BreakMs=200, HitsOverride=0, BreakBackground=true,
  SelectedId=nil, Offsets={}, CalibX=0, CalibY=0,
  AntiAfk=true, MutePunch=true, Visual=true,
  AutoCollect=true, GemRadius=12, GemScanMs=250, Speed=100,
  Placed=0, Broken=0, Collected=0, CollectFail=0, LastAction="-",
}

-- REFS
local Refs = {
  World=nil, Inv=nil, SetTile=nil, State=nil, Punch=nil, Menu=nil,
  Gems=nil, Hud=nil, Trees=nil, Others=nil, Particles={}, Arm=nil
}
local Drops = { list=nil, update=nil, brokeAt={} }
local DropFailUntil = {}
local HitCount = {}
local PlacedAt = {}

-- ============================================================
-- GETGC / REF FINDER (Kzoyz full)
-- ============================================================
local getconsts = (debug and debug.getconstants) or getconstants

local function isSetTileFn(fn)
  if not getconsts then return false end
  if islclosure and not islclosure(fn) then return false end
  local ok, consts = pcall(getconsts, fn)
  if not ok or type(consts) ~= "table" then return false end
  local s, p, f = false, false, false
  for _, c in pairs(consts) do
    if c == "tile" or c == "SetTile" then s = true
    elseif c == "placedAt" then p = true
    elseif c == "flips" then f = true end
  end
  return s and p and f
end

local function isPunchFn(fn)
  if not getconsts then return false end
  if islclosure and not islclosure(fn) then return false end
  local ok, consts = pcall(getconsts, fn)
  if not ok or type(consts) ~= "table" then return false end
  local v, m = false, false
  for _, c in pairs(consts) do
    if c == "Empty the Vending Machine first!" then v = true
    elseif c == "newCrack" or c == "HarvestProvider" then m = true end
  end
  return v and m
end

local function isStateHolder(v)
  local fn = rawget(v, "state")
  if type(fn) ~= "function" then return false end
  local ok, s = pcall(fn)
  return ok and type(s) == "table" and type(s.x) == "number" and type(s.y) == "number"
    and s.facing ~= nil and s.vx ~= nil
end

local function isGameFn(fn)
  if isexecutorclosure then
    local ok, res = pcall(isexecutorclosure, fn)
    if ok and res then return false end
  end
  local ok, src = pcall(debug.info, fn, "s")
  if ok and type(src) == "string" and src ~= "" and not string.find(src, "GameGui", 1, true) then
    return false
  end
  return true
end

local function getUpvalues(fn)
  if debug and debug.getupvalues then
    local ok, ups = pcall(debug.getupvalues, fn)
    if ok and type(ups) == "table" then return ups end
  end
  local out = {}
  local gu = (debug and debug.getupvalue) or getupvalue
  if gu then
    for i = 1, 60 do
      local ok, v = pcall(gu, fn, i)
      if not ok then break end
      out[i] = v
    end
  end
  return out
end

local function findRefs()
  Refs.World, Refs.Inv, Refs.SetTile, Refs.State, Refs.Punch, Refs.Menu = nil,nil,nil,nil,nil,nil
  Refs.Gems, Refs.Hud, Refs.Others, Refs.Arm = nil,nil,nil,nil
  Refs.Particles = {}
  if not getgc then return false, "No getgc" end
  for _, v in ipairs(getgc(true)) do
    local tv = type(v)
    if tv == "table" then
      if not Refs.World then
        local ok, r = pcall(function()
          return type(rawget(v,"fg"))=="table" and type(rawget(v,"bg"))=="table"
            and type(rawget(v,"w"))=="number" and type(rawget(v,"h"))=="number"
            and rawget(v,"spawn") ~= nil
        end)
        if ok and r then Refs.World = v end
      end
      if not Refs.Inv then
        local ok, r = pcall(function()
          return getmetatable(v) == InventoryModule and type(rawget(v,"slots"))=="table"
            and rawget(v,"capacity") ~= nil
        end)
        if ok and r then Refs.Inv = v end
      end
      if not Refs.State then
        local ok, r = pcall(isStateHolder, v)
        if ok and r then Refs.State = rawget(v,"state") end
      end
      if not Refs.Menu then
        local ok, r = pcall(function()
          return type(rawget(v,"openBackpack"))=="function" and type(rawget(v,"ui"))=="table"
        end)
        if ok and r then Refs.Menu = v end
      end
      if not Refs.Gems then
        local ok, r = pcall(function() return type(rawget(v,"addGems"))=="function" end)
        if ok and r then Refs.Gems = v end
      end
      if not Refs.Hud then
        local ok, r = pcall(function()
          return type(rawget(v,"punchRange"))=="function" and type(rawget(v,"handPower"))=="function"
        end)
        if ok and r then Refs.Hud = v end
      end
      if not Refs.Others then
        local ok, r = pcall(function()
          return type(rawget(v,"list"))=="function" and type(rawget(v,"where"))=="function"
            and type(rawget(v,"playerAt"))=="function"
        end)
        if ok and r then Refs.Others = v end
      end
    elseif tv == "function" and (not Refs.SetTile or not Refs.Punch) and isGameFn(v) then
      if not Refs.SetTile and isSetTileFn(v) then Refs.SetTile = v
      elseif not Refs.Punch and isPunchFn(v) then Refs.Punch = v end
    end
    if Refs.World and Refs.Inv and Refs.SetTile and Refs.State and Refs.Punch
      and Refs.Menu and Refs.Gems and Refs.Hud and Refs.Others then break end
  end
  return Refs.World ~= nil
end

-- FALLBACK: cari Refs lewat upvalue fungsi RunService (kalau getgc gagal)
local function quickRefs()
  if not getconnections then return false end
  local queue, seen, n = {}, {}, 0
  for _, name in ipairs({"RenderStepped","Heartbeat","Stepped"}) do
    local okS, sig = pcall(function() return RunService[name] end)
    if okS and sig then
      local ok, conns = pcall(getconnections, sig)
      if ok and type(conns) == "table" then
        for _, c in ipairs(conns) do
          local okf, fn = pcall(function() return c.Function end)
          if okf and type(fn) == "function" then queue[#queue+1] = fn end
        end
      end
    end
  end
  local i = 1
  while i <= #queue and n < 400 do
    local fn = queue[i]; i = i + 1
    if not seen[fn] then
      seen[fn] = true; n = n + 1
      for _, u in pairs(getUpvalues(fn)) do
        local tu = type(u)
        if tu == "table" then
          if not Refs.Inv then
            local ok, r = pcall(function()
              return getmetatable(u)==InventoryModule and type(rawget(u,"slots"))=="table"
            end)
            if ok and r then Refs.Inv = u end
          end
          if not Refs.World then
            local ok, r = pcall(function()
              return type(rawget(u,"fg"))=="table" and type(rawget(u,"bg"))=="table"
                and type(rawget(u,"w"))=="number" and rawget(u,"spawn") ~= nil
            end)
            if ok and r then Refs.World = u end
          end
        elseif tu == "function" and not seen[u] then
          queue[#queue+1] = u
        end
      end
    end
  end
  return Refs.World ~= nil and Refs.Inv ~= nil
end

local function isDropList(t)
  if type(t) ~= "table" or t == Refs.World then return false end
  local first = rawget(t, 1)
  if first == nil then return next(t) == nil end
  return type(first)=="table" and rawget(first,"uid") ~= nil and rawget(first,"frame") ~= nil
end

local function findDropRefs(deep)
  local w = Refs.World
  local dl = w and rawget(w, "dropList")
  if type(dl) == "function" then
    local ok, l = pcall(dl)
    if ok and isDropList(l) then
      Drops.list = l
      return true
    end
  end
  if Drops.list and not deep then return true end
  local wd = w and rawget(w, "dropTaken")
  if type(wd) == "function" then
    for _, u in pairs(getUpvalues(wd)) do
      if not Drops.list and isDropList(u) then Drops.list = u
      elseif not Drops.update and type(u) == "function" then Drops.update = u end
    end
  end
  if not Drops.list and deep and getgc then
    for _, v in ipairs(getgc(true)) do
      if type(v) == "table" then
        local e = rawget(v, 1)
        if type(e) == "table" and rawget(e,"uid") ~= nil and rawget(e,"frame") ~= nil
          and rawget(e,"born") ~= nil then
          Drops.list = v; break
        end
      end
    end
  end
  return Drops.list ~= nil
end

function Drops.findUpdate()
  local w, list = Refs.World, Drops.list
  local wd = w and rawget(w, "dropTaken")
  if type(wd) ~= "function" or not list then return false end
  for _, u in pairs(getUpvalues(wd)) do
    if type(u) == "function" then
      for _, uu in pairs(getUpvalues(u)) do
        if rawequal(uu, list) then Drops.update = u; return true end
      end
    end
  end
  return false
end

local function refsText()
  return "World: " .. (Refs.World and "OK" or "NO")
    .. " | Inv: " .. (Refs.Inv and "OK" or "NO")
    .. " | SetTile: " .. (Refs.SetTile and "OK" or "alt")
    .. " | State: " .. (Refs.State and "OK" or "alt")
    .. " | Punch: " .. (Refs.Punch and "OK" or "NO")
    .. " | Gems: " .. (Refs.Gems and "OK" or "NO")
    .. " | Drop: " .. (Drops.list and "OK" or "NO")
    .. " | Menu: " .. (Refs.Menu and "OK" or "NO")
    .. " | Hud: " .. (Refs.Hud and "OK" or "NO")
end

-- ============================================================
-- TILE & POSISI
-- ============================================================
local function tileAt(layer, x, y)
  local w = Refs.World
  if not w or x < 0 or y < 0 or x >= w.w or y >= w.h then return nil end
  local row = w[layer] and w[layer][y]
  return row and (row[x] or 0) or nil
end

local function getPlayerTile()
  if Refs.State then
    local ok, s = pcall(Refs.State)
    if ok and type(s) == "table" and type(s.x) == "number" then
      if s.active == false then return nil end
      return math.floor(s.x) + CFG.CalibX, math.floor(s.y - 0.475) + CFG.CalibY
    end
  end
  return nil
end

local function sortedOffsets()
  local list = {}
  for k in pairs(CFG.Offsets) do
    local dx, dy = string.match(k, "^(-?%d+),(-?%d+)$")
    if dx then table.insert(list, {dx=tonumber(dx), dy=tonumber(dy)}) end
  end
  table.sort(list, function(a,b)
    if a.dy ~= b.dy then return a.dy < b.dy end
    return a.dx < b.dx
  end)
  return list
end

-- ============================================================
-- ITEM
-- ============================================================
local function itemName(id)
  local it = ItemDB[id]
  return (it and it.name) or ("Item #"..tostring(id))
end
local function invCount(id)
  if not Refs.Inv then return 0 end
  local ok, n = pcall(function() return Refs.Inv:count(id) end)
  return ok and n or 0
end
local function isPlaceable(id)
  local it = ItemDB[id]
  if not it then return false end
  if it.kind == "tool" or it.kind == "cloth" or it.kind == "clothes" or it.kind == "consumable" then return false end
  if it.lock or it.area then return false end
  return true
end
local function placeableIds()
  local ids = {}
  if Refs.Inv then
    for _, slot in ipairs(Refs.Inv.slots) do
      if slot.id and (slot.n or 0) > 0 and isPlaceable(slot.id) then
        ids[#ids+1] = slot.id
      end
    end
  end
  table.sort(ids)
  return ids
end
local function hitsNeeded(id)
  if CFG.HitsOverride > 0 then return CFG.HitsOverride end
  local it = ItemDB[id]
  if not it then return 4 end
  return tonumber((it.kind == "seed") and 20 or it.hits) or 4
end
local function canBreak(id)
  if id == 0 then return false end
  local it = ItemDB[id]
  if not it then return true end
  if it.lock or it.area or it.vend or it.display then return false end
  local h = (it.kind == "seed") and 20 or it.hits
  return h == nil or h > 0
end

local PLACE_GUARD = 0.32

local function sendSetTile(layer, x, y, id)
  if Refs.SetTile then
    local ok = pcall(Refs.SetTile, layer, x, y, id, false, false)
    if ok then return true end
  end
  if NetOk and type(Net) == "table" and type(Net.tile) == "table" then
    local ok = pcall(Net.tile.send, {layer=(layer=="bg") and 2 or 1, x=x, y=y, id=id, flip=false})
    if ok then
      local g = Refs.World and Refs.World[layer]
      if g and g[y] then g[y][x] = id end
      return true
    end
  elseif SetTileRemote then
    SetTileRemote:FireServer(layer, x, y, id, false)
    return true
  end
  return false
end

local function sendHitFx(x, y)
  if NetOk and type(Net) == "table" and Net.act then
    pcall(Net.act.send, {x=x+0.5, y=y+0.5})
  end
end

local function tryPlace(x, y)
  local sel = CFG.SelectedId
  if not sel then return nil end
  local fg = tileAt("fg", x, y)
  if fg == nil then return nil end
  local bg = tileAt("bg", x, y)
  local it = ItemDB[sel]
  local layer = (it and it.background) and "bg" or "fg"
  local cur = (layer == "bg") and bg or fg
  if not (cur == 0 and (layer == "bg" or fg == 0)) then return nil end
  if invCount(sel) <= 0 then return "habis" end
  sendSetTile(layer, x, y, sel)
  if Refs.Inv then pcall(function() Refs.Inv:remove(sel, 1) end) end
  local key = x..","..y
  HitCount[key] = nil
  PlacedAt[key] = os.clock()
  CFG.Placed = CFG.Placed + 1
  CFG.LastAction = "Place "..itemName(sel).." ("..x..","..y..")"
  return "place"
end

local function tryBreak(x, y, includeBg)
  if includeBg == nil then includeBg = CFG.BreakBackground end
  local key = x..","..y
  local fg = tileAt("fg", x, y)
  if fg == nil then return nil end
  local bg = tileAt("bg", x, y)
  local layer, id
  if fg ~= 0 then layer, id = "fg", fg
  elseif includeBg and bg and bg ~= 0 then layer, id = "bg", bg end
  if not layer or not canBreak(id) then return nil end
  local t = PlacedAt[key]
  if t then
    local age = os.clock() - t
    if age < PLACE_GUARD then task.wait(PLACE_GUARD - age) end
    PlacedAt[key] = nil
  end
  if Refs.Punch then
    local ok = pcall(Refs.Punch, x, y, CFG.MutePunch or nil, nil)
    if not ok then CFG.LastAction = "Punch error"; return nil end
    if tileAt(layer, x, y) ~= id then
      CFG.Broken = CFG.Broken + 1
      CFG.LastAction = "Break "..itemName(id).." ("..x..","..y..")"
      return "broke"
    end
    CFG.LastAction = "Pukul "..itemName(id).." ("..x..","..y..")"
    return "hit"
  end
  local hc = HitCount[key]
  if not hc or hc.id ~= id or hc.layer ~= layer then hc = {id=id, layer=layer, n=0}; HitCount[key]=hc end
  hc.n = hc.n + 1
  sendHitFx(x, y)
  local need = hitsNeeded(id)
  if hc.n >= need then
    sendSetTile(layer, x, y, 0)
    HitCount[key] = nil
    CFG.Broken = CFG.Broken + 1
    CFG.LastAction = "Break "..itemName(id)
    return "broke"
  end
  CFG.LastAction = "Pukul "..itemName(id).." "..hc.n.."/"..need
  return "hit"
end

-- ============================================================
-- AUTO FARM
-- ============================================================
local function autoFarmTick()
  local ptx, pty = getPlayerTile()
  if not ptx then return end
  local offs = sortedOffsets()
  if #offs == 0 then return end
  if CFG.AutoBreak then
    for _, o in ipairs(offs) do
      local tx, ty = ptx + o.dx, pty + o.dy
      local fg = tileAt("fg", tx, ty)
      if fg and fg ~= 0 and canBreak(fg) then
        local r = tryBreak(tx, ty)
        if r then return r end
      end
    end
  end
  if CFG.AutoPut and CFG.SelectedId then
    for _, o in ipairs(offs) do
      local tx, ty = ptx + o.dx, pty + o.dy
      local fg = tileAt("fg", tx, ty)
      if fg == 0 then
        local r = tryPlace(tx, ty)
        if r then return r end
      end
    end
  end
end

-- ============================================================
-- AUTO COLLECT GEMS
-- ============================================================
local function collectGemsTick()
  local list = Drops.list
  if not list then findDropRefs(); list = Drops.list end
  if not list then return end
  local ok, s = pcall(function() return Refs.State() end)
  if not (ok and type(s) == "table" and type(s.x) == "number") then return end
  local cx, cy = s.x, s.y - 0.475
  local R = CFG.GemRadius
  local now = os.clock()
  local worldTake = Refs.World and rawget(Refs.World, "takeDrop")
  for _, d in ipairs(list) do
    if type(d) == "table" and type(d.x) == "number" and (d.n or 0) > 0 and not d.taking then
      local nm = itemName(d.id):lower()
      local isGem = (d.id == 112) or nm:find("gem") ~= nil or nm:find("diamond") ~= nil
      if isGem and math.abs(d.x - cx) <= R and math.abs(d.y - cy) <= R then
        if not (DropFailUntil[d.uid] and now < DropFailUntil[d.uid]) then
          local amt = d.n or 1
          if d.id ~= 112 and Refs.Inv then
            local okr, room = pcall(function() return Refs.Inv:room(d.id) end)
            if okr and type(room) == "number" then amt = math.min(amt, room) end
          end
          if amt > 0 then
            d.taking = true
            local okT, taken
            if type(worldTake) == "function" then okT, taken = pcall(worldTake, d.uid, amt)
            elseif TakeDropRemote then okT, taken = pcall(TakeDropRemote.InvokeServer, TakeDropRemote, d.uid, amt) end
            d.taking = false
            if okT and type(taken) == "number" and taken > 0 then
              if d.id == 112 then
                if Refs.Gems then pcall(Refs.Gems.addGems, taken) end
              elseif Refs.Inv then
                pcall(function() Refs.Inv:add(d.id, taken) end)
              end
              if Drops.update then
                pcall(Drops.update, d, math.max(0, (d.n or 0) - taken))
              else
                local i = table.find(list, d); if i then table.remove(list, i) end
              end
              CFG.Collected = CFG.Collected + taken
              CFG.LastAction = "Gem +"..taken
            else
              DropFailUntil[d.uid] = now + 1
              CFG.CollectFail = CFG.CollectFail + 1
            end
            return
          end
        end
      end
    end
  end
end

-- ============================================================
-- THREADS
-- ============================================================
local threads = {}
local function startLoop(key, cond, fn, delay)
  if threads[key] then return end
  threads[key] = task.spawn(function()
    while cond() do
      pcall(fn)
      task.wait(delay)
    end
    threads[key] = nil
  end)
end
local function startFarm()
  startLoop("farm", function() return CFG.AutoFarm end, function()
    if CFG.Speed ~= 100 then
      local c = LocalPlayer.Character
      local h = c and c:FindFirstChildOfClass("Humanoid")
      if h then h.WalkSpeed = 16 * (CFG.Speed / 100) end
    end
    autoFarmTick()
  end, 0.12)
end
local function startGems()
  startLoop("gems", function() return CFG.AutoGems end, collectGemsTick, CFG.GemScanMs / 1000)
end

-- ============================================================
-- GUI + DRAGGABLE LOGO
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "GrowbloxAutoV5"
gui.ResetOnSpawn = false
gui.Parent = PlayerGui

-- LOGO MELAYANG (bisa di-drag)
local logo = Instance.new("TextButton", gui)
logo.Size = UDim2.new(0, 52, 0, 52)
logo.Position = UDim2.new(0, 12, 0, 80)
logo.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
logo.Text = "G"
logo.TextColor3 = Color3.fromRGB(80, 255, 160)
logo.Font = Enum.Font.GothamBold
logo.TextSize = 22
logo.AutoButtonColor = true
Instance.new("UICorner", logo).CornerRadius = UDim.new(0, 12)
local lstroke = Instance.new("UIStroke", logo)
lstroke.Color = Color3.fromRGB(60, 220, 140)
lstroke.Thickness = 1.5

local main = Instance.new("Frame", gui)
main.Size = UDim2.new(0, 400, 0, 380)
main.Position = UDim2.new(0.5, -200, 0.5, -190)
main.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
main.BorderSizePixel = 0
main.Active = true
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)
local stroke = Instance.new("UIStroke", main)
stroke.Color = Color3.fromRGB(60, 220, 140)
stroke.Thickness = 1.5

-- DRAG LOGO (bisa dipindah ke mana aja)
local logoDrag, logoDragStart, logoStartPos = false, nil, nil
logo.InputBegan:Connect(function(i)
  if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
    logoDrag = true
    logoDragStart = i.Position
    logoStartPos = logo.Position
  end
end)
UserInputService.InputEnded:Connect(function(i)
  if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
    logoDrag = false
  end
end)
UserInputService.InputChanged:Connect(function(i)
  if logoDrag and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
    local d = i.Position - logoDragStart
    logo.Position = UDim2.new(logoStartPos.X.Scale, logoStartPos.X.Offset + d.X,
                              logoStartPos.Y.Scale, logoStartPos.Y.Offset + d.Y)
  end
end)

local logoMoved = false
logo.MouseButton1Click:Connect(function()
  if logoMoved then logoMoved = false; return end
  main.Visible = not main.Visible
end)

-- Header
local header = Instance.new("Frame", main)
header.Size = UDim2.new(1, 0, 0, 38)
header.BackgroundColor3 = Color3.fromRGB(24, 24, 34)
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)
local htitle = Instance.new("TextLabel", header)
htitle.Size = UDim2.new(1, -60, 1, 0); htitle.Position = UDim2.new(0, 14, 0, 0)
htitle.BackgroundTransparency = 1
htitle.Text = "GROWBLOX AUTO v5.0"
htitle.TextColor3 = Color3.fromRGB(80, 255, 160)
htitle.Font = Enum.Font.GothamBold; htitle.TextSize = 14
htitle.TextXAlignment = Enum.TextXAlignment.Left
local closeBtn = Instance.new("TextButton", header)
closeBtn.Size = UDim2.new(0, 30, 0, 30); closeBtn.Position = UDim2.new(1, -36, 0, 4)
closeBtn.BackgroundColor3 = Color3.fromRGB(60, 30, 30); closeBtn.Text = "×"
closeBtn.TextColor3 = Color3.fromRGB(255, 120, 120)
closeBtn.Font = Enum.Font.GothamBold; closeBtn.TextSize = 18
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)
closeBtn.MouseButton1Click:Connect(function() main.Visible = false end)

-- Sidebar
local sidebar = Instance.new("Frame", main)
sidebar.Size = UDim2.new(0, 120, 1, -38); sidebar.Position = UDim2.new(0, 0, 0, 38)
sidebar.BackgroundColor3 = Color3.fromRGB(20, 20, 28); sidebar.BorderSizePixel = 0
local sbl = Instance.new("UIListLayout", sidebar)
sbl.Padding = UDim.new(0, 4)

local content = Instance.new("Frame", main)
content.Size = UDim2.new(1, -120, 1, -38); content.Position = UDim2.new(0, 120, 0, 38)
content.BackgroundTransparency = 1; content.ClipsDescendants = true

local pages = {}
local function makePage(name, y)
  local page = Instance.new("Frame", content)
  page.Size = UDim2.new(1, 0, 1, 0); page.BackgroundTransparency = 1; page.Visible = false
  pages[name] = page
  local btn = Instance.new("TextButton", sidebar)
  btn.Size = UDim2.new(1, -8, 0, 32); btn.Position = UDim2.new(0, 4, 0, y)
  btn.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
  btn.Text = name; btn.TextColor3 = Color3.fromRGB(200, 200, 210)
  btn.Font = Enum.Font.Gotham; btn.TextSize = 12
  Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
  btn.MouseButton1Click:Connect(function()
    for n, p in pairs(pages) do p.Visible = (n == name) end
    for _, c in ipairs(sidebar:GetChildren()) do
      if c:IsA("TextButton") then c.BackgroundColor3 = Color3.fromRGB(30, 30, 40) end
    end
    btn.BackgroundColor3 = Color3.fromRGB(36, 150, 90)
  end)
  return page
end

local function addLabel(parent, text, y)
  local l = Instance.new("TextLabel", parent)
  l.Size = UDim2.new(1, -20, 0, 20); l.Position = UDim2.new(0, 10, 0, y)
  l.BackgroundTransparency = 1; l.Text = text
  l.TextColor3 = Color3.fromRGB(180, 180, 190)
  l.Font = Enum.Font.Gotham; l.TextSize = 11
  l.TextXAlignment = Enum.TextXAlignment.Left
  return l
end

local function addToggle(parent, label, y, getter, setter)
  local b = Instance.new("TextButton", parent)
  b.Size = UDim2.new(1, -20, 0, 32); b.Position = UDim2.new(0, 10, 0, y)
  b.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
  b.TextColor3 = Color3.fromRGB(220, 220, 230)
  b.Font = Enum.Font.Gotham; b.TextSize = 12
  Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
  local function rf()
    local on = getter()
    b.Text = label..": "..(on and "ON" or "OFF")
    b.BackgroundColor3 = on and Color3.fromRGB(36, 150, 90) or Color3.fromRGB(40, 40, 52)
  end
  rf()
  b.MouseButton1Click:Connect(function() setter(); rf() end)
  return b
end

-- FITUR
local pFitur = makePage("Fitur", 8)
addToggle(pFitur, "Auto Farm (Put+Break)", 10, function() return CFG.AutoFarm end, function()
  CFG.AutoFarm = not CFG.AutoFarm
  if CFG.AutoFarm then startFarm() end
end)
addToggle(pFitur, "Auto Collect Gems", 50, function() return CFG.AutoGems end, function()
  CFG.AutoGems = not CFG.AutoGems
  if CFG.AutoGems then findDropRefs(true); Drops.findUpdate(); startGems() end
end)
addToggle(pFitur, "Auto Put", 90, function() return CFG.AutoPut end, function() CFG.AutoPut = not CFG.AutoPut end)
addToggle(pFitur, "Auto Break", 130, function() return CFG.AutoBreak end, function() CFG.AutoBreak = not CFG.AutoBreak end)
addLabel(pFitur, "Pilih block di Item, tile di Grid", 172)

-- ITEM
local pItem = makePage("Item", 44)
local itemList = Instance.new("ScrollingFrame", pItem)
itemList.Size = UDim2.new(1, -20, 1, -30); itemList.Position = UDim2.new(0, 10, 0, 10)
itemList.BackgroundTransparency = 1; itemList.BorderSizePixel = 0; itemList.ScrollBarThickness = 4
local il = Instance.new("UIListLayout", itemList); il.Padding = UDim.new(0, 4)
local refreshBtn = Instance.new("TextButton", pItem)
refreshBtn.Size = UDim2.new(1, -20, 0, 26); refreshBtn.Position = UDim2.new(0, 10, 1, -30)
refreshBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
refreshBtn.Text = "Refresh daftar item"; refreshBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
refreshBtn.Font = Enum.Font.Gotham; refreshBtn.TextSize = 11
Instance.new("UICorner", refreshBtn).CornerRadius = UDim.new(0, 6)

local function rebuildItemList()
  for _, c in ipairs(itemList:GetChildren()) do
    if c:IsA("TextButton") then c:Destroy() end
  end
  local ids = placeableIds()
  if #ids == 0 then
    local l = Instance.new("TextLabel", itemList)
    l.Size = UDim2.new(1, 0, 0, 24); l.BackgroundTransparency = 1
    l.Text = "(inventori kosong / belum terbaca)"
    l.TextColor3 = Color3.fromRGB(150, 150, 160); l.Font = Enum.Font.Gotham; l.TextSize = 11
    return
  end
  for _, id in ipairs(ids) do
    local b = Instance.new("TextButton", itemList)
    b.Size = UDim2.new(1, -4, 0, 26)
    b.BackgroundColor3 = (CFG.SelectedId == id) and Color3.fromRGB(36, 150, 90) or Color3.fromRGB(40, 40, 52)
    b.Text = itemName(id).." ["..id.."]"
    b.TextColor3 = Color3.fromRGB(220, 220, 230)
    b.Font = Enum.Font.Gotham; b.TextSize = 11
    Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
    b.MouseButton1Click:Connect(function() CFG.SelectedId = id; rebuildItemList() end)
  end
end
refreshBtn.MouseButton1Click:Connect(rebuildItemList)

-- GRID
local pGrid = makePage("Grid", 80)
local gridFrame = Instance.new("Frame", pGrid)
gridFrame.Size = UDim2.new(0, 220, 0, 220); gridFrame.Position = UDim2.new(0.5, -110, 0.5, -110)
gridFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
Instance.new("UICorner", gridFrame).CornerRadius = UDim.new(0, 8)
local cellSize = 40
for gy = -2, 2 do
  for gx = -2, 2 do
    local c = Instance.new("TextButton", gridFrame)
    c.Size = UDim2.new(0, cellSize-2, 0, cellSize-2)
    c.Position = UDim2.new(0, 6 + (gx+2)*cellSize, 0, 6 + (gy+2)*cellSize)
    c.BackgroundColor3 = Color3.fromRGB(40, 40, 52); c.Text = ""
    Instance.new("UICorner", c).CornerRadius = UDim.new(0, 4)
    local key = gx..","..gy
    if gx == 0 and gy == 0 then
      c.BackgroundColor3 = Color3.fromRGB(36, 150, 90)
      c.Text = "P"; c.TextColor3 = Color3.new(1,1,1); c.Font = Enum.Font.GothamBold
    end
    c.MouseButton1Click:Connect(function()
      if gx == 0 and gy == 0 then return end
      CFG.Offsets[key] = not CFG.Offsets[key]
      c.BackgroundColor3 = CFG.Offsets[key] and Color3.fromRGB(36, 150, 90) or Color3.fromRGB(40, 40, 52)
    end)
  end
end
local clearGrid = Instance.new("TextButton", pGrid)
clearGrid.Size = UDim2.new(1, -20, 0, 28); clearGrid.Position = UDim2.new(0, 10, 1, -34)
clearGrid.BackgroundColor3 = Color3.fromRGB(60, 30, 30)
clearGrid.Text = "Bersihkan pilihan"; clearGrid.TextColor3 = Color3.fromRGB(255, 120, 120)
clearGrid.Font = Enum.Font.Gotham; clearGrid.TextSize = 11
Instance.new("UICorner", clearGrid).CornerRadius = UDim.new(0, 6)
clearGrid.MouseButton1Click:Connect(function()
  for _, c in ipairs(gridFrame:GetChildren()) do
    if c:IsA("TextButton") then
      local gx = math.floor((c.Position.X.Offset - 6) / cellSize) - 2
      local gy = math.floor((c.Position.Y.Offset - 6) / cellSize) - 2
      if not (gx == 0 and gy == 0) then
        CFG.Offsets[gx..","..gy] = nil
        c.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
      end
    end
  end
end)

-- KONEKSI
local pKonek = makePage("Koneksi", 116)
local refLbl = Instance.new("TextLabel", pKonek)
refLbl.Size = UDim2.new(1, -20, 1, -60); refLbl.Position = UDim2.new(0, 10, 0, 10)
refLbl.BackgroundTransparency = 1; refLbl.TextColor3 = Color3.fromRGB(200, 200, 210)
refLbl.Font = Enum.Font.Code; refLbl.TextSize = 11
refLbl.TextXAlignment = Enum.TextXAlignment.Left; refLbl.TextYAlignment = Enum.TextYAlignment.Top
refLbl.TextWrapped = true; refLbl.Text = "Tekan Hubungkan ke game"
local connectBtn = Instance.new("TextButton", pKonek)
connectBtn.Size = UDim2.new(1, -20, 0, 32); connectBtn.Position = UDim2.new(0, 10, 1, -40)
connectBtn.BackgroundColor3 = Color3.fromRGB(36, 150, 90)
connectBtn.Text = "Hubungkan ke game"; connectBtn.TextColor3 = Color3.new(1,1,1)
connectBtn.Font = Enum.Font.GothamBold; connectBtn.TextSize = 12
Instance.new("UICorner", connectBtn).CornerRadius = UDim.new(0, 6)
connectBtn.MouseButton1Click:Connect(function()
  findRefs()
  quickRefs()
  findDropRefs(true)
  Drops.findUpdate()
  rebuildItemList()
  refLbl.Text = refsText()
end)

-- STATISTIK
local pStat = makePage("Statistik", 152)
local statLbl = Instance.new("TextLabel", pStat)
statLbl.Size = UDim2.new(1, -20, 1, -20); statLbl.Position = UDim2.new(0, 10, 0, 10)
statLbl.BackgroundTransparency = 1; statLbl.TextColor3 = Color3.fromRGB(200, 200, 210)
statLbl.Font = Enum.Font.Code; statLbl.TextSize = 12
statLbl.TextXAlignment = Enum.TextXAlignment.Left; statLbl.TextYAlignment = Enum.TextYAlignment.Top
statLbl.Text = "Memuat..."
local T0 = os.clock()
local function updateStats()
  local run = os.clock() - T0
  local h = math.floor(run/3600); local m = math.floor((run%3600)/60); local s = math.floor(run%60)
  statLbl.Text = string.format(
    "Waktu : %02d:%02d:%02d\nPlaced: %d\nBroken: %d\nGems  : %d\nFail  : %d\nLast  : %s\n\n%s",
    h,m,s,CFG.Placed,CFG.Broken,CFG.Collected,CFG.CollectFail,CFG.LastAction,refsText()
  )
end

-- SETELAN
local pSet = makePage("Setelan", 188)
addLabel(pSet, "Walkspeed: "..CFG.Speed.."%", 10)
local spdBtn = Instance.new("TextButton", pSet)
spdBtn.Size = UDim2.new(1, -20, 0, 28); spdBtn.Position = UDim2.new(0, 10, 0, 34)
spdBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
spdBtn.Text = "Speed +10 (kanan -10)"; spdBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
spdBtn.Font = Enum.Font.Gotham; spdBtn.TextSize = 11
Instance.new("UICorner", spdBtn).CornerRadius = UDim.new(0, 6)
local spdLbl = addLabel(pSet, "Walkspeed: "..CFG.Speed.."%", 68)
spdBtn.MouseButton1Click:Connect(function()
  CFG.Speed = math.clamp(CFG.Speed + 10, 50, 250)
  spdLbl.Text = "Walkspeed: "..CFG.Speed.."%"
end)
spdBtn.MouseButton2Click:Connect(function()
  CFG.Speed = math.clamp(CFG.Speed - 10, 50, 250)
  spdLbl.Text = "Walkspeed: "..CFG.Speed.."%"
end)
addToggle(pSet, "Anti AFK", 100, function() return CFG.AntiAfk end, function() CFG.AntiAfk = not CFG.AntiAfk end)
addToggle(pSet, "Mute Punch", 140, function() return CFG.MutePunch end, function() CFG.MutePunch = not CFG.MutePunch end)
addToggle(pSet, "Visual", 180, function() return CFG.Visual end, function() CFG.Visual = not CFG.Visual end)

pages["Fitur"].Visible = true

task.spawn(function()
  while gui.Parent do
    updateStats()
    task.wait(0.5)
  end
end)

-- Drag header
local dragging, di, ds, sp
header.InputBegan:Connect(function(i)
  if i.UserInputType == Enum.UserInputType.MouseButton1 then
    dragging = true; ds = i.Position; sp = main.Position
    i.Changed:Connect(function()
      if i.UserInputState == Enum.UserInputState.End then dragging = false end
    end)
  end
end)
header.InputChanged:Connect(function(i)
  if i.UserInputType == Enum.UserInputType.MouseMovement then di = i end
end)
UserInputService.InputChanged:Connect(function(i)
  if dragging and i == di then
    local d = i.Position - ds
    main.Position = UDim2.new(sp.X.Scale, sp.X.Offset + d.X, sp.Y.Scale, sp.Y.Offset + d.Y)
  end
end)

if CFG.AntiAfk then
  LocalPlayer.Idled:Connect(function()
    VirtualUser:CaptureController()
    VirtualUser:ClickButton2(Vector2.new())
  end)
end

task.spawn(function()
  task.wait(1)
  findRefs()
  quickRefs()
  findDropRefs(true)
  Drops.findUpdate()
  rebuildItemList()
  refLbl.Text = refsText()
end)

Session.Destroy = function()
  pcall(function() gui:Destroy() end)
end

print("[GROWBLOX AUTO v5.0] loaded. Logo G bisa di-drag, klik buat buka menu.")
