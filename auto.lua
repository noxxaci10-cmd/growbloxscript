-- ============================================================
-- GROWBLOX AUTO v3.2 — FINAL (utuh, siap upload ke GitHub)
-- Upload isi ini ke: growbloxscript/auto.lua
-- Loadstring: loadstring(game:HttpGet("https://raw.githubusercontent.com/nexaix18-cmd/growbloxscript/refs/heads/main/auto.lua"))()
-- ============================================================

local Players            = game:GetService("Players")
local ReplicatedStorage  = game:GetService("ReplicatedStorage")
local RunService         = game:GetService("RunService")
local VirtualUser        = game:GetService("VirtualUser")
local UserInputService   = game:GetService("UserInputService")
local LP                 = Players.LocalPlayer
local PlayerGui          = LP:WaitForChild("PlayerGui")

-- GUARD: kalau script pernah ke-load sebelumnya, hapus dulu GUI lamanya
local G = (getgenv and getgenv()) or _G
if G.__GrowbloxAutoV3 and G.__GrowbloxAutoV3.Destroy then
    pcall(G.__GrowbloxAutoV3.Destroy)
end
local Session = { Destroy = function() end }
G.__GrowbloxAutoV3 = Session

-- ============================================================
-- LOAD MODUL GAME (dibungkus pcall biar nggak crash kalau beda versi)
-- ============================================================
local Shared         = ReplicatedStorage:FindFirstChild("Shared")
local WorldRemotes   = ReplicatedStorage:FindFirstChild("WorldRemotes")
local SetTileRemote  = WorldRemotes and WorldRemotes:FindFirstChild("SetTile")
local TakeDropRemote = WorldRemotes and WorldRemotes:FindFirstChild("TakeDrop")

local ItemDB, InventoryModule, Net
if Shared then
    local ok1, m = pcall(require, Shared:FindFirstChild("ItemDB"))
    if ok1 then ItemDB = m end
    local ok2, m = pcall(require, Shared:FindFirstChild("Inventory"))
    if ok2 then InventoryModule = m end
    local ok3, m = pcall(require, Shared:FindFirstChild("Net"))
    if ok3 then Net = m end
end

-- ============================================================
-- CFG
-- ============================================================
local CFG = {
    AutoFarm     = false,
    AutoGems     = false,
    AutoPut      = true,
    AutoBreak    = true,
    PlaceMs      = 200,
    BreakMs      = 180,
    BreakBackground = true,
    HitsOverride = 0,
    SelectedId   = nil,
    Offsets      = {},
    CalibX       = 0,
    CalibY       = 0,
    AntiAfk      = true,
    MutePunch    = true,
    GemRadius    = 8,
    GemScanMs    = 250,
    Placed = 0, Broken = 0, Collected = 0, CollectFail = 0,
    LastAction = "-",
}

-- ============================================================
-- REFS
-- ============================================================
local Refs = { World=nil, Inv=nil, SetTile=nil, State=nil, Punch=nil, Gems=nil }
local Drops = { list=nil, update=nil }
local HitCount, PlacedAt = {}, {}
local DropFailUntil = {}

-- ============================================================
-- UTIL / GETGC
-- ============================================================
local getconsts = (debug and debug.getconstants) or getconstants

local function isSetTileFn(fn)
    if not getconsts then return false end
    local ok, c = pcall(getconsts, fn)
    if not ok or type(c) ~= "table" then return false end
    local s, p, f = false, false, false
    for _, v in pairs(c) do
        if v == "tile" or v == "SetTile" then s = true
        elseif v == "placedAt" then p = true
        elseif v == "flips" then f = true end
    end
    return s and p and f
end

local function isPunchFn(fn)
    if not getconsts then return false end
    local ok, c = pcall(getconsts, fn)
    if not ok or type(c) ~= "table" then return false end
    local v1, v2 = false, false
    for _, v in pairs(c) do
        if v == "Empty the Vending Machine first!" then v1 = true
        elseif v == "newCrack" or v == "HarvestProvider" then v2 = true end
    end
    return v1 and v2
end

local function isStateHolder(t)
    local fn = rawget(t, "state")
    if type(fn) ~= "function" then return false end
    local ok, s = pcall(fn)
    return ok and type(s) == "table" and type(s.x) == "number" and type(s.y) == "number"
end

