return [==[
local S = CS.System
local World = CS.Lens.Gameplay.Modules.Azur.AzurWorld
local T = CS.Azur.Gameplay.Table
local flags = S.Enum.Parse(typeof(S.Reflection.BindingFlags), 'Public, NonPublic, Instance, Static, DeclaredOnly')
local allFlags = S.Enum.Parse(typeof(S.Reflection.BindingFlags), 'Public, NonPublic, Instance, Static, FlattenHierarchy')
local mapType = assert(typeof(World).Assembly:GetType('Azur.Gameplay.World.Service.Map.MapService'))
local sceneField = assert(typeof(World):GetField('<service>k__BackingField', flags))
local scene = sceneField:GetValue(not sceneField.IsStatic and World.Instance or nil)
assert(scene, '当前世界地图服务不可用')
local service
local sceneType = scene:GetType()
local props, fields = sceneType:GetProperties(allFlags), sceneType:GetFields(allFlags)
for i = 0, props.Length - 1 do
    local p = props[i]
    if mapType:IsAssignableFrom(p.PropertyType) then
        local getter = p:GetGetMethod(true)
        local ok, value = pcall(function() return p:GetValue(not getter.IsStatic and scene or nil, nil) end)
        if ok and value then service = value; break end
    end
end
if not service then
    for i = 0, fields.Length - 1 do
        local f = fields[i]
        if mapType:IsAssignableFrom(f.FieldType) then
            service = f:GetValue(not f.IsStatic and scene or nil)
            if service then break end
        end
    end
end
assert(service, '当前世界地图服务不可用')

local function readInt(object, name)
    local ok, value = pcall(function() return object[name] end)
    if ok and value ~= nil then return tonumber(value) end
    local method = object:GetType():GetMethod('get_' .. name, allFlags)
    if method then
        ok, value = pcall(function() return method:Invoke(object, nil) end)
        if ok and value ~= nil then return tonumber(value) end
    end
end
local function findWorldId(object, depth)
    if not object or depth > 5 then return nil end
    local id = readInt(object, 'worldId') or readInt(object, 'WorldId')
        or readInt(object, 'mapId') or readInt(object, 'MapId')
        or readInt(object, 'sceneId') or readInt(object, 'SceneId')
    if id and id > 0 then return id end
    local t = object:GetType()
    local members = t:GetProperties(allFlags)
    for i = 0, members.Length - 1 do
        local p = members[i]
        local n = p.Name:lower()
        if n:find('world', 1, true) or n:find('map', 1, true) or n:find('scene', 1, true) or n == 'id' then
            local getter = p:GetGetMethod(true)
            if getter and getter.GetParameters().Length == 0 then
                local ok, value = pcall(function() return p:GetValue(object, nil) end)
                if ok and value and value:GetType().IsClass then
                    id = findWorldId(value, depth + 1)
                    if id then return id end
                end
            end
        end
    end
    return nil
end

local egg = S.Enum.Parse(typeof(CS.Lens.Gameplay.Modules.Azur.EWorldObjectType), 'KiboEgg')
local namesByItem = {[550001] = '普通蛋', [550018] = '普通蛋', [550002] = '稀有普通蛋', [550019] = '稀有普通蛋'}
local elements = {['火'] = true, ['水'] = true, ['冰'] = true, ['风'] = true, ['木'] = true,
    ['地'] = true, ['雷'] = true, ['光'] = true, ['暗'] = true}
local function eggName(item)
    if namesByItem[item] then return namesByItem[item] end
    local pet = T.TDPetEggTable.GetDataByWorldItemId(item)
    if not pet or pet.id <= 0 or pet.worldItemId ~= item or pet.name == nil then return '未识别蛋种' end
    local name = tostring(pet.name):gsub(':%s*%-?%d+%s*$', ''):gsub('%s+$', '')
    local element = name:match('^普通奇波蛋·%s*(.+)$')
    if element and elements[element] then return element .. '蛋' end
    if name == '普通的恩赞奇波蛋' or name == '普通奇波蛋' then return '普通蛋' end
    return name ~= '' and name or '未识别蛋种'
end
local currentWorldId = findWorldId(scene, 0)
local rows = {'奇波蛋清单', '当前世界ID=' .. tostring(currentWorldId or '未知')}
local records, spawners = {}, {}
local ids = service:GetDynamicObjects()
if ids then
    for i = 0, ids.Count - 1 do
        local id = ids[i]
        local cfg = service:GetDynamicData(id)
        if cfg and cfg.worldMapId == id and cfg.spawnerId > 0 then
            currentWorldId = currentWorldId or cfg.mapId
            local spawnerId = cfg.spawnerId
            if spawners[spawnerId] == nil then
                local spawner = T.TDWorldSpawnerTable.GetData(spawnerId)
                spawners[spawnerId] = spawner ~= nil and S.Object.Equals(spawner:GetObjectType(), egg) and spawner or false
            end
            local spawner = spawners[spawnerId]
            if spawner then
                local item = spawner.resourceId
                local name = eggName(item)
                local svr = service:GetServerData(id)
                local status = '状态未知'
                if svr and svr.objectId == id then
                    if svr.complete then status = '已拾取' elseif svr.active then status = '未拾取' end
                end
                local key = name .. '\t' .. status .. '\t' .. item
                local row = records[key]
                if not row then
                    row = {name = name, status = status, item = item, count = 0, ids = {}}
                    records[key] = row
                end
                row.count = row.count + 1
                row.ids[#row.ids + 1] = id
            end
        end
    end
end
rows[2] = '当前世界ID=' .. tostring(currentWorldId or '未知')
local sorted = {}
for _, row in pairs(records) do sorted[#sorted + 1] = row end
table.sort(sorted, function(a, b)
    if a.name ~= b.name then return a.name < b.name end
    if a.status ~= b.status then return a.status < b.status end
    return a.item < b.item
end)
for _, row in ipairs(sorted) do
    table.sort(row.ids)
    local idsText = {}
    for _, id in ipairs(row.ids) do idsText[#idsText + 1] = tostring(id) end
    rows[#rows + 1] = string.format('蛋种=%s 物品ID=%d 状态=%s 数量=%d 世界地图蛋ID=%s',
        row.name, row.item, row.status, row.count, table.concat(idsText, ','))
end
rows[#rows + 1] = '总计=' .. tostring(ids and ids.Count or 0) .. '条动态对象中的奇波蛋=' .. tostring((function()
    local count = 0
    for _, row in ipairs(sorted) do count = count + row.count end
    return count
end)())
return table.concat(rows, '\n')
]==]