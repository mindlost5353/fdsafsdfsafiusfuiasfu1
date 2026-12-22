local moves, veg, removed = {}, {}, {}
local preview, busy, job = nil, false, nil
local TYPES = { "object", "pickup", "vehicle" }

local function say(text) outputChatBox("[GroundFix] " .. text, 120, 255, 120) end

---------------------------------------------------------------- применение правок
local function applyLocal(list) applyMoves(list, isElementLocal) end

addEvent("gf:sync", true)
addEventHandler("gf:sync", resourceRoot, function(db)
    moves, veg = db.moves or {}, db.veg or {}
    for _, v in ipairs(veg) do
        local key = v.m .. ":" .. math.floor(v.x) .. ":" .. math.floor(v.y)
        if not removed[key] then
            removeWorldModel(v.m, 0.5, v.x, v.y, v.z)
            removed[key] = v
        end
    end
    applyLocal(moves)
end)

addEvent("gf:undo", true)
addEventHandler("gf:undo", resourceRoot, function(back)
    moves = {}
    applyLocal(back)
    for _, v in pairs(removed) do restoreWorldModel(v.m, 0.5, v.x, v.y, v.z) end
    removed, veg = {}, {}
end)

setTimer(function() applyLocal(moves) end, 3000, 0)
addEventHandler("onClientResourceStart", resourceRoot, function()
    triggerServerEvent("gf:ready", resourceRoot)
end)

---------------------------------------------------------------- проверка объектов
local function isIgnored(el)
    if CFG.ignoreModels[getElementModel(el)] then return true end
    if isElementAttached(el) then return true end
    local px, py = getElementPosition(el)
    for _, b in ipairs(CFG.protected) do
        if (px - b[1])^2 + (py - b[2])^2 < CFG.protectRadius^2 then return true end
    end
    if getElementType(el) == "vehicle" then
        -- только замороженные пустые (декорации), машины игроков не трогаем
        if not isElementFrozen(el) or next(getVehicleOccupants(el) or {}) then return true end
    end
    if getElementType(el) ~= "pickup" and (getElementRadius(el) or 0) > CFG.maxRadius then return true end
    for _, name in ipairs(CFG.ignoreResources) do
        local res = getResourceFromName(name)
        local resRoot = res and getResourceRootElement(res)
        local p = el
        while resRoot and p do
            if p == resRoot then return true end
            p = getElementParent(p)
        end
    end
    return false
end

-- расстояние от центра до нижней точки с учётом поворота
local function bottomOffset(el)
    if getElementType(el) == "pickup" then return -0.5 end
    local x1, y1, z1, x2, y2, z2 = getElementBoundingBox(el)
    local m = getElementMatrix(el)
    if not x1 or not m then return -(getElementDistanceFromCentreOfMassToBaseOfModel(el) or 0) end
    local low = math.huge
    for _, x in ipairs({ x1, x2 }) do
        for _, y in ipairs({ y1, y2 }) do
            for _, z in ipairs({ z1, z2 }) do
                low = math.min(low, x * m[1][3] + y * m[2][3] + z * m[3][3])
            end
        end
    end
    return low
end

-- первая опора под точкой; ещё не проверенные объекты опорой не считаются
local function support(x, y, from, to, self, pending)
    for _ = 1, 8 do
        local hit, _, _, hz, el = processLineOfSight(x, y, from, x, y, to,
            true, false, false, true, false, false, false, false, self)
        if not hit then return nil end
        if not (el and pending[el]) then return hz end
        from = hz - 0.05
        if from <= to then return nil end
    end
end

local function blocked(x, y, z, dx, dy, self)
    return not isLineOfSightClear(x, y, z, x + dx, y + dy, z,
        true, false, false, true, false, false, false, self)
end

local function insideWall(x, y, z, self)
    return (blocked(x, y, z, 0.35, 0, self) and blocked(x, y, z, -0.35, 0, self))
        or (blocked(x, y, z, 0, 0.35, self) and blocked(x, y, z, 0, -0.35, self))
end

local function freeSpot(x, y, z, self)
    for r = 0.5, 2.5, 0.5 do
        for a = 0, 315, 45 do
            local nx, ny = x + math.cos(math.rad(a)) * r, y + math.sin(math.rad(a)) * r
            if isLineOfSightClear(x, y, z + 0.5, nx, ny, z + 0.5, true, false, false, false, false, false, false, self)
                and not insideWall(nx, ny, z + 0.3, self) then
                return nx, ny
            end
        end
    end
