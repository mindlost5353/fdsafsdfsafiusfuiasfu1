local FILE = "fixes.json"
local db = { moves = {}, veg = {} }
local allowed = {}

local function load()
    if not fileExists(FILE) then return end
    local f = fileOpen(FILE, true)
    local t = fromJSON(fileRead(f, fileGetSize(f)))
    fileClose(f)
    if t then db = t; db.moves = db.moves or {}; db.veg = db.veg or {} end
end

local function save()
    if fileExists(FILE) then
        if fileExists(FILE .. ".bak") then fileDelete(FILE .. ".bak") end
        fileCopy(FILE, FILE .. ".bak")
        fileDelete(FILE)
    end
    local f = fileCreate(FILE)
    fileWrite(f, toJSON(db, true))
    fileClose(f)
end

local function isAdmin(p)
    if allowed[p] then return true end
    local acc = getPlayerAccount(p)
    local group = aclGetGroup("Admin")
    return acc and group and not isGuestAccount(acc)
        and isObjectInACLGroup("user." .. getAccountName(acc), group)
end

local function say(p, text) outputChatBox("[GroundFix] " .. text, p, 120, 255, 120) end

-- выдать доступ можно только из консоли сервера: gfallow Ник
addCommandHandler("gfallow", function(src, _, nick)
    if getElementType(src) ~= "console" then return end
    local p = nick and getPlayerFromName(nick)
    if p then allowed[p] = true; outputServerLog("GroundFix: доступ выдан " .. nick)
    else outputServerLog("GroundFix: игрок не найден") end
end)
addEventHandler("onPlayerQuit", root, function() allowed[source] = nil end)

local function moveServerElements(list) applyMoves(list) end

local function sync(target) triggerClientEvent(target, "gf:sync", resourceRoot, db) end

addEvent("gf:ready", true)
addEventHandler("gf:ready", resourceRoot, function() if client then sync(client) end end)

local function num(v) return type(v) == "number" and v == v and math.abs(v) < 20000 end

addEvent("gf:commit", true)
addEventHandler("gf:commit", resourceRoot, function(moves, veg)
    if not client or not isAdmin(client) then return end
    local fresh = {}
    for _, m in ipairs(moves) do
        if (m.t == "object" or m.t == "pickup" or m.t == "vehicle") and num(m.m)
            and num(m.x) and num(m.y) and num(m.z) and num(m.nx) and num(m.ny) and num(m.nz) then
            db.moves[#db.moves + 1] = m
            fresh[#fresh + 1] = m
        end
    end
    for _, v in ipairs(veg) do
        if num(v.m) and num(v.x) and num(v.y) and num(v.z) then db.veg[#db.veg + 1] = v end
    end
    moveServerElements(fresh)
    save()
    sync(root)
end)

addCommandHandler("gf", function(p, _, mode, arg)
    if not isAdmin(p) then return say(p, "Нет доступа. В консоли сервера: gfallow " .. getPlayerName(p)) end
    if mode == "undo" then
        local back = {}
        for _, m in ipairs(db.moves) do
            back[#back + 1] = { t = m.t, m = m.m, x = m.nx, y = m.ny, z = m.nz, nx = m.x, ny = m.y, nz = m.z }
        end
        db = { moves = {}, veg = {} }
        triggerClientEvent(root, "gf:undo", resourceRoot, back)
        moveServerElements(back)
        save()
        return say(p, "Все правки отменены.")
    end
    if mode ~= "here" and mode ~= "apply" and mode ~= "all" and mode ~= "stop" then
        return say(p, "/gf here — проверить вокруг, /gf apply — применить, /gf all [номер] — вся карта, /gf stop, /gf undo")
    end
    triggerClientEvent(p, "gf:run", resourceRoot, mode, tonumber(arg))
end)

-- серверные объекты, созданные заново (респавн лута), поправляем повторно
setTimer(function() moveServerElements(db.moves) end, 15000, 0)

addEventHandler("onResourceStart", resourceRoot, function()
    load()
    moveServerElements(db.moves)
end)

---------------------------------------------------------------- автозапуск без команд
local runner, origin
local stopped = false

addCommandHandler("gf", function(p, _, mode) if mode == "stop" and isAdmin(p) then stopped = true end end)

setTimer(function()
    if runner or stopped or db.finished then return end
    for _, p in ipairs(getElementsByType("player")) do
        if isAdmin(p) and getCameraTarget(p) == p and not isPedDead(p) and not getPedOccupiedVehicle(p)
            and getElementDimension(p) == 0 and getElementInterior(p) == 0 then
            runner, origin = p, { getElementPosition(p) }
            say(p, "Начинаю исправлять карту. Ничего нажимать не нужно, просто оставь игру открытой.")
            triggerClientEvent(p, "gf:run", resourceRoot, "all", db.next or 1)
            return
        end
    end
end, 30000, 0)

addEvent("gf:progress", true)
addEventHandler("gf:progress", resourceRoot, function(nextCell, last)
    if not client or not isAdmin(client) or type(nextCell) ~= "number" then return end
    db.next = nextCell
    if last then db.finished = true end
    save()
end)

addEvent("gf:finished", true)
addEventHandler("gf:finished", resourceRoot, function()
    if client == runner then runner, origin = nil, nil end
end)

-- вышел во время облёта: вернуть на место до того, как игра сохранит позицию
addEventHandler("onPlayerQuit", root, function()
    if source == runner then
        setElementPosition(source, origin[1], origin[2], origin[3])
        runner, origin = nil, nil
    end
end, true, "high+10")
