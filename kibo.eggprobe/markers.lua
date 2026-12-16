return [==[
local U, S = CS.UnityEngine, CS.System
local World = CS.Lens.Gameplay.Modules.Azur.AzurWorld
local key = '__AZURLUA_EGGPROBE_MARKERS'
local state = rawget(_G, key)

if state and state.nameMapVersion ~= 2 then
    state.dispose()
    state = nil
end

if not enabled then
    if state then state.dispose() end
    return 'MARKERS_OFF'
end

if not state then
    local flags = S.Enum.Parse(typeof(S.Reflection.BindingFlags), 'Public, NonPublic, Instance, Static, DeclaredOnly')
    local allFlags = S.Enum.Parse(typeof(S.Reflection.BindingFlags), 'Public, NonPublic, Instance, Static, FlattenHierarchy')
    local sceneField = assert(typeof(World):GetField('<service>k__BackingField', flags))
    local mapType = assert(typeof(World).Assembly:GetType('Azur.Gameplay.World.Service.Map.MapService'))
    local egg = S.Enum.Parse(typeof(CS.Lens.Gameplay.Modules.Azur.EWorldObjectType), 'KiboEgg')
    local tables = CS.Azur.Gameplay.Table
    local elementNames = {['火'] = true, ['水'] = true, ['冰'] = true, ['风'] = true, ['木'] = true,
        ['地'] = true, ['雷'] = true, ['光'] = true, ['暗'] = true}
    local unknownEggName = '未识别蛋种'
    local function shortEggName(name)
        name = name:gsub(':%s*%-?%d+%s*$', ''):gsub('%s+$', '')
        local element = name:match('^普通奇波蛋·%s*(.+)$')
        if element and elementNames[element] then return element .. '蛋' end
        if name == '普通的恩赞奇波蛋' or name == '普通奇波蛋' then return '普通蛋' end
        if name ~= '' then return name end
    end
    local function eggName(spawner)
        local item = spawner.resourceId
        if item == 550001 or item == 550018 then return '普通蛋' end
        if item == 550002 or item == 550019 then return '稀有普通蛋' end
        local pet = tables.TDPetEggTable.GetDataByWorldItemId(item)
        if not pet or pet.id <= 0 or pet.worldItemId ~= item then return nil end
        if pet.name ~= nil then return shortEggName(tostring(pet.name)) end
    end
    local function getService()
        local scene = sceneField:GetValue(not sceneField.IsStatic and World.Instance or nil)
        if not scene then return nil end
        if not S.Object.ReferenceEquals(state.scene, scene) then
            state.scene, state.service = scene, nil
            local props = scene:GetType():GetProperties(allFlags)
            for i = 0, props.Length - 1 do
                local p = props[i]
                if mapType:IsAssignableFrom(p.PropertyType) then
                    local ok, value = pcall(function() return p:GetValue(scene, nil) end)
                    if ok and value then state.service = value; break end
                end
            end
            if not state.service then
                local fields = scene:GetType():GetFields(allFlags)
                for i = 0, fields.Length - 1 do
                    local f = fields[i]
                    if mapType:IsAssignableFrom(f.FieldType) then
                        local target = scene
                        if f.IsStatic then target = nil end
                        state.service = f:GetValue(target)
                        if state.service then break end
                    end
                end
            end
        end
        return state.service
    end
    local font = U.Font.CreateDynamicFontFromOSFont('Microsoft YaHei', 20)
    assert(font and L_CommonUtil.isValid(font), 'Microsoft YaHei font unavailable')
    state = {labels = {}, points = {}, font = font, visible = 0, remaining = 0, collected = 0, unknown = 0, total = 0, nameMapVersion = 2}
    local pendingColor, unknownColor = U.Color(1, 0.88, 0.46, 1), U.Color(0.9, 0.9, 0.9, 1)
    local eggColors = {
        ['普通蛋'] = U.Color(1, 1, 1, 1),
        ['稀有普通蛋'] = U.Color(0.2, 0.55, 1, 1),
        ['未识别蛋种'] = U.Color(0, 0, 0, 1),
    }
    local elementEggNames = {['火蛋'] = true, ['水蛋'] = true, ['冰蛋'] = true, ['风蛋'] = true,
        ['木蛋'] = true, ['地蛋'] = true, ['雷蛋'] = true, ['光蛋'] = true, ['暗蛋'] = true}
    local function eggColor(name)
        if name == '稀有普通蛋' then return eggColors[name] end
        if name == '未识别蛋种' then return eggColors[name] end
        if name == '普通蛋' then return eggColors[name] end
        if elementEggNames[name] then return U.Color(0.2, 0.85, 0.3, 1) end
        if name then return U.Color(1, 0.2, 0.2, 1) end
        return eggColors['普通蛋']
    end
    local function alive(object) return object and L_CommonUtil.isValid(object) end
    local function label(i)
        if alive(state.labels[i]) then return state.labels[i] end
        local go = U.GameObject('AzurLua Egg Marker')
        local text = go:AddComponent(typeof(U.UI.Text))
        text.transform:SetParent(state.root.transform, false)
        text.font = font
        text.alignment = U.TextAnchor.MiddleCenter
        text.color = U.Color(1, 0.88, 0.46, 1)
        text.raycastTarget = false
        local outline = go:AddComponent(typeof(U.UI.Outline))
        outline.effectColor = U.Color(0, 0, 0, 0.85)
        outline.effectDistance = U.Vector2(1, -1)
        local rect = text.rectTransform
        rect.anchorMin = U.Vector2(0, 0)
        rect.anchorMax = U.Vector2(0, 0)
        state.labels[i] = text
        return text
    end
    function state.refresh()
        local service = getService()
        local points, remaining, collected, unknown, named = {}, 0, 0, 0, 0
        local ids = service and service:GetDynamicObjects()
        local shortNames = {}
        local spawners = {}
        if ids then
            for i = 0, ids.Count - 1 do
                local id = ids[i]
                local cfg = service:GetDynamicData(id)
                if cfg and cfg.worldMapId == id and cfg.spawnerId > 0 then
                    local spawnerId = cfg.spawnerId
                    if spawners[spawnerId] == nil then
                        local spawner = tables.TDWorldSpawnerTable.GetData(spawnerId)
                        local isEgg = spawner ~= nil and S.Object.Equals(spawner:GetObjectType(), egg)
                        if isEgg then
                            local ok, name = pcall(eggName, spawner)
                            spawners[spawnerId] = {name = ok and name or nil}
                        else
                            spawners[spawnerId] = false
                        end
                    end
                    if spawners[spawnerId] then
                        local svr = service:GetServerData(id)
                        local status = 'unknown'
                        if svr and svr.objectId == id then
                            if svr.complete then status = 'done' elseif svr.active then status = 'pending' end
                        end
                        if status == 'done' then collected = collected + 1
                        elseif status == 'pending' then remaining = remaining + 1
                        else unknown = unknown + 1 end
                        local name = spawners[spawnerId].name
                        if name then named = named + 1 end
                        if status ~= 'done' then
                            points[#points + 1] = {pos = cfg.pos, status = status, name = name}
                            shortNames[name or unknownEggName] = true
                        end
                    end
                end
            end
        end
        state.points = points
        local names = {}
        for name in pairs(shortNames) do names[#names + 1] = name end
        table.sort(names)
        state.shortNames = table.concat(names, ',')
        state.named = named
        state.remaining, state.collected, state.unknown, state.total = remaining, collected, unknown, ids and ids.Count or 0
    end
    local function draw()
        local camera = U.Camera.main
        local page = C_UIMgr.GetPage('pageMainCity')
        local visible = 0
        local fontSize = state.fontSize
        local mapPage = C_UIMgr.GetPage('pageBigMap')
        local mapOpen = mapPage and mapPage.bOpen and alive(mapPage.gameObject) and mapPage.gameObject.activeInHierarchy
        if not mapOpen and alive(camera) and page and page.bOpen and alive(page.gameObject) and page.gameObject.activeInHierarchy then
            local origin = camera.transform.position
            local size = state.root:GetComponent(typeof(U.RectTransform)).rect.size
            local width, height = U.Screen.width, U.Screen.height
            for _, point in ipairs(state.points) do
                local position, status = point.pos, point.status
                local color = point.name and eggColor(point.name) or unknownColor
                local p = camera:WorldToScreenPoint(position)
                if p.z > 0 and p.x >= 0 and p.x <= width and p.y >= 0 and p.y <= height then
                    visible = visible + 1
                    local text = label(visible)
                    local rect = text.rectTransform
                    if text.fontSize ~= fontSize then text.fontSize = fontSize end
                    local prefix = point.name or unknownEggName
                    if status == 'unknown' then prefix = '状态未知 · ' .. prefix end
                    local caption = string.format('%s · %.0fm', prefix, U.Vector3.Distance(origin, position))
                    if text.text ~= caption or text.color ~= color then text.text = caption; text.color = color end
                    local w, h = math.min(text.preferredWidth + 8, size.x), fontSize * 1.6
                    rect.sizeDelta = U.Vector2(w, h)
                    rect.anchoredPosition = U.Vector2(math.max(w / 2, math.min(size.x - w / 2, p.x * size.x / width)),
                        math.max(h / 2, math.min(size.y - h / 2, p.y * size.y / height + h / 2)))
                    if not text.gameObject.activeSelf then text.gameObject:SetActive(true) end
                end
            end
        end
        for i = visible + 1, #state.labels do
            local go = state.labels[i].gameObject
            if go.activeSelf then go:SetActive(false) end
        end
        state.visible = visible
    end
    local function beforeRender()
        if state.error or state.stopped then return end
        local ok, err = pcall(draw)
        if not ok then
            state.error = tostring(err)
            if alive(state.root) then state.root:SetActive(false) end
        end
    end
    function state.dispose()
        state.stopped = true
        if state.attached then U.Canvas.preWillRenderCanvases('-', beforeRender) end
        if alive(state.root) then
            state.root:SetActive(false)
            U.Object.Destroy(state.root)
        end
        if alive(state.font) then U.Object.Destroy(state.font) end
        rawset(_G, key, nil)
    end
    local ok, err = pcall(function()
        state.root = U.GameObject('AzurLua Egg Markers')
        local canvas = state.root:AddComponent(typeof(U.Canvas))
        canvas.renderMode = U.RenderMode.ScreenSpaceOverlay
        canvas.sortingOrder = 100
        U.Canvas.preWillRenderCanvases('+', beforeRender)
        state.attached = true
        rawset(_G, key, state)
    end)
    if not ok then state.dispose(); error(err) end
end

assert(not state.error, state.error)
state.fontSize = fontSize
state.refresh()
return string.format('MARKERS_ON points=%d eligible=%d visible=%d font=%d named=%d pending=%d collected=%d unknown=%d dynamic=%d names=%s',
    #state.points + state.collected, #state.points, state.visible, state.fontSize, state.named, state.remaining, state.collected, state.unknown, state.total, state.shortNames)
]==]