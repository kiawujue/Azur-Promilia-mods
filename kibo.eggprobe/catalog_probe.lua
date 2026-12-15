return [==[
local S, U = CS.System, CS.UnityEngine
local World = CS.Lens.Gameplay.Modules.Azur.AzurWorld
local T = CS.Azur.Gameplay.Table
local flags = S.Enum.Parse(typeof(S.Reflection.BindingFlags), 'Public, NonPublic, Instance, Static, DeclaredOnly')
local assembly = typeof(World).Assembly
local rows = {'EGG CATALOG PROBE 0.1.31'}
local function add(text) rows[#rows + 1] = text end
local function get(fn)
    local ok, value = pcall(fn)
    return ok and tostring(value) or ('unavailable: ' .. tostring(value))
end
local mgr = assert(World.WorldMapMgr)
local types = assembly:GetTypes()
local mapRows = 0
for i = 0, types.Length - 1 do
    local t = types[i]
    local n = t.Name:lower()
    if n:find('map', 1, true) and (n:find('page', 1, true) or n:find('coord', 1, true)
        or n:find('kiboegg', 1, true) or n:find('maputil', 1, true) or n:find('mapview', 1, true)
        or n == 'mapbuilderdata' or n == 'mapnodebase' or n == 'mapnode' or n == 'mapdata' or n == 'mapstore') then
        add('MAP UI TYPE ' .. tostring(t.FullName))
        local detail = n ~= 'pagebigmap'
        if detail then
            add('MAP BASE ' .. tostring(t.BaseType))
            local fields = t:GetFields(flags)
            for j = 0, fields.Length - 1 do add('MAP FIELD ' .. tostring(fields[j])) end
        end
        local methods = t:GetMethods(flags)
        for j = 0, methods.Length - 1 do
            local m = methods[j]
            if detail or (not m.IsSpecialName and m.Name:lower():match('world')) then add('MAP UI METHOD ' .. tostring(m)) end
        end
        mapRows = mapRows + 1
        if mapRows >= 100 then break end
    end
end
add('MAP PAGE ' .. get(function()
    local page = C_UIMgr.GetPage('pageBigMap')
    if not page then return 'not instantiated' end
    return tostring(page:GetType()) .. ' open=' .. tostring(page.bOpen)
end))
local mapType = assert(assembly:GetType('Azur.Gameplay.World.Service.Map.MapService'))
local allFlags = S.Enum.Parse(typeof(S.Reflection.BindingFlags), 'Public, NonPublic, Instance, Static, FlattenHierarchy')
local service
for _, target in ipairs({typeof(World), mapType}) do
    local properties = target:GetProperties(allFlags)
    for i = 0, properties.Length - 1 do
        local p = properties[i]
        local getter = p:GetGetMethod(true)
        if mapType:IsAssignableFrom(p.PropertyType) and getter and getter.IsStatic then
            service = service or p:GetValue(nil)
        end
    end
    local fields = target:GetFields(allFlags)
    for i = 0, fields.Length - 1 do
        local f = fields[i]
        if f.IsStatic and mapType:IsAssignableFrom(f.FieldType) then service = service or f:GetValue(nil) end
    end
end
if not service then
    local worldInstance = World.Instance
    local field = assert(typeof(World):GetField('<service>k__BackingField', flags))
    local scene = field:GetValue(not field.IsStatic and worldInstance or nil)
    if scene then
        local sceneType = scene:GetType()
        local props, fields = sceneType:GetProperties(allFlags), sceneType:GetFields(allFlags)
        for i = 0, props.Length - 1 do
            local p = props[i]
            if mapType:IsAssignableFrom(p.PropertyType) and not service then
                local read = p:GetGetMethod(true)
                local ok, value = pcall(function() return p:GetValue(not read.IsStatic and scene or nil, nil) end)
                if ok then service = value else add('SCENE GETTER ' .. p.Name .. ' ' .. tostring(value)) end
            end
        end
        for i = 0, fields.Length - 1 do
            local f = fields[i]
            if mapType:IsAssignableFrom(f.FieldType) then service = service or f:GetValue(scene) end
        end
        if not service then
            local methods = sceneType:GetMethods(allFlags)
            for i = 0, methods.Length - 1 do
                local method = methods[i]
                if method.Name:lower():find('map', 1, true) or method.Name:lower():find('service', 1, true) then
                    add('SCENE ACCESS ' .. tostring(method:ToString()))
                end
            end
        end
    end
end
if service then
    for _, id in ipairs({550018, 550019}) do
        add('SPAWNER ' .. id .. ' ' .. get(function()
            local spawner = T.TDWorldSpawnerTable.GetData(id)
            return string.format('resource=%d interact=%s', spawner.resourceId, tostring(spawner.interactParams))
        end))
        add('WORLD ITEM ' .. id .. ' ' .. get(function()
            local spawner = T.TDWorldSpawnerTable.GetData(id)
            local item = T.TDWorldItemTable.GetData(spawner.resourceId)
            return string.format('model=%s template=%d overwrite=%d', tostring(item:GetResourcePath()), item.templateId, item.overwriteId)
        end))
    end
    add('EGG TABLE ' .. get(function()
        local entries = T.TDPetEggTable.GetAllData()
        local names = {'count=' .. entries.Count}
        local start = U.Time.realtimeSinceStartupAsDouble
        for i = 0, entries.Count - 1 do
            if U.Time.realtimeSinceStartupAsDouble - start > 0.035 then names[#names + 1] = 'partial'; break end
            local pet = entries[i]
            local name = tostring(pet.name)
            if name:find('丰壤', 1, true) or pet.worldItemId == 550018 or pet.worldItemId == 550019 then
                names[#names + 1] = string.format('id=%d worldItem=%d unit=%d rare=%d name=%s', pet.id, pet.worldItemId, pet.unitId, pet.rare, name)
            end
        end
        return table.concat(names, '\nEGG TABLE ')
    end))
    local egg = S.Enum.Parse(typeof(CS.Lens.Gameplay.Modules.Azur.EWorldObjectType), 'KiboEgg')
    local ids = service:GetObjectsIdByType(egg)
    add('MAP INDEX egg count=' .. (ids and ids.Count or 0))
    local seen = {}
    for _, id in ipairs({10000221, 10000246, 10000235, 10000230}) do seen[id] = 'known' end
    if ids then for i = 0, ids.Count - 1 do seen[ids[i]] = 'index' end end
    local dynamic = service:GetDynamicObjects()
    local spawners, matched, checked = {}, 0, 0
    local start = U.Time.realtimeSinceStartupAsDouble
    if dynamic then
        for i = 0, dynamic.Count - 1 do
            if U.Time.realtimeSinceStartupAsDouble - start > 0.05 then break end
            local id = dynamic[i]
            local cfg = service:GetDynamicData(id)
            checked = checked + 1
            if cfg and cfg.worldMapId == id and cfg.spawnerId > 0 then
                local spawnerId = cfg.spawnerId
                if spawners[spawnerId] == nil then
                    local spawner = T.TDWorldSpawnerTable.GetData(spawnerId)
                    spawners[spawnerId] = spawner ~= nil and S.Object.Equals(spawner:GetObjectType(), egg)
                end
                if spawners[spawnerId] then matched = matched + 1; seen[id] = 'dynamic' end
            end
        end
    end
    add(string.format('DYNAMIC INDEX matched=%d checked=%d total=%d', matched, checked, dynamic and dynamic.Count or 0))
    local sorted = {}
    for id in pairs(seen) do sorted[#sorted + 1] = id end
    table.sort(sorted)
    for _, id in ipairs(sorted) do
        add('MAP POINT ' .. id .. ' ' .. get(function()
            local cfg = service:GetDynamicData(id)
            local svr = service:GetServerData(id)
            local result = 'source=' .. seen[id] .. ' state=' .. tostring(service:GetObjectCompleteState(id))
            if cfg and cfg.worldMapId == id then
                local p = cfg.pos
                result = result .. string.format(' cfg=(%.3f,%.3f,%.3f) map=%d spawner=%d refreshPos=%d', p.x, p.y, p.z, cfg.mapId, cfg.spawnerId, cfg.dynamicRefreshPosId)
                result = result .. ' species=' .. get(function()
                    local spawner = T.TDWorldSpawnerTable.GetData(cfg.spawnerId)
                    local item = spawner.resourceId
                    local pet = T.TDPetEggTable.GetDataByWorldItemId(item)
                    if not pet or pet.id <= 0 or pet.worldItemId ~= item then return 'unmatched item=' .. item end
                    return string.format('eggId=%d item=%d rare=%d name=%s', pet.id, item, pet.rare, tostring(pet.name))
                end)
            else
                local row = T.TDWorldmapTable.GetDataNullable(101, id)
                if row and row.id == id then
                    local p = row.Position
                    result = result .. string.format(' static=(%.3f,%.3f,%.3f) spawner=%d', p.x, p.y, p.z, row.spawnerId)
                end
            end
            if svr and svr.objectId == id then
                result = result .. ' complete=' .. tostring(svr.complete) .. ' active=' .. tostring(svr.active)
                    .. ' last=' .. tostring(svr.lastInteractTime) .. ' next=' .. tostring(svr.nextRefreshTime)
                if svr.hasBornPositionSet then
                    local p = svr.bornPosition
                    result = result .. string.format(' serverBorn=(%.3f,%.3f,%.3f) map=%d', p.x, p.y, p.z, svr.mapId)
                end
            end
            return result
        end))
    end
else
    add('MAP SERVICE static instance not found')
    for _, target in ipairs({typeof(World), mapType, mapType.BaseType}) do
        local members = target:GetMembers(allFlags)
        for i = 0, members.Length - 1 do
            local member = members[i]
            local name = member.Name:lower()
            if name:find('service', 1, true) or name:find('instance', 1, true) or name == 'map' then
                add('ACCESS ' .. target.Name .. ' ' .. tostring(member:ToString()))
            end
        end
    end
end
for _, id in ipairs({10000221, 10000246, 10000235, 10000230}) do
    local static = get(function()
        local row = T.TDWorldmapTable.GetDataNullable(101, id)
        if not row then return 'missing' end
        return 'id=' .. row.id .. ' spawner=' .. row.spawnerId
    end)
    local live = get(function()
        local unit = mgr:GetWorldMapUnit(id)
        if not unit then return 'missing' end
        local pos = unit:GetCurrentPos()
        return string.format('spawner=%d dynamic=%s logic=%s view=%s pos=(%.3f,%.3f,%.3f)',
            unit.SpawnerId, tostring(unit.Dynamic), tostring(unit.LogicActive), tostring(unit.ViewActive), pos.x, pos.y, pos.z)
    end)
    add(string.format('POINT %d STATIC %s LIVE %s', id, static, live))
end
local presence = assembly:GetType('Azur.Gameplay.World.Service.Map.ESvrObjPresenceState')
if presence then
    local names = S.Enum.GetNames(presence)
    for i = 0, names.Length - 1 do add('PRESENCE ' .. names[i]) end
end
local function describeCatchPetInfo()
    add('SCAN CATCH PET INFO')
    local infoType
    local loaded = S.AppDomain.CurrentDomain:GetAssemblies()
    for i = 0, loaded.Length - 1 do
        local ok, found = pcall(function() return loaded[i]:GetType('Protocal.Cs.CatchPetInfo', false) end)
        if ok and found then infoType = found; break end
    end
    if not infoType then
        for i = 0, loaded.Length - 1 do
            local ok, types = pcall(function() return loaded[i]:GetTypes() end)
            if ok then
                for j = 0, types.Length - 1 do
                    local candidate = types[j]
                    if tostring(candidate.FullName):lower():find('catchpet', 1, true) then
                        add('SCAN TYPE CANDIDATE ' .. tostring(candidate.FullName))
                    end
                end
            end
        end
        add('SCAN TYPE missing'); return
    end
    add('SCAN TYPE ' .. tostring(infoType))
    local props = infoType:GetProperties(allFlags)
    for i = 0, props.Length - 1 do add('SCAN PROPERTY ' .. tostring(props[i])) end
    local fields = infoType:GetFields(allFlags)
    for i = 0, fields.Length - 1 do add('SCAN FIELD ' .. tostring(fields[i])) end
    local scanMgr
    local world = World.Instance
    if world then
        local ok, value = pcall(function() return world:get_ScanMgr() end)
        if ok then scanMgr = value end
    end
    if not scanMgr then add('SCAN MANAGER missing'); return end
    local cacheField = scanMgr:GetType():GetField('m_m_tempScanMonsterNews', flags)
    if not cacheField then add('SCAN CACHE FIELD missing'); return end
    local cache = cacheField:GetValue(scanMgr)
    add('SCAN CACHE count=' .. tostring(cache and cache.Count or 0))
    if cache and cache.Count > 0 then
        local it = cache:GetEnumerator()
        while it:MoveNext() do
            local pair = it.Current
            local value = pair.Value
            add('SCAN CACHE KEY ' .. tostring(pair.Key) .. ' VALUE ' .. tostring(value))
            if value then
                local valueType = value:GetType()
                local valueProps = valueType:GetProperties(allFlags)
                for i = 0, valueProps.Length - 1 do
                    local prop = valueProps[i]
                    local getter = prop:GetGetMethod(true)
                    if getter and getter.GetParameters().Length == 0 then
                        local ok, result = pcall(function() return prop:GetValue(value, nil) end)
                        if ok then add('SCAN VALUE ' .. prop.Name .. '=' .. tostring(result)) end
                    end
                end
                local valueFields = valueType:GetFields(allFlags)
                for i = 0, valueFields.Length - 1 do
                    local field = valueFields[i]
                    local ok, result = pcall(function() return field:GetValue(value) end)
                    if ok then add('SCAN VALUE ' .. field.Name .. '=' .. tostring(result)) end
                end
            end
        end
    end
end
describeCatchPetInfo()
if service then return table.concat(rows, '\n') end
local types = assembly:GetTypes()
for i = 0, types.Length - 1 do
    local t = types[i]
    local name = t.Name:lower()
    if name:find('kiboegg', 1, true) or name:find('petegg', 1, true)
        or name:find('objectserverdata', 1, true) or name:find('kiboarea', 1, true)
        or (name:find('map', 1, true) and (name:find('service', 1, true) or name:find('statecache', 1, true))) then
        add('TYPE ' .. tostring(t.FullName))
        local fields = t:GetFields(flags)
        for j = 0, math.min(fields.Length - 1, 23) do add('  FIELD ' .. tostring(fields[j]:ToString())) end
        local methods = t:GetMethods(flags)
        for j = 0, methods.Length - 1 do
            local method = methods[j]
            local m = method.Name:lower()
            if not method.IsSpecialName and (m:find('get', 1, true) or m:find('egg', 1, true)
                or m:find('pick', 1, true) or m:find('refresh', 1, true) or m:find('presence', 1, true)) then
                add('  METHOD ' .. tostring(method:ToString()))
            end
        end
    end
    if #rows >= 350 then add('TYPE OUTPUT CAPPED'); break end
end
return table.concat(rows, '\n')
]==]