local function findRefs()
    Refs.World, Refs.Inv, Refs.SetTile, Refs.State, Refs.Punch, Refs.Gems =
        nil, nil, nil, nil, nil, nil
    if not getgc then return false, "Xeno nggak punya getgc" end
    for _, v in ipairs(getgc(true)) do
        local tv = type(v)
        if tv == "table" then
            if not Refs.World then
                local ok, res = pcall(function()
                    return type(rawget(v,"fg")) == "table" and type(rawget(v,"bg")) == "table"
                        and type(rawget(v,"w")) == "number" and rawget(v,"spawn") ~= nil
                end)
                if ok and res then Refs.World = v end
            end
            if not Refs.Inv and InventoryModule then
                local ok, res = pcall(function()
                    return getmetatable(v) == InventoryModule and type(rawget(v,"slots")) == "table"
                end)
                if ok and res then Refs.Inv = v end
            end
            if not Refs.State then
                local ok, res = pcall(isStateHolder, v)
                if ok and res then Refs.State = rawget(v, "state") end
            end
            if not Refs.Gems then
                local ok, res = pcall(function() return type(rawget(v,"addGems")) == "function" end)
                if ok and res then Refs.Gems = v end
            end
        elseif tv == "function" then
            if not Refs.SetTile and isSetTileFn(v) then Refs.SetTile = v end
            if not Refs.Punch   and isPunchFn(v)   then Refs.Punch   = v end
        end
    end
    return Refs.World ~= nil
end

local function getUpvalues(fn)
    if debug and debug.getupvalues then
        local ok, u = pcall(debug.getupvalues, fn)
        if ok and type(u) == "table" then return u end
    end
    return {}
end

local function isDropList(t)
    if type(t) ~= "table" or t == Refs.World then return false end
    local first = rawget(t, 1)
    if first == nil then return next(t) == nil end
    return type(first) == "table" and rawget(first,"uid") ~= nil and rawget(first,"frame") ~= nil
end

local function findDropRefs()
    Drops.list = nil
    local w = Refs.World
    local dl = w and rawget(w, "dropList")
    if type(dl) == "function" then
        local ok, l = pcall(dl)
        if ok and isDropList(l) then Drops.list = l end
    end
    if not Drops.list and w then
        local wd = rawget(w, "dropTaken")
        if type(wd) == "function" then
            for _, u in pairs(getUpvalues(wd)) do
                if isDropList(u) then Drops.list = u; break end
            end
        end
    end
    if not Drops.list then
        for _, v in ipairs(getgc(true)) do
            if isDropList(v) then Drops.list = v; break end
        end
    end
    return Drops.list ~= nil
end

-- ============================================================
-- TILE / POSISI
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
            return math.floor(s.x) + CFG.CalibX, math.floor(s.y - 0.475) + CFG.CalibY
        end
    end
    return nil
end

local function sortedOffsets()
    local list = {}
    for k in pairs(CFG.Offsets) do
        local dx, dy = string.match(k, "^(-?%d+),(-?%d+)$")
        table.insert(list, { dx=tonumber(dx), dy=tonumber(dy) })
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
    local it = ItemDB and ItemDB[id]
    return (it and it.name) or ("Item #"..tostring(id))
end

local function invCount(id)
    if not Refs.Inv then return 0 end
    local ok, n = pcall(function() return Refs.Inv:count(id) end)
    return ok and n or 0
end

local function isPlaceable(id)
    local it = ItemDB and ItemDB[id]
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
    local it = ItemDB and ItemDB[id]
    if not it then return 4 end
    return tonumber((it.kind == "seed") and 20 or it.hits) or 4
end

local function canBreak(id)
    if id == 0 then return false end
    local it = ItemDB and ItemDB[id]
    if not it then return true end
    if it.lock or it.area or it.vend or it.display then return false end
    local h = (it.kind == "seed") and 20 or it.hits
    return h == nil or h > 0
end

-- ============================================================
-- PLACE & BREAK
-- ============================================================
local PLACE_GUARD = 0.32

local function sendSetTile(layer, x, y, id)
    if Refs.SetTile then
        local ok = pcall(Refs.SetTile, layer, x, y, id, false, false)
        if ok then return true end
    end
    if Net and type(Net.tile) == "table" and Net.tile.send then
        local ok = pcall(Net.tile.send, { layer=(layer=="bg") and 2 or 1, x=x, y=y, id=id, flip=false })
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

