-- ============================================================
-- GROWBLOX AUTO v3.1 — mesin Kzoyz (getgc refs, grid fg/bg, World.takeDrop)
-- Fitur: Auto Farm (Put + Break TERUS-MENERUS), Auto Collect Gems
-- ============================================================
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local VirtualUser = game:GetService("VirtualUser")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldRemotes = ReplicatedStorage:WaitForChild("WorldRemotes")
local SetTileRemote = WorldRemotes:FindFirstChild("SetTile")
local TakeDropRemote = WorldRemotes:FindFirstChild("TakeDrop")
local ItemDB = require(Shared.ItemDB)
local InventoryModule = require(Shared.Inventory)
local NetOk, Net = pcall(require, Shared.Net)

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
AfterBreakMs = 250,
HitsOverride = 0,
BreakBackground = true,
MultiTarget  = 1,
SelectedId   = nil,
Offsets      = {},
CalibX       = 0,
CalibY       = 0,
AntiAfk      = true,
MutePunch    = true,
Visual       = true,
AutoCollect  = true,
CollectRadius= 3,
CollectMode  = "Sentuhan",
GemRadius    = 8,
GemScanMs    = 200,
Quiet        = false,
Cycles = 0, Placed = 0, Broken = 0, Collected = 0, CollectFail = 0,
LastAction = "-",
}
local Misc = { Speed = 100, InfJump = false, Ghost = false, CustomName = true, NameText = "Growblox Auto v3" }
local State = CFG

-- ============================================================
-- REFS
-- ============================================================
local Refs = {
World = nil, Inv = nil, SetTile = nil, State = nil, Punch = nil,
Menu = nil, Gems = nil, Hud = nil, Trees = nil, Others = nil,
Particles = {}, Arm = nil,
}
local Drops = { list = nil, update = nil, brokeAt = {}, seen = {} }
local DropFailUntil = {}
local Connections = {}
local HitCount = {}
local PlacedAt = {}

-- ============================================================
-- CARI REFS (getgc)
-- ============================================================
local getconsts = (debug and debug.getconstants) or getconstants

local function isSetTileFn(fn)
if not getconsts then return false end
if islclosure and not islclosure(fn) then return false end
local ok, consts = pcall(getconsts, fn)
if not ok or type(consts) ~= "table" then return false end
local hasSend, hasPlaced, hasFlips = false, false, false
for _, c in pairs(consts) do
if c == "tile" or c == "SetTile" then hasSend = true
elseif c == "placedAt" then hasPlaced = true
elseif c == "flips" then hasFlips = true end
end
return hasSend and hasPlaced and hasFlips
end

local function isPunchFn(fn)
if not getconsts then return false end
if islclosure and not islclosure(fn) then return false end
local ok, consts = pcall(getconsts, fn)
if not ok or type(consts) ~= "table" then return false end
local hasVend, hasMark = false, false
for _, c in pairs(consts) do
if c == "Empty the Vending Machine first!" then hasVend = true
elseif c == "newCrack" or c == "HarvestProvider" then hasMark = true end
end
return hasVend and hasMark
end

local function isStateHolder(v)
local fn = rawget(v, "state")
if type(fn) ~= "function" then return false end
local ok, s = pcall(fn)
return ok and type(s) == "table" and type(s.x) == "number" and type(s.y) == "number"
and s.facing ~= nil and s.vx ~= nil
end

local function isGameFn(fn)
if fn == isSetTileFn or fn == isPunchFn then return false end
if isexecutorclosure then
local ok, res = pcall(isexecutorclosure, fn)
if ok and res then return false end
end
local ok, src = pcall(debug.info, fn, "s")
if ok and type(src) == "string" and src ~= "" and not string.
find(src, "GameGui", 1, true) then
return false
end
return true
end

