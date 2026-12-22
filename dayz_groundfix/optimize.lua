-- Лёгкий маппинг: прореживает декор, убирает объекты с крыш, ставит декор ровно на землю.
local HIDDEN = 7777 -- скрытые объекты уходят в другой dimension: не рисуются и без коллизии
local done = setmetatable({}, { __mode = "k" })

local function ignored(el, x, y)
    if isElementAttached(el) or CFG.ignoreModels[getElementModel(el)] then return true end
    if (getElementRadius(el) or 0) > CFG.maxRadius then return true end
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

-- крыша: почти со всех сторон земля заметно ниже
local function onRoof(x, y, z, self)
    for _, r in ipairs({ 12, 28 }) do
        local lower = 0
        for a = 0, 315, 45 do
            local g = groundZ(x + math.cos(math.rad(a)) * r, y + math.sin(math.rad(a)) * r, z + 1, self)
            if g and z - g > CFG.roofHeight then lower = lower + 1 end
        end
        if lower >= 6 then return true end
    end
    return false
end

local function keep(x, y)
    return (math.floor(x * 10) * 31 + math.floor(y * 10) * 17) % 100 < CFG.keepDecor
end

-- возвращает false, если коллизия ещё не прогрузилась и объект надо проверить позже
local function optimize(el, x, y, z)
    if ignored(el, x, y) then return true end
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
    if onRoof(x, y, target + base, el) then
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
    local budget = 6
    for _, el in ipairs(getElementsByType("object", root, true)) do
        if not done[el] and getElementDimension(el) == 0 then
            local x, y, z = getElementPosition(el)
            if getDistanceBetweenPoints3D(px, py, pz, x, y, z) < 90 then
                if optimize(el, x, y, z) then done[el] = true end
                budget = budget - 1
                if budget == 0 then break end
            end
        end
    end
end, 150, 0)