local function tryPlace(x, y)
    local sel = CFG.SelectedId
    if not sel then return nil end
    local fg = tileAt("fg", x, y)
    if fg == nil or fg ~= 0 then return nil end
    local it = ItemDB and ItemDB[sel]
    local layer = (it and it.background) and "bg" or "fg"
    if layer == "bg" then
        local bg = tileAt("bg", x, y)
        if bg ~= 0 then return nil end
    end
    if invCount(sel) <= 0 then return "habis" end

    sendSetTile(layer, x, y, sel)
    if Refs.Inv then pcall(function() Refs.Inv:remove(sel, 1) end) end
    local key = x..","..y
    HitCount[key] = nil
    PlacedAt[key] = os.clock()
    CFG.Placed += 1
    CFG.LastAction = "Place "..itemName(sel).." ("..x..","..y..")"
    return "place"
end

local function tryBreak(x, y)
    local key = x..","..y
    local fg = tileAt("fg", x, y)
    if fg == nil then return nil end
    local bg = tileAt("bg", x, y)
    local layer, id
    if fg ~= 0 then layer, id = "fg", fg
    elseif CFG.BreakBackground and bg and bg ~= 0 then layer, id = "bg", bg end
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
            CFG.Broken += 1
            CFG.LastAction = "Break "..itemName(id).." ("..x..","..y..")"
            return "broke"
        end
        CFG.LastAction = "Pukul "..itemName(id).." ("..x..","..y..")"
        return "hit"
    end

    local hc = HitCount[key]
    if not hc or hc.id ~= id then hc = { id=id, n=0 }; HitCount[key]=hc end
    hc.n += 1
    if Net and type(Net.act) == "table" and Net.act.send then
        pcall(Net.act.send, { x=x+0.5, y=y+0.5 })
    end
    if hc.n >= hitsNeeded(id) then
        sendSetTile(layer, x, y, 0)
        HitCount[key] = nil
        CFG.Broken += 1
        CFG.LastAction = "Break "..itemName(id)
        return "broke"
    end
    CFG.LastAction = "Pukul "..itemName(id).." "..hc.n.."/"..hitsNeeded(id)
    return "hit"
end

-- ============================================================
-- AUTO FARM (Put + Break TERUS-MENERUS)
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
            if tileAt("fg", tx, ty) == 0 then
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
    local now = os.clock()
    local worldTake = Refs.World and rawget(Refs.World, "takeDrop")

    for _, d in ipairs(list) do
        if type(d) == "table" and type(d.x) == "number" and (d.n or 0) > 0 and not d.taking then
            local isGem = (d.id == 112) or itemName(d.id):lower():find("gem") ~= nil
            if isGem and math.abs(d.x - cx) <= CFG.GemRadius and math.abs(d.y - cy) <= CFG.GemRadius then
                if not (DropFailUntil[d.uid] and now < DropFailUntil[d.uid]) then
                    local amt = d.n or 1
                    d.taking = true
                    local okT, taken
                    if type(worldTake) == "function" then
                        okT, taken = pcall(worldTake, d.uid, amt)
                    elseif TakeDropRemote then
                        okT, taken = pcall(TakeDropRemote.InvokeServer, TakeDropRemote, d.uid, amt)
                    end
                    d.taking = false
                    if okT and type(taken) == "number" and taken > 0 then
                        if d.id == 112 and Refs.Gems then
                            pcall(Refs.Gems.addGems, taken)
                        elseif Refs.Inv then
                            pcall(function() Refs.Inv:add(d.id, taken) end)
                        end
                        if Drops.update then
                            pcall(Drops.update, d, math.max(0, (d.n or 0) - taken))
                        else
                            local i = table.find(list, d); if i then table.remove(list, i) end
                        end
                        CFG.Collected += taken
                        CFG.LastAction = "Gem +"..taken
                    else
                        DropFailUntil[d.uid] = now + 1
                        CFG.CollectFail += 1
                    end
                    return
                end
            end
        end
    end
end

-- ============================================================
-- LOOP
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
    startLoop("farm", function() return CFG.AutoFarm end, autoFarmTick, 0.15)
end
local function startGems()
    startLoop("gems", function() return CFG.AutoGems end, collectGemsTick, CFG.GemScanMs/1000)
end

-- ============================================================
-- GUI (BERTAB + DRAG + CLOSE)
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "GrowbloxAutoV3"
gui.ResetOnSpawn = false
gui.Parent = PlayerGui