local function findRefs()
Refs.World, Refs.Inv, Refs.SetTile, Refs.State, Refs.Punch, Refs.Menu = nil, nil, nil, nil, nil, nil
Refs.Gems, Refs.Hud, Refs.Others, Refs.Arm = nil, nil, nil, nil
Refs.Particles = {}
if not getgc then return false, "Executor tidak punya getgc()" end
for _, v in ipairs(getgc(true)) do
local tv = type(v)
if tv == "table" then
if not Refs.World then
local ok, isW = pcall(function()
return type(rawget(v, "fg")) == "table" and type(rawget(v, "bg")) == "table"
and type(rawget(v, "w")) == "number" and type(rawget(v, "h")) == "number"
and rawget(v, "spawn") ~= nil
end)
if ok and isW then Refs.World = v end
end
if not Refs.Inv then
local ok, isInv = pcall(function()
return getmetatable(v) == InventoryModule and type(rawget(v, "slots")) == "table"
and rawget(v, "capacity") ~= nil
end)
if ok and isInv then Refs.Inv = v end
end
if not Refs.State then
local ok, isH = pcall(isStateHolder, v)
if ok and isH then Refs.State = rawget(v, "state") end
end
if not Refs.Menu then
local ok, isM = pcall(function()
return type(rawget(v, "openBackpack")) == "function" and type(rawget(v, "ui")) == "table"
end)
if ok and isM then Refs.Menu = v end
end
if not Refs.Gems then
local ok, isG = pcall(function() return type(rawget(v, "addGems")) == "function" end)
if ok and isG then Refs.Gems = v end
end
if not Refs.Hud then
local ok, isH = pcall(function()
return type(rawget(v, "punchRange")) == "function" and type(rawget(v, "handPower")) == "function"
end)
if ok and isH then Refs.Hud = v end
end
if not Refs.Others then
local ok, isO = pcall(function()
return type(rawget(v, "list")) == "function" and type(rawget(v, "where")) == "function"
and type(rawget(v, "playerAt")) == "function"
end)
if ok and isO then Refs.Others = v end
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

local function refsText()
return "World: " .. (Refs.World and "OK" or "TIDAK")
.. " | Inv: " .. (Refs.Inv and "OK" or "TIDAK")
.. " | SetTile: " .. (Refs.SetTile and "OK" or "cadangan")
.. " | State: " .. (Refs.State and "OK" or "cadangan")
.. " | Punch: " .. (Refs.Punch and "OK" or "TIDAK")
.. " | Gems: " .. (Refs.Gems and "OK" or "TIDAK")
.. " | Drop: " .. (Drops.list and "OK" or "TIDAK")
end

-- ============================================================
-- TILE & POSISI
-- ============================================================
local function tileAt(layer, x, y)
local w = Refs.World
if not w or x < 0 or y < 0 or x >= w.w or y >= w.h then return nil end
local grid = w[layer]
local row = grid and grid[y]
return row and (row[x] or 0) or nil
end

local function getView()
local gg = PlayerGui:FindFirstChild("GameGui")
local cam = gg and gg:FindFirstChild("World") and gg.World:FindFirstChild("Camera")
local tiles = cam and cam:FindFirstChild("Tiles")
local pv = cam and cam:FindFirstChild("PlayerView")
if not (tiles and pv) then return nil end
local sample = tiles:FindFirstChildWhichIsA("ImageLabel")
if not sample or sample.AbsoluteSize.X <= 0 then return nil end
return { tiles = tiles, pv = pv, ts = sample.AbsoluteSize.X }
end

local function getPlayerTile()
if Refs.State then
local ok, s = pcall(Refs.State)
if ok and type(s) == "table" and type(s.x) == "number" then
if s.active == false then return nil end
return math.floor(s.x) + CFG.CalibX, math.floor(s.y - 0.475) + CFG.CalibY
end
end
local v = getView()
if not v then return nil end
local center = v.pv.AbsolutePosition + v.pv.AbsoluteSize / 2
local rel = center - v.tiles.AbsolutePosition
return math.floor(rel.X / v.ts) + CFG.CalibX, math.floor(rel.Y / v.ts) + CFG.CalibY
end

