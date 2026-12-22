-- Лёгкий маппинг: прореживает декор, убирает объекты с крыш, ставит декор ровно на землю.
local HIDDEN = 7777 -- скрытые объекты уходят в другой dimension: не рисуются и без коллизии
local done = setmetatable({}, { __mode = "k" })

local function ignored(el, x, y)
    if isElementAttached(el) or CFG.ignoreModels[getElementModel(el)] then return true end
    for _, b in ipairs(CFG.protected) do
        if (x - b[1])^2 + (y - b[2])^2 < CFG.protectRadius^2 then return true end
    end
    for _, name in ipairs(CFG.ignoreResources) do
        local res = getResourceFromName(name)
        local top, p = res and getResourceRootElement(res), el
        while top and p do
            if p == top then return true end
            p = getElementParent(p)
        end
    end
    return false
end

local function groundZ(x, y, z, self)
    local hit, _, _, hz = processLineOfSight(x, y, z, x, y, z - 80,
        true, false, false, false, false, false, false, false, self)
    return hit and hz
end

-- крыша: идём от объекта в 16 сторон и ищем резкий обрыв (край здания).
-- Склон холма понижается плавно и крышей не считается.
local STEP, RANGE = 3, 90
local roofCache = {}
local function onRoof(x, y, z, self)
    local key = math.floor(x / 8) .. ":" .. math.floor(y / 8) .. ":" .. math.floor(z / 2)
    if roofCache[key] ~= nil then return roofCache[key] end
    local edges = 0
    for i = 0, 15 do
        local a = math.rad(i * 22.5)
        local prev = z
        for r = STEP, RANGE, STEP do
            local g = groundZ(x + math.cos(a) * r, y + math.sin(a) * r, prev + 6, self)
            if not g then break end
            if prev - g > CFG.roofHeight and z - g > CFG.roofHeight then
                edges = edges + 1
                break
            end
            prev = g
        end
    end
    local roof = edges >= 9
    roofCache[key] = roof
    return roof
end

-- здание из добавленного маппинга: крупное и высокое
local function isBuilding(el)
    local x1, y1, z1, x2, y2, z2 = getElementBoundingBox(el)
    if not x1 then return false end
    local w, l, h = x2 - x1, y2 - y1, z2 - z1
    return h > 4 and math.max(w, l) > 8 and math.min(w, l) > 5
end

local function keep(x, y)
    return (math.floor(x * 10) * 31 + math.floor(y * 10) * 17) % 100 < CFG.keepDecor
end

-- возвращает false, если коллизия ещё не прогрузилась и объект надо проверить позже
local function optimize(el, x, y, z)
    if ignored(el, x, y) then return true end
    if getElementType(el) == "vehicle" then
        -- только замороженные пустые декорации, и только с крыш
        if not isElementFrozen(el) or next(getVehicleOccupants(el) or {}) then return true end
        local g = groundZ(x, y, z + 0.5, el)
        if not g then return false end
        if onRoof(x, y, g + 1, el) then setElementDimension(el, HIDDEN) end
        return true
    end
    if isBuilding(el) then
        setElementDimension(el, HIDDEN)
        return true
    end
    local decor = CFG.decor[getElementModel(el)]
    if decor and not keep(x, y) then
        setElementDimension(el, HIDDEN)
        return true
    end
    local base = getElementDistanceFromCentreOfMassToBaseOfModel(el)
    if not base then return false end
    local bottom = z - base
    local floor = groundZ(x, y, bottom + 0.3, el) -- опора под основанием
    local target
    if floor and math.abs(bottom - floor) <= CFG.tolerance then
        target = floor -- стоит нормально (в том числе внутри здания)
    else
        -- земля выше основания = объект зарыт
        local up = groundZ(x, y, z + 2.5, el)
        if up and up > bottom + CFG.tolerance then target = up else target = floor end
    end
    if not target then return false end -- коллизия ещё не прогрузилась
    if onRoof(x, y, target, el) then
        setElementDimension(el, HIDDEN)
        return true
    end
    if decor then
        local rx, ry, rz = getElementRotation(el)
        local function tilt(a) a = a % 360; return math.min(a, 360 - a) end
        local t = math.max(tilt(rx), tilt(ry))
        if t > 2 and t < 45 then setElementRotation(el, 0, 0, rz) end
    end
    local diff = target - bottom
    -- декор выравниваем всегда; остальное поднимаем, только если зарыто заметно
    if (decor and math.abs(diff) > CFG.tolerance) or (not decor and diff > math.max(0.4, base * 0.6)) then
        setElementPosition(el, x, y, target + base)
    end
    return true
end

-- понемногу за раз и только рядом: нагрузка на слабый ПК минимальна
setTimer(function()
    if getElementInterior(localPlayer) ~= 0 or getElementDimension(localPlayer) ~= 0 then return end
    local px, py, pz = getCameraMatrix()
    local budget = 4
    for _, kind in ipairs({ "object", "vehicle" }) do
        for _, el in ipairs(getElementsByType(kind, root, true)) do
            if budget == 0 then return end
            if not done[el] and getElementDimension(el) == 0 then
                local x, y, z = getElementPosition(el)
                if getDistanceBetweenPoints3D(px, py, pz, x, y, z) < 150 then
                    if optimize(el, x, y, z) then done[el] = true end
                    budget = budget - 1
                end
            end
        end
    end
end, 150, 0)

addEventHandler("onClientResourceStart", resourceRoot, function()
    outputDebugString("[GroundFix] v3 запущен")
end)

-- здания и лишний декор скрываем сразу по всей карте: коллизия для этого не нужна
local function hideEarly()
    for _, el in ipairs(getElementsByType("object")) do
        if not done[el] and getElementDimension(el) == 0 then
            local x, y = getElementPosition(el)
            local extra = CFG.decor[getElementModel(el)] and not keep(x, y)
            -- у далёкого объекта размеры могут быть ещё неизвестны, тогда проверим вблизи
            if (extra or isBuilding(el)) and not ignored(el, x, y) then
                setElementDimension(el, HIDDEN)
            end
        end
    end
end
addEventHandler("onClientResourceStart", resourceRoot, function()
    hideEarly()
    setTimer(hideEarly, 3000, 0)
end)