local main = Instance.new("Frame", gui)
main.Size = UDim2.new(0, 380, 0, 340)
main.Position = UDim2.new(0.5, -190, 0.5, -170)
main.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
main.BorderSizePixel = 0
main.Active = true
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)
local stroke = Instance.new("UIStroke", main)
stroke.Color = Color3.fromRGB(60, 220, 140)
stroke.Thickness = 1.5

local header = Instance.new("Frame", main)
header.Size = UDim2.new(1, 0, 0, 38)
header.BackgroundColor3 = Color3.fromRGB(24, 24, 34)
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

local htitle = Instance.new("TextLabel", header)
htitle.Size = UDim2.new(1, -60, 1, 0)
htitle.Position = UDim2.new(0, 14, 0, 0)
htitle.BackgroundTransparency = 1
htitle.Text = "GROWBLOX AUTO v3.2"
htitle.TextColor3 = Color3.fromRGB(80, 255, 160)
htitle.Font = Enum.Font.GothamBold
htitle.TextSize = 14
htitle.TextXAlignment = Enum.TextXAlignment.Left

local closeBtn = Instance.new("TextButton", header)
closeBtn.Size = UDim2.new(0, 30, 0, 30)
closeBtn.Position = UDim2.new(1, -36, 0, 4)
closeBtn.BackgroundColor3 = Color3.fromRGB(60, 30, 30)
closeBtn.Text = "×"
closeBtn.TextColor3 = Color3.fromRGB(255, 120, 120)
closeBtn.Font = Enum.Font.GothamBold
closeBtn.TextSize = 18
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)
closeBtn.MouseButton1Click:Connect(function() gui.Enabled = false end)

local sidebar = Instance.new("Frame", main)
sidebar.Size = UDim2.new(0, 120, 1, -38)
sidebar.Position = UDim2.new(0, 0, 0, 38)
sidebar.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
sidebar.BorderSizePixel = 0
local sbl = Instance.new("UIListLayout", sidebar)
sbl.Padding = UDim.new(0, 4)

local content = Instance.new("Frame", main)
content.Size = UDim2.new(1, -120, 1, -38)
content.Position = UDim2.new(0, 120, 0, 38)
content.BackgroundTransparency = 1
content.ClipsDescendants = true

local pages = {}
local function makePage(name, y)
    local page = Instance.new("Frame", content)
    page.Size = UDim2.new(1, 0, 1, 0)
    page.BackgroundTransparency = 1
    page.Visible = false
    pages[name] = page

    local btn = Instance.new("TextButton", sidebar)
    btn.Size = UDim2.new(1, -8, 0, 32)
    btn.Position = UDim2.new(0, 4, 0, y)
    btn.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
    btn.Text = name
    btn.TextColor3 = Color3.fromRGB(200, 200, 210)
    btn.Font = Enum.Font.Gotham
    btn.TextSize = 12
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
    l.Size = UDim2.new(1, -20, 0, 20)
    l.Position = UDim2.new(0, 10, 0, y)
    l.BackgroundTransparency = 1
    l.Text = text
    l.TextColor3 = Color3.fromRGB(180, 180, 190)
    l.Font = Enum.Font.Gotham
    l.TextSize = 11
    l.TextXAlignment = Enum.TextXAlignment.Left
    return l
end

local function addToggle(parent, label, y, getter, setter)
    local b = Instance.new("TextButton", parent)
    b.Size = UDim2.new(1, -20, 0, 32)
    b.Position = UDim2.new(0, 10, 0, y)
    b.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
    b.TextColor3 = Color3.fromRGB(220, 220, 230)
    b.Font = Enum.Font.Gotham
    b.TextSize = 12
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

-- Page 1: FITUR
local pFitur = makePage("Fitur", 8)
addToggle(pFitur, "Auto Farm (Put+Break)", 10, function() return CFG.AutoFarm end, function()
    CFG.AutoFarm = not CFG.AutoFarm
    if CFG.AutoFarm then startFarm() end
end)
addToggle(pFitur, "Auto Collect Gems", 50, function() return CFG.AutoGems end, function()
    CFG.AutoGems = not CFG.AutoGems
    if CFG.AutoGems then findDropRefs(); startGems() end
end)
addToggle(pFitur, "Auto Put", 90, function() return CFG.AutoPut end, function() CFG.AutoPut = not CFG.AutoPut end)
addToggle(pFitur, "Auto Break", 130, function() return CFG.AutoBreak end, function() CFG.AutoBreak = not CFG.AutoBreak end)
addLabel(pFitur, "Pilih block di tab Item, tile di tab Grid", 172)