local function sortedOffsets()
local list = {}
for key in pairs(CFG.Offsets) do
local dx, dy = string.
match(key, "^(-?%d+),(-?%d+)$")
table.insert(list, { dx = tonumber(dx), dy = tonumber(dy) })
end
table.sort(list, function(a, b)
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
return (it and it.name) or ("Item #" .. tostring(id))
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
ids[#ids + 1] = slot.id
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
local h = (it.kind == "seed") and 20 or it.hits
return tonumber(h) or 4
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

-- ============================================================
-- PLACE
-- ============================================================
local function sendSetTile(layer, x, y, id)
if Refs.SetTile then
local ok = pcall(Refs.SetTile, layer, x, y, id, false, false)
if ok then return true end
end
if NetOk and type(Net) == "table" and type(Net.tile) == "table" then
local ok = pcall(Net.tile.send, { layer = (layer == "bg") and 2 or 1, x = x, y = y, id = id, flip = false })
if not ok then return false end
elseif SetTileRemote then
SetTileRemote:FireServer(layer, x, y, id, false)
else return false end
local grid = Refs.World and Refs.World[layer]
if grid and grid[y] then grid[y][x] = id end
return true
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
local key = x .. "," .. y
HitCount[key] = nil
PlacedAt[key] = os.clock()
CFG.Placed += 1
CFG.LastAction = "Place " .. itemName(sel) .. " (" .. x .. "," .. y .. ")"
return "place"
end

-- ============================================================
-- BREAK
-- ============================================================
local function tryBreak(x, y, includeBg)
if includeBg == nil then includeBg = CFG.BreakBackground end
local key = x .. "," .. y
local fg = tileAt("fg", x, y)
if fg == nil then return nil end
local bg = tileAt("bg", x, y)
local layer, id
if fg ~= 0 then layer, id = "fg", fg
elseif includeBg and bg ~= 0 then layer, id = "bg", bg end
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
        CFG.LastAction = "Break " .. itemName(id) .. " (" .. x .. "," .. y .. ")"
        return "broke"
    end
    CFG.LastAction = "Pukul " .. itemName(id) .. " (" .. x .. "," .. y .. ")"
return "hit"
end

local hc = HitCount[key]
if not hc or hc.id ~= id or hc.layer ~= layer then hc = { id=id, layer=layer, n=0 }; HitCount[key]=hc end
hc.n += 1
if NetOk and type(Net) == "table" and Net.act then
    pcall(Net.act.send, { x = x + 0.5, y = y + 0.5 })
end
local need = hitsNeeded(id)
if hc.n >= need then
    sendSetTile(layer, x, y, 0)
    HitCount[key] = nil
    CFG.Broken += 1
    CFG.LastAction = "Break " .. itemName(id)
    return "broke"
end
CFG.LastAction = "Pukul " .. itemName(id) .. " " .. hc.n .. "/" .. need
return "hit"
end

-- ============================================================
-- AUTO FARM — PUT + BREAK TERUS-MENERUS
-- ============================================================
local lastActionAt = 0
local function autoFarmTick()
local ptx, pty = getPlayerTile()
if not ptx then return end
local offs = sortedOffsets()
if #offs == 0 then return end

-- 1) BREAK semua tile yang bisa dipecah dulu (kalau AutoBreak ON)
if CFG.AutoBreak then
    for _, o in ipairs(offs) do
        local tx, ty = ptx + o.dx, pty + o.dy
        local fg = tileAt("fg", tx, ty)
        if fg and fg ~= 0 and canBreak(fg) then
            local r = tryBreak(tx, ty)
            if r == "broke" then
                CFG.Cycles += 1
                lastActionAt = os.clock()
                return "broke"
            elseif r == "hit" then
                lastActionAt = os.clock()
                return "hit"
            end
        end
    end
end

-- 2) PUT semua tile kosong (kalau AutoPut ON dan ada item dipilih)
if CFG.AutoPut and CFG.SelectedId then
    for _, o in ipairs(offs) do
        local tx, ty = ptx + o.dx, pty + o.dy
        local fg = tileAt("fg", tx, ty)
        if fg == 0 then
            local r = tryPlace(tx, ty)
            if r == "place" then
                lastActionAt = os.clock()
                return "place"
            elseif r == "habis" then
                -- block habis: tetap break kalau ada block di tile lain
                CFG.LastAction = "Block " .. itemName(CFG.SelectedId) .. " habis"
            end
        end
    end
end
end

