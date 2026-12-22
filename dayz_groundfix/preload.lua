local DIST = 170      -- дальность прорисовки маппинга, м
local MEMORY_MB = 256 -- память стримера (стандартно намного меньше)

local seen, queue, head = {}, {}, 1

local function collect()
    for _, el in ipairs(getElementsByType("object")) do -- все объекты, не только рядом
        local m = getElementModel(el)
        if not seen[m] and getElementDimension(el) == 0 then -- скрытое не грузим
            seen[m] = true
            queue[#queue + 1] = m
        end
    end
end

addEventHandler("onClientResourceStart", resourceRoot, function()
    if engineStreamingSetMemorySize then engineStreamingSetMemorySize(MEMORY_MB * 1024 * 1024) end
    collect()
    setTimer(collect, 5000, 0)
    -- по несколько моделей за раз, чтобы не было фриза при входе
    setTimer(function()
        for _ = 1, 4 do
            local m = queue[head]
            if not m then return end
            head = head + 1
            engineSetModelLODDistance(m, DIST)
            if engineStreamingRequestModel then engineStreamingRequestModel(m, true, false) end -- держим в памяти
        end
    end, 100, 0)
end)

addEventHandler("onClientResourceStop", resourceRoot, function()
    if engineStreamingRestoreMemorySize then engineStreamingRestoreMemorySize() end
    for m in pairs(seen) do engineResetModelLODDistance(m) end
end)