-- Page 2: ITEM
local pItem = makePage("Item", 44)
local itemList = Instance.new("ScrollingFrame", pItem)
itemList.Size = UDim2.new(1, -20, 1, -30)
itemList.Position = UDim2.new(0, 10, 0, 10)
itemList.BackgroundTransparency = 1
itemList.BorderSizePixel = 0
itemList.ScrollBarThickness = 4
local il = Instance.new("UIListLayout", itemList)
il.Padding = UDim.new(0, 4)

local refreshBtn = Instance.new("TextButton", pItem)
refreshBtn.Size = UDim2.new(1, -20, 0, 26)
refreshBtn.Position = UDim2.new(0, 10, 1, -30)
refreshBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
refreshBtn.Text = "Refresh daftar item"
refreshBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
refreshBtn.Font = Enum.Font.Gotham
refreshBtn.TextSize = 11
Instance.new("UICorner", refreshBtn).CornerRadius = UDim.new(0, 6)

local function rebuildItemList()
    for _, c in ipairs(itemList:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end
    local ids = placeableIds()
    if #ids == 0 then
        local l = Instance.new("TextLabel", itemList)
        l.Size = UDim2.new(1, 0, 0, 24)
        l.BackgroundTransparency = 1
        l.Text = "(inventori kosong / belum terbaca)"
        l.TextColor3 = Color3.fromRGB(150, 150, 160)
        l.Font = Enum.Font.Gotham
        l.TextSize = 11
        return
    end
    for _, id in ipairs(ids) do
        local b = Instance.new("TextButton", itemList)
        b.Size = UDim2.new(1, -4, 0, 26)
        b.BackgroundColor3 = (CFG.SelectedId == id) and Color3.fromRGB(36, 150, 90) or Color3.fromRGB(40, 40, 52)
        b.Text = itemName(id).." ["..id.."]"
        b.TextColor3 = Color3.fromRGB(220, 220, 230)
        b.Font = Enum.Font.Gotham
        b.TextSize = 11
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
        b.MouseButton1Click:Connect(function()
            CFG.SelectedId = id
            rebuildItemList()
        end)
    end
end
refreshBtn.MouseButton1Click:Connect(rebuildItemList)

-- Page 3: GRID
local pGrid = makePage("Grid", 80)
local gridFrame = Instance.new("Frame", pGrid)
gridFrame.Size = UDim2.new(0, 220, 0, 220)
gridFrame.Position = UDim2.new(0.5, -110, 0.5, -110)
gridFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
Instance.new("UICorner", gridFrame).CornerRadius = UDim.new(0, 8)
local cellSize = 40
for gy = -2, 2 do
    for gx = -2, 2 do
        local c = Instance.new("TextButton", gridFrame)
        c.Size = UDim2.new(0, cellSize-2, 0, cellSize-2)
        c.Position = UDim2.new(0, 6 + (gx+2)*cellSize, 0, 6 + (gy+2)*cellSize)
        c.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
        c.Text = ""
        Instance.new("UICorner", c).CornerRadius = UDim.new(0, 4)
        local key = gx..","..gy
        if gx == 0 and gy == 0 then
            c.BackgroundColor3 = Color3.fromRGB(36, 150, 90)
            c.Text = "P"
            c.TextColor3 = Color3.new(1,1,1)
            c.Font = Enum.Font.GothamBold
        end
        c.MouseButton1Click:Connect(function()
            if gx == 0 and gy == 0 then return end
            CFG.Offsets[key] = not CFG.Offsets[key]
            c.BackgroundColor3 = CFG.Offsets[key] and Color3.fromRGB(36, 150, 90) or Color3.fromRGB(40, 40, 52)
        end)
    end
end
local clearGrid = Instance.new("TextButton", pGrid)
clearGrid.Size = UDim2.new(1, -20, 0, 28)
clearGrid.Position = UDim2.new(0, 10, 1, -34)
clearGrid.BackgroundColor3 = Color3.fromRGB(60, 30, 30)
clearGrid.Text = "Bersihkan pilihan"
clearGrid.TextColor3 = Color3.fromRGB(255, 120, 120)
clearGrid.Font = Enum.Font.Gotham
clearGrid.TextSize = 11
Instance.new("UICorner", clearGrid).CornerRadius = UDim.new(0, 6)
clearGrid.MouseButton1Click:Connect(function()
    for _, c in ipairs(gridFrame:GetChildren()) do
        if c:IsA("TextButton") then
            local gx, gy = 0, 0
            local pos = c.Position.X.Offset
            local py = c.Position.Y.Offset
            gx = math.floor((pos - 6) / cellSize) - 2
            gy = math.floor((py - 6) / cellSize) - 2
            if not (gx == 0 and gy == 0) then
                CFG.Offsets[gx..","..gy] = nil
                c.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
            end
        end
    end
end)

-- Page 4: KONEKSI
local pKonek = makePage("Koneksi", 116)
local refLbl = Instance.new("TextLabel", pKonek)
refLbl.Size = UDim2.new(1, -20, 1, -60)
refLbl.Position = UDim2.new(0, 10, 0, 10)
refLbl.BackgroundTransparency = 1
refLbl.TextColor3 = Color3.fromRGB(200, 200, 210)
refLbl.Font = Enum.Font.Code
refLbl.TextSize = 11
refLbl.TextXAlignment = Enum.TextXAlignment.Left
refLbl.TextYAlignment = Enum.TextYAlignment.Top
refLbl.TextWrapped = true
refLbl.Text = "Tekan Hubungkan ke game"

local connectBtn = Instance.new("TextButton", pKonek)
connectBtn.Size = UDim2.new(1, -20, 0, 32)
connectBtn.Position = UDim2.new(0, 10, 1, -40)
connectBtn.BackgroundColor3 = Color3.fromRGB(36, 150, 90)
connectBtn.Text = "Hubungkan ke game"
connectBtn.TextColor3 = Color3.new(1,1,1)
connectBtn.Font = Enum.Font.GothamBold
connectBtn.TextSize = 12
Instance.new("UICorner", connectBtn).CornerRadius = UDim.new(0, 6)

local function refsText()
    return "World: "..(Refs.World and "OK" or "TIDAK")
        .." | Inv: "..(Refs.Inv and "OK" or "TIDAK")
        .." | SetTile: "..(Refs.SetTile and "OK" or "cadangan")
        .." | State: "..(Refs.State and "OK" or "TIDAK")
        .." | Punch: "..(Refs.Punch and "OK" or "TIDAK")
        .." | Gems: "..(Refs.Gems and "OK" or "TIDAK")
        .." | Drop: "..(Drops.list and "OK" or "TIDAK")
end

connectBtn.MouseButton1Click:Connect(function()
    findRefs()
    findDropRefs()
    rebuildItemList()
    refLbl.Text = refsText()
end)

-- Page 5: STATISTIK
local pStat = makePage("Statistik", 152)
local statLbl = Instance.new("TextLabel", pStat)
statLbl.Size = UDim2.new(1, -20, 1, -20)
statLbl.Position = UDim2.new(0, 10, 0, 10)
statLbl.BackgroundTransparency = 1
statLbl.TextColor3 = Color3.fromRGB(200, 200, 210)
statLbl.Font = Enum.Font.Code
statLbl.TextSize = 12
statLbl.TextXAlignment = Enum.TextXAlignment.Left
statLbl.TextYAlignment = Enum.TextYAlignment.Top
statLbl.Text = "Memuat..."

local T0 = os.clock()
local function updateStats()
    local run = os.clock() - T0
    local h = math.floor(run/3600)
    local m = math.floor((run%3600)/60)
    local s = math.floor(run%60)
    statLbl.Text = string.format(
        "Waktu : %02d:%02d:%02d\nPlaced: %d\nBroken: %d\nGems  : %d\nFail  : %d\nLast  : %s",
        h, m, s, CFG.Placed, CFG.Broken, CFG.Collected, CFG.CollectFail, CFG.LastAction
    )
end

pages["Fitur"].Visible = true

-- update statistik loop
task.spawn(function()
    while gui.Parent do
        updateStats()
        task.wait(0.5)
    end
end)

-- drag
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

-- hide key
UserInputService.InputBegan:Connect(function(i, p)
    if p then return end
    if i.KeyCode == Enum.KeyCode.RightControl then
        gui.Enabled = not gui.Enabled
    end
end)

-- anti afk
if CFG.AntiAfk then
    LP.Idled:Connect(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end)
end

-- auto init
task.spawn(function()
    task.wait(0.5)
    findRefs()
    findDropRefs()
    rebuildItemList()
    refLbl.Text = refsText()
end)

Session.Destroy = function()
    pcall(function() gui:Destroy() end)
end

print("[GROWBLOX AUTO v3.2] loaded. Buka tab Koneksi kalau refs TIDAK.")