-- ============================================================
-- AUTO COLLECT GEMS
-- ============================================================
local function collectGemsTick()
local list = Drops.list
if not list then return end
local ok, s = pcall(function() return Refs.State() end)
if not (ok and type(s) == "table" and type(s.x) == "number") then return end
local cx, cy = s.x, s.y - 0.475
local R = CFG.GemRadius
local now = os.clock()
for _, d in ipairs(list) do
if type(d) == "table" and type(d.x) == "number" and (d.n or 0) > 0 and not d.taking then
local isGem = (d.id == 112)
if not isGem then
local nm = itemName(d.id):lower()
isGem = nm:find("gem") or nm:find("diamond") or nm:find("crystal")
end
if isGem and math.abs(d.x - cx) <= R and math.abs(d.y - cy) <= R then
if not (DropFailUntil[d.uid] and now < DropFailUntil[d.uid]) then
local worldTake = Refs.World and rawget(Refs.World, "takeDrop")
local amount = d.n or 1
if d.id ~= 112 and Refs.Inv then
local okr, room = pcall(function() return Refs.Inv:room(d.id) end)
if okr and type(room) == "number" then amount = math.min(amount, room) end
end
if amount > 0 then
d.taking = true
local okT, taken
if type(worldTake) == "function" then
okT, taken = pcall(worldTake, d.uid, amount)
elseif TakeDropRemote then
okT, taken = pcall(TakeDropRemote.InvokeServer, TakeDropRemote, d.uid, amount)
end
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
local i = table.find(list, d)
if i then table.remove(list, i) end
end
CFG.Collected += taken
CFG.LastAction = "Gem +" .. taken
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
end

-- ============================================================
-- LOOP THREAD (auto put+break kontinu tanpa henti)
-- ============================================================
local threads = {}
local function startLoop(key, cond, fn, delay)
if threads[key] then return end
threads[key] = task.spawn(function()
while cond() do
local r = pcall(fn)
-- jeda dinamis: kalau aksi (place / hit / break) berhasil, pakai jeda pendek
local now = os.clock()
if lastActionAt > now - 0.1 then
task.wait(math.min(delay, CFG.BreakMs / 1000))
else
task.wait(math.max(delay, CFG.PlaceMs / 1000))
end
end
threads[key] = nil
end)
end

local function startFarm()
startLoop("farm", function() return CFG.AutoFarm end, function()
if Misc.Speed ~= 100 then
local c = LocalPlayer.Character
local h = c and c:FindFirstChildOfClass("Humanoid")
if h then h.WalkSpeed = 16 * (Misc.Speed / 100) end
end
autoFarmTick()
end, 0.1)
end

local function startGems()
startLoop("gems", function() return CFG.AutoGems end, collectGemsTick, CFG.GemScanMs / 1000)
end

-- ============================================================
-- FIND DROPS
-- ============================================================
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

local function isDropList(t)
if type(t) ~= "table" or t == Refs.World then return false end
local first = rawget(t, 1)
if first == nil then return next(t) == nil end
return type(first) == "table" and rawget(first, "uid") ~= nil and rawget(first, "frame") ~= nil
end

local function findDropRefs()
local w0 = Refs.World
local dl = w0 and rawget(w0, "dropList")
if type(dl) == "function" then
local okl, l = pcall(dl)
if okl and isDropList(l) then Drops.list = l; return true end
end
if Drops.list then return true end
local wd = Refs.World and rawget(Refs.World, "dropTaken")
if type(wd) == "function" then
for _, u in pairs(getUpvalues(wd)) do
if not Drops.list and isDropList(u) then Drops.list = u end
end
end
local ev = WorldRemotes:FindFirstChild("DropTaken")
if not Drops.list and ev and getconnections then
local ok, conns = pcall(getconnections, ev.OnClientEvent)
if ok and type(conns) == "table" then
for _, c in ipairs(conns) do
local okf, fn = pcall(function() return c.Function end)
if okf and type(fn) == "function" then
for _, u in pairs(getUpvalues(fn)) do
if not Drops.list and isDropList(u) then Drops.list = u end
end
end
if Drops.list then break end
end
end
end
return Drops.list ~= nil
end

local function findDropUpdate()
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

-- ============================================================
-- GUI
-- ============================================================
local gui = Instance.new("ScreenGui")
gui.Name = "GrowbloxAutoV3"; gui.ResetOnSpawn = false
gui.Parent = LocalPlayer:WaitForChild("PlayerGui")

local main = Instance.new("Frame")
main.Size = UDim2.new(0, 380, 0, 340)
main.Position = UDim2.new(0.5, -190, 0.5, -170)
main.BackgroundColor3 = Color3.fromRGB(16, 16, 22)
main.BorderSizePixel = 0; main.Active = true; main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)
local stroke = Instance.new("UIStroke", main)
stroke.Color = Color3.fromRGB(60, 220, 140); stroke.Thickness = 1.5

