local mod = { manages_status = true }
local marker_source = require('markers')
local catalog_source = require('catalog_probe')
local environment, elapsed, running, last, failed, catalog_requested
local visible, held, last_key
local input_guard = [==[
local U = CS.UnityEngine
if not U.Application.isFocused then return 'IGNORE' end
local event = U.EventSystems.EventSystem.current
local selected = event and event.currentSelectedGameObject
if selected and L_CommonUtil.isValid(selected) then
    for _, t in ipairs({typeof(U.UI.InputField), typeof(CS.TMPro.TMP_InputField)}) do
        local input = selected:GetComponent(t)
        if input and L_CommonUtil.isValid(input) and input.isFocused then return 'IGNORE' end
    end
end
return 'TOGGLE'
]==]

local function execute(ctx, source)
    local game = ctx.game
    if not environment then
        local manager = assert(game.find('Lens.Gameplay.Managers', 'LuaShitManager'))
        local player = assert(game.invoke(manager, 'get_PlayerManager', {}))
        environment = assert(game.get(player, 'luaEnv'))
    end
    local result = assert(game.invoke(environment, 'DoString',
        {'System.String', 'System.String', 'XLua.LuaTable'},
        source, '@AzurLua/kibo.eggprobe', nil))
    local iterator = assert(game.invoke(result, 'GetEnumerator', {}))
    assert(game.invoke(iterator, 'MoveNext', {}), '没有收到奇波蛋标记结果')
    local text = game.invoke(iterator, 'get_Current', {})
    assert(type(text) == 'string', '奇波蛋标记返回了非文本数据')
    return text
end

function mod.on_start(ctx)
    environment, elapsed, running, last, failed, catalog_requested = nil, 0, false, nil, false, false
    visible, held, last_key = true, false, nil
    ctx.report('ready', '等待大世界就绪')
end

function mod.on_tick(ctx, dt)
    local key = ctx.setting('toggle_hotkey_vk', 219)
    if math.type(key) ~= 'integer' or key < 8 or key > 254 or (key >= 16 and key <= 18)
        or (key >= 160 and key <= 165) or key == 91 or key == 92 then key = 219 end
    local down = ctx.key_down(key)
    local pressed = key == last_key and down and not held
    held, last_key = down, key
    if pressed and not ctx.key_down(16) and not ctx.key_down(17) and not ctx.key_down(18) and ctx.world_ready() then
        local ok, result = pcall(execute, ctx, input_guard)
        if ok and result == 'TOGGLE' then
            visible, elapsed = not visible, 0.8
            if visible then failed, catalog_requested = false, true end
        end
    end
    elapsed = elapsed + math.min(dt or 0, 1)
    if elapsed < 0.8 then return end
    elapsed = 0
    local ready = ctx.world_ready()
    if not ready then failed = false end
    local enabled = ready and visible and not failed
    if not enabled and not running then return end
    local font_size = ctx.setting('egg_font_size', 20)
    if type(font_size) ~= 'number' or font_size % 1 ~= 0 or font_size < 12 or font_size > 48 then font_size = 20 end
    if enabled then running = true end
    local ok, result = pcall(execute, ctx, 'local enabled, fontSize = ' .. tostring(enabled) .. ', ' .. font_size .. '\n' .. marker_source)
    if not ok then
        if result ~= last then ctx.log('EGG_MARKERS_ERROR ' .. tostring(result)) end
        last, failed = result, true
        ctx.report('warn', '奇波蛋标记暂停，原因见运行日志')
        return
    end
    local started = enabled and (not last or last == 'MARKERS_OFF')
    running = enabled
    if result ~= last then ctx.log(result); last = result end
    if started then ctx.report('active', '正在显示当前地图未拾取的奇波蛋') end
    if enabled and catalog_requested then
        catalog_requested = false
        local read, text = pcall(execute, ctx, catalog_source)
        ctx.write_state('egg-catalog-probe.txt', read and text or ('ERROR ' .. tostring(text)))
    elseif not enabled and not failed then
        ctx.report(ready and 'active' or 'ready', ready and '奇波蛋标记已隐藏' or '等待大世界就绪')
    end
end

function mod.on_stop(ctx)
    if running then
        assert(execute(ctx, 'local enabled = false\n' .. marker_source) == 'MARKERS_OFF')
        running = false
    end
    environment = nil
    return true
end

return mod