end

local function checkElements(cx, cy, half, done)
    local list, pending = {}, {}
    for _, t in ipairs(TYPES) do
        for _, el in ipairs(getElementsByType(t, root, true)) do
            local x, y, z = getElementPosition(el)
            local key = t .. ":" .. getElementModel(el) .. ":" .. math.floor(x * 2) .. ":" .. math.floor(y * 2) .. ":" .. math.floor(z * 2)
            if math.abs(x - cx) <= half and math.abs(y - cy) <= half and getElementInterior(el) == 0
                and getElementDimension(el) == 0 and not done[key] and not isIgnored(el) then
                local off = bottomOffset(el)
                list[#list + 1] = { el = el, t = t, x = x, y = y, z = z, off = off, key = key }
                pending[el] = true
            end
        end
    end
    table.sort(list, function(a, b) return a.z + a.off < b.z + b.off end) -- снизу вверх

    local result, walls = {}, {}
    for _, e in ipairs(list) do
        local bottom = e.z + e.off
        local below = support(e.x, e.y, bottom + 1, bottom - 60, e.el, pending)
        local ground = below
        if not below or bottom - below > 8 then
            -- возможно, объект закопан под землёй
            ground = support(e.x, e.y, bottom + 6, bottom + 1, e.el, pending) or below
        end
        local nx, ny, nz = e.x, e.y, e.z
        if ground and math.abs(bottom - ground) > CFG.tolerance then nz = ground - e.off + 0.02 end
        local small = e.t == "pickup" or (getElementRadius(e.el) or 0) < 1
        local probe = nz + e.off + 0.3
        if insideWall(e.x, e.y, probe, e.el) then
            local fx, fy
            if small then fx, fy = freeSpot(e.x, e.y, nz + e.off, e.el) end
            if fx then
                nx, ny = fx, fy
                local g = support(fx, fy, probe + 0.7, probe - 10, e.el, pending)
                if g then nz = g - e.off + 0.02 end
            else
                walls[#walls + 1] = string.format("модель %d: %.1f, %.1f, %.1f", getElementModel(e.el), e.x, e.y, e.z)
            end
        end
        done[e.key] = true
        if nx ~= e.x or ny ~= e.y or nz ~= e.z then
            result[#result + 1] = { t = e.t, m = getElementModel(e.el), x = e.x, y = e.y, z = e.z, nx = nx, ny = ny, nz = nz }
            -- ставим сразу, чтобы служить опорой для объектов выше
            setElementPosition(e.el, nx, ny, nz)
        end
        pending[e.el] = nil
    end
    return result, walls
end

---------------------------------------------------------------- деревья и кусты на дороге
local PATTERNS = { "tree", "bush", "veg_", "palm", "cedar", "pine", "cact", "shrub", "fern", "agave" }
local cache = {}
local function isPlant(id)
    if cache[id] == nil then
        local name = (engineGetModelNameFromID(id) or ""):lower()
        local plant = id >= 615 and id <= 904
        for _, p in ipairs(PATTERNS) do
            if name:find(p, 1, true) then plant = true end
        end
        if name:find("rock", 1, true) or name:find("boulder", 1, true) then plant = false end
        cache[id] = plant
    end
    return cache[id]
end

local function onRoad(x, y, z)
    for _, d in ipairs({ { 0, 0 }, { 1.2, 0 }, { -1.2, 0 }, { 0, 1.2 }, { 0, -1.2 } }) do
        local hit, _, _, _, _, _, _, _, material = processLineOfSight(x + d[1], y + d[2], z + 4, x + d[1], y + d[2], z - 4,
            true, false, false, false, false, false, false, false, nil, false)
        if hit and CFG.roadMaterials[material] then return true end
    end
    return false
end

local function scanPlants(x, y, found, seen)
    local hit, _, _, _, _, _, _, _, _, _, _, id, mx, my, mz = processLineOfSight(x, y, 600, x, y, -20,
        true, false, false, true, false, false, false, false, nil, true)
    if not hit or not id or not mx or not isPlant(id) then return end
    local key = id .. ":" .. math.floor(mx) .. ":" .. math.floor(my)
    if seen[key] or removed[key] then return end
    seen[key] = true
    if onRoad(mx, my, mz) then found[#found + 1] = { m = id, x = mx, y = my, z = mz } end
end

---------------------------------------------------------------- проход по ячейке / карте
local function processCell(cx, cy, half, done)
    local moved, walls = checkElements(cx, cy, half, done)
    local plants, seen, count = {}, {}, 0
    for x = cx - half, cx + half, CFG.vegStep do
        for y = cy - half, cy + half, CFG.vegStep do
            scanPlants(x, y, plants, seen)
            count = count + 1
            if count % 400 == 0 then coroutine.yield(50) end
        end
    end
    return moved, plants, walls
end

local function report(moved, plants, walls)
    say(("Объектов/лута к исправлению: %d, растений на дороге: %d, в стенах (вручную): %d"):format(#moved, #plants, #walls))
    for i, w in ipairs(walls) do
        outputConsole("[GroundFix] в стене: " .. w)
        if i <= 3 then say("в стене: " .. w) end
    end
end

local function step()
    if not job or coroutine.status(job) == "dead" then job, busy = nil, false return end
    local ok, wait = coroutine.resume(job)
    if not ok then say("Ошибка: " .. tostring(wait)); job, busy = nil, false; setElementFrozen(localPlayer, false); setCameraTarget(localPlayer) return end
    if coroutine.status(job) == "dead" then job, busy = nil, false return end
    setTimer(step, wait or 50, 1)
end

local function start(fn)
    busy, job = true, coroutine.create(fn)
    step()
end

local stopRequested = false

addEvent("gf:run", true)
addEventHandler("gf:run", resourceRoot, function(mode, first)
    if mode == "stop" then stopRequested = true; return say("Останавливаю после текущей ячейки.") end
    if busy then return say("Уже работаю.") end
    if mode == "apply" then
        if not preview then return say("Сначала /gf here") end
        triggerServerEvent("gf:commit", resourceRoot, preview.moved, preview.plants)
        preview = nil
        return say("Применено и сохранено.")
    end
    if preview then -- отменяем неприменённый предпросмотр
        for _, m in ipairs(preview.moved) do
            for _, el in ipairs(getElementsByType(m.t, root, true)) do
                local x, y, z = getElementPosition(el)
                if getElementModel(el) == m.m and getDistanceBetweenPoints3D(x, y, z, m.nx, m.ny, m.nz) < 0.05 then
                    setElementPosition(el, m.x, m.y, m.z)
                end
            end
        end
        preview = nil
    end
    if mode == "here" then
        start(function()
            local x, y = getElementPosition(localPlayer)
            local moved, plants, walls = processCell(x, y, CFG.cell / 2, {})
            preview = { moved = moved, plants = plants }
            report(moved, plants, walls)
            say("Это предпросмотр. /gf apply — сохранить.")
        end)
        return
    end
    stopRequested = false
    start(function()
        local ox, oy, oz = getElementPosition(localPlayer)
        local cells, done = {}, {}
        for x = -3000 + CFG.cell / 2, 3000, CFG.cell do
            for y = -3000 + CFG.cell / 2, 3000, CFG.cell do cells[#cells + 1] = { x, y } end
        end
        setElementFrozen(localPlayer, true)
        for i = first or 1, #cells do
            if stopRequested then break end
            local cx, cy = cells[i][1], cells[i][2]
            setElementPosition(localPlayer, cx, cy, 400)
            setCameraMatrix(cx, cy, 250, cx, cy + 1, 0)
            coroutine.yield(CFG.loadWait)
            local moved, plants, walls = processCell(cx, cy, CFG.cell / 2, done)
            if #moved > 0 or #plants > 0 then
                triggerServerEvent("gf:commit", resourceRoot, moved, plants)
            end
            for _, w in ipairs(walls) do outputConsole("[GroundFix] в стене: " .. w) end
            triggerServerEvent("gf:progress", resourceRoot, i + 1, i >= #cells)
            say(("Ячейка %d/%d: исправлено %d, растений %d, в стенах %d"):format(i, #cells, #moved, #plants, #walls))
        end
        setElementPosition(localPlayer, ox, oy, oz + 1)
        setElementFrozen(localPlayer, false)
        setCameraTarget(localPlayer)
        triggerServerEvent("gf:finished", resourceRoot)
        say(stopRequested and "Остановлено." or "Готово, вся карта пройдена.")
    end)
end)

-- во время облёта персонаж неуязвим
addEventHandler("onClientPlayerDamage", localPlayer, function() if busy then cancelEvent() end end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    if busy then setElementFrozen(localPlayer, false); setCameraTarget(localPlayer) end
end)