local header = Instance.new("Frame", main)
header.Size = UDim2.new(1, 0, 0, 38); header.BackgroundColor3 = Color3.fromRGB(24, 24, 34)
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)
local htitle = Instance.new("TextLabel", header)
htitle.Size = UDim2.new(1, -60, 1, 0); htitle.Position = UDim2.new(0, 14, 0, 0)
htitle.
BackgroundTransparency = 1
htitle.Text = "GROWBLOX AUTO v3.1"
htitle.TextColor3 = Color3.fromRGB(80, 255, 160)
htitle.Font = Enum.Font.GothamBold; htitle.TextSize = 14
htitle.TextXAlignment = Enum.TextXAlignment.Left

local closeBtn = Instance.new("TextButton", header)
closeBtn.Size = UDim2.new(0, 30, 0, 30); closeBtn.Position = UDim2.new(1, -36, 0, 4)
closeBtn.BackgroundColor3 = Color3.fromRGB(60, 30, 30); closeBtn.Text = "×"
closeBtn.TextColor3 = Color3.fromRGB(255, 120, 120)
closeBtn.Font = Enum.Font.GothamBold; closeBtn.TextSize = 18
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)
closeBtn.MouseButton1Click:Connect(function() gui.Enabled = false end)

local sidebar = Instance.new("Frame", main)
sidebar.Size = UDim2.new(0, 120, 1, -38); sidebar.Position = UDim2.new(0, 0, 0, 38)
sidebar.BackgroundColor3 = Color3.fromRGB(20, 20, 28); sidebar.BorderSizePixel = 0
local sbl = Instance.new("UIListLayout", sidebar)
sbl.Padding = UDim.new(0, 4); sbl.SortOrder = Enum.SortOrder.LayoutOrder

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
return page, btn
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
b.Text = label .. ": " .. (on and "ON" or "OFF")
b.BackgroundColor3 = on and Color3.fromRGB(36, 150, 90) or Color3.fromRGB(40, 40, 52)
b.TextColor3 = on and Color3.fromRGB(255,255,255) or Color3.fromRGB(220,220,230)
end
rf()
b.MouseButton1Click:Connect(function() setter(); rf() end)
return b, rf
end

-- Page 1: FITUR
local pFitur = makePage("Fitur", 8)
addToggle(pFitur, "Auto Farm (Put+Break)", 10, function() return CFG.AutoFarm end, function()
CFG.AutoFarm = not CFG.AutoFarm
if CFG.AutoFarm then startFarm() end
end)
addToggle(pFitur, "Auto Collect Gems", 50, function() return CFG.AutoGems end, function()
CFG.AutoGems = not CFG.AutoGems
if CFG.AutoGems then
findDropRefs()
findDropUpdate()
startGems()
end
end)
addToggle(pFitur, "Auto Put", 90, function() return CFG.AutoPut end, function() CFG.AutoPut = not CFG.AutoPut end)
addToggle(pFitur, "Auto Break", 130, function() return CFG.AutoBreak end, function() CFG.AutoBreak = not CFG.AutoBreak end)
addLabel(pFitur, "Pilih block di tab Item, pilih tile di tab Grid", 172)

-- Page 2: ITEM
local pItem = makePage("Item", 44)
local itemList = Instance.new("ScrollingFrame", pItem)
itemList.Size = UDim2.new(1, -20, 1, -30); itemList.Position = UDim2.new(0, 10, 0, 10)
itemList.BackgroundTransparency = 1; itemList.
BorderSizePixel = 0
itemList.ScrollBarThickness = 4
local itemLayout = Instance.new("UIListLayout", itemList)
itemLayout.Padding = UDim.new(0, 4)
local itemRefreshBtn = Instance.new("TextButton", pItem)
itemRefreshBtn.Size = UDim2.new(1, -20, 0, 26); itemRefreshBtn.Position = UDim2.new(0, 10, 1, -30)
itemRefreshBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
itemRefreshBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
itemRefreshBtn.Font = Enum.Font.Gotham; itemRefreshBtn.TextSize = 11
itemRefreshBtn.Text = "Refresh daftar item"
Instance.new("UICorner", itemRefreshBtn).CornerRadius = UDim.new(0, 6)

local function rebuildItemList()
for _, c in ipairs(itemList:GetChildren()) do
if c:IsA("TextButton") then c:Destroy() end
end
local ids = placeableIds()
if #ids == 0 then
local l = Instance.new("TextLabel", itemList)
l.Size = UDim2.new(1, 0, 0, 24); l.BackgroundTransparency = 1
l.Text = "(inventori kosong / belum terbaca)"; l.TextColor3 = Color3.fromRGB(150, 150, 160)
l.Font = Enum.Font.Gotham; l.TextSize = 11
return
end
for _, id in ipairs(ids) do
local b = Instance.new("TextButton", itemList)
b.Size = UDim2.new(1, -4, 0, 26)
b.BackgroundColor3 = (CFG.SelectedId == id) and Color3.fromRGB(36, 150, 90) or Color3.fromRGB(40, 40, 52)
b.Text = itemName(id) .. " [" .. id .. "]"
b.TextColor3 = Color3.fromRGB(220, 220, 230)
b.Font = Enum.Font.Gotham; b.TextSize = 11
Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
b.MouseButton1Click:Connect(function()
CFG.SelectedId = id
rebuildItemList()
end)
end
end
itemRefreshBtn.MouseButton1Click:Connect(rebuildItemList)

-- Page 3: GRID
local pGrid = makePage("Grid", 80)
local gridFrame = Instance.new("Frame", pGrid)
gridFrame.Size = UDim2.new(0, 220, 0, 220); gridFrame.Position = UDim2.new(0.5, -110, 0.5, -110)
gridFrame.BackgroundColor3 = Color3.fromRGB(20, 20, 28)
Instance.new("UICorner", gridFrame).CornerRadius = UDim.new(0, 8)
local cellSize = 40
local cells = {}
for gy = -2, 2 do
for gx = -2, 2 do
local c = Instance.new("TextButton", gridFrame)
c.Size = UDim2.new(0, cellSize-2, 0, cellSize-2)
c.Position = UDim2.new(0, 6 + (gx+2)(cellSize), 0, 6 + (gy+2)(cellSize))
c.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
c.Text = ""
Instance.new("UICorner", c).CornerRadius = UDim.new(0, 4)
local key = gx .. "," .. gy
if gx == 0 and gy == 0 then
c.BackgroundColor3 = Color3.fromRGB(36, 150, 90)
c.Text = "P"; c.TextColor3 = Color3.fromRGB(255,255,255); c.Font = Enum.Font.GothamBold
end
c.MouseButton1Click:Connect(function()
if gx == 0 and gy == 0 then return end
CFG.Offsets[key] = not CFG.Offsets[key]
c.BackgroundColor3 = CFG.Offsets[key] and Color3.fromRGB(36, 150, 90) or Color3.fromRGB(40, 40, 52)
end)
cells[key] = c
end
end
local clearGrid = Instance.new("TextButton", pGrid)
clearGrid.Size = UDim2.new(1, -20, 0, 28); clearGrid.Position = UDim2.new(0, 10, 1, -34)
clearGrid.BackgroundColor3 = Color3.fromRGB(60, 30, 30)
clearGrid.Text = "Bersihkan pilihan"
clearGrid.TextColor3 = Color3.fromRGB(255, 120, 120)
clearGrid.Font = Enum.Font.Gotham; clearGrid.TextSize = 11
Instance.new("UICorner", clearGrid).CornerRadius = UDim.new(0, 6)
clearGrid.MouseButton1Click:Connect(function()
for k, c in pairs(cells) do
CFG.Offsets[k] = nil
local gx, gy = string.match(k, "^(-?%d+),(-?%d+)$")
if not (tonumber(gx) == 0 and tonumber(gy) == 0) then
c.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
end
end
end)

-- Page 4: SETELAN
local pSet = makePage("Setelan", 116)
local speedLabel = addLabel(pSet, "Walkspeed %: " .. Misc.Speed, 10)
local speedBtn = Instance.new("TextButton", pSet)
speedBtn.Size = UDim2.new(1, -20, 0, 28); speedBtn.Position = UDim2.new(0, 10, 0, 34)
speedBtn.BackgroundColor3 = Color3.fromRGB(40, 40, 52)
speedBtn.Text = "Speed +8 (klik kanan -8)"
speedBtn.TextColor3 = Color3.fromRGB(220, 220, 230)
speedBtn.Font = Enum.Font.Gotham; speedBtn.TextSize = 11
Instance.new("UICorner", speedBtn).CornerRadius = UDim.new(0, 6)
speedBtn.MouseButton1Click:Connect(function()
Misc.Speed = math.clamp(Misc.Speed + 8, 50, 200)
speedLabel.Text = "Walkspeed %: " .. Misc.Speed
end)
speedBtn.
MouseButton2Click:Connect(function()
Misc.Speed = math.clamp(Misc.Speed - 8, 50, 200)
speedLabel.Text = "Walkspeed %: " .. Misc.Speed
end)
addToggle(pSet, "Anti AFK", 70, function() return CFG.AntiAfk end, function() CFG.AntiAfk = not CFG.AntiAfk end)
addToggle(pSet, "Mute Punch", 110, function() return CFG.MutePunch end, function() CFG.MutePunch = not CFG.MutePunch end)
addToggle(pSet, "Visual", 150, function() return CFG.Visual end, function() CFG.Visual = not CFG.Visual end)
addLabel(pSet, "Collect Mode: " .. CFG.CollectMode, 190)
addLabel(pSet, "Gem Radius: " .. CFG.GemRadius, 210)
addLabel(pSet, "PlaceMs: " .. CFG.PlaceMs .. " | BreakMs: " .. CFG.BreakMs, 230)

-- Page 5: STATISTIK
local pStat = makePage("Statistik", 152)
local statLbl = Instance.new("TextLabel", pStat)
statLbl.Size = UDim2.new(1, -20, 1, -20); statLbl.Position = UDim2.new(0, 10, 0, 10)
statLbl.BackgroundTransparency = 1
statLbl.TextColor3 = Color3.fromRGB(200, 200, 210)
statLbl.Font = Enum.Font.Code; statLbl.TextSize = 12
statLbl.TextXAlignment = Enum.TextXAlignment.Left
statLbl.TextYAlignment = Enum.TextYAlignment.Top
statLbl.Text = "Memuat..."

local T0 = os.clock()
local function updateStats()
local run = os.clock() - T0
local h = math.floor(run/3600); local m = math.floor((run%3600)/60); local s = math.floor(run%60)
statLbl.Text = string.format(
"Waktu : %02d:%02d:%02d\nPlaced: %d\nBroken: %d\nGems  : %d\nFail  : %d\nLast  : %s\n\nRefs:\n%s",
h, m, s, CFG.Placed, CFG.Broken, CFG.Collected, CFG.CollectFail, CFG.LastAction, refsText()
)
end

-- Page 6: KONEKSI
local pKonek = makePage("Koneksi", 188)
local refLbl = Instance.new("TextLabel", pKonek)
refLbl.Size = UDim2.new(1, -20, 1, -60); refLbl.Position = UDim2.new(0, 10, 0, 10)
refLbl.BackgroundTransparency = 1
refLbl.TextColor3 = Color3.fromRGB(200, 200, 210)
refLbl.Font = Enum.Font.Code; refLbl.TextSize = 11
refLbl.TextXAlignment = Enum.TextXAlignment.Left
refLbl.TextYAlignment = Enum.TextYAlignment.Top
refLbl.TextWrapped = true
refLbl.Text = "Tekan Hubungkan ke game"

local connectBtn = Instance.new("TextButton", pKonek)
connectBtn.Size = UDim2.new(1, -20, 0, 32); connectBtn.Position = UDim2.new(0, 10, 1, -40)
connectBtn.BackgroundColor3 = Color3.fromRGB(36, 150, 90)
connectBtn.Text = "Hubungkan ke game"
connectBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
connectBtn.Font = Enum.Font.GothamBold; connectBtn.TextSize = 12
Instance.new("UICorner", connectBtn).CornerRadius = UDim.new(0, 6)
connectBtn.MouseButton1Click:Connect(function()
local ok, err = findRefs()
findDropRefs()
findDropUpdate()
rebuildItemList()
refLbl.Text = refsText()
if not ok then warn("[Growblox Auto v3.1] findRefs gagal: " .. tostring(err)) end
end)

pages["Fitur"].Visible = true

task.spawn(function()
while gui.Parent do
updateStats()
task.wait(0.5)
end
end)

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

task.spawn(function()
task.wait(1)
findRefs()
findDropRefs()
findDropUpdate()
rebuildItemList()
refLbl.Text = refsText()
end)

if CFG.AntiAfk then
LocalPlayer.Idled:Connect(function()
VirtualUser:CaptureController()
VirtualUser:ClickButton2(Vector2.new())
end)
end

print("[GROWBLOX AUTO v3.1] loaded. Buka tab Koneksi -> Hubungkan ke game kalau refs TIDAK.")
