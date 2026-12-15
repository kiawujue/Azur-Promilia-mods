local mod = { manages_status = true }

local worldType = nil
local records = {}
local pulse_timer = 0
local always_on = false
local prev_v_down = false
local prev_f9_down = false
local first_scan_done = false
local tick_accum = 0

local VK_V   = 0x56 -- V键：点亮雷达 5 秒后自动还原原版 1225
local VK_F9  = 0x78 -- F9键：切换「安全脉冲模式」与「常驻显示模式」

local function key_of(g, obj)
  local ok, h = pcall(g.invoke, obj, 'GetHashCode', {})
  if ok and type(h) == 'number' then return h end
  return tostring(obj)
end

-- 修复原作者 select(1, pcall(...)) 拿到布尔值 true 导致每秒死循环写内存的严重 Bug
local function get_num(g, obj, field)
  local ok, val = pcall(g.get, obj, field)
  if ok and type(val) == 'number' then return val end
  return nil
end

local function range_sq(ctx)
  local meters = ctx.setting('range_m', 5000)
  if type(meters) ~= 'number' or meters < 50 then meters = 5000 end
  return meters * meters, meters
end

local function pulse_seconds(ctx)
  local sec = ctx.setting('pulse_sec', 5)
  if type(sec) ~= 'number' or sec < 1 then sec = 5 end
  return sec
end

local function restore_all(g)
  for _, r in pairs(records) do
    local cur_o = get_num(g, r.obj, 'm_MainScreenOuterDistanceSqr')
    if cur_o and cur_o ~= r.outer then
      pcall(g.set, r.obj, 'm_MainScreenOuterDistanceSqr', r.outer)
    end
    local cur_h = get_num(g, r.obj, 'm_MainScreenHudDistanceSqr')
    if cur_h and cur_h > 1e10 then
      pcall(g.set, r.obj, 'm_MainScreenHudDistanceSqr', r.hud)
    end
  end
end

function mod.on_start(ctx)
  worldType = nil
  records = {}
  pulse_timer = 0
  always_on = ctx.setting('always_on', false) == true
  prev_v_down = false
  prev_f9_down = false
  first_scan_done = false
  tick_accum = 0
end

function mod.on_tick(ctx, dt)
  if not ctx.world_ready() then
    first_scan_done = false
    return
  end

  local step = math.min(math.max(dt or 0, 0), 0.5)

  -- 检测按键（V键触发脉冲扫描，F9切换模式）
  local v_down = false
  local f9_down = false
  if ctx.key_down then
    local ok1, r1 = pcall(ctx.key_down, VK_V)
    if ok1 and r1 then v_down = true end
    local ok2, r2 = pcall(ctx.key_down, VK_F9)
    if ok2 and r2 then f9_down = true end
  end

  if v_down and not prev_v_down then
    pulse_timer = pulse_seconds(ctx)
  end
  prev_v_down = v_down

  if f9_down and not prev_f9_down then
    always_on = not always_on
    if not always_on then
      pulse_timer = 0
    end
  end
  prev_f9_down = f9_down

  -- 首次进图/切图落地时，自动开启一次 3 秒脉冲扫描，随后自动还原
  if not first_scan_done then
    first_scan_done = true
    if not always_on then
      pulse_timer = 3.0
    end
  end

  if pulse_timer > 0 then
    pulse_timer = math.max(0, pulse_timer - step)
  end

  tick_accum = tick_accum + step
  if tick_accum < 0.25 then return end
  tick_accum = 0

  local g = ctx.game
  worldType = worldType or g.find('Lens.Gameplay.Modules.Azur', 'AzurWorld')
  if not worldType then return end

  local ok, m = pcall(g.invoke, worldType, 'get_SpecialMonsterHudManager', {})
  if not ok or not m then return end

  local sq, meters = range_sq(ctx)
  local k = key_of(g, m)
  local rec = records[k]
  if not rec then
    local o = get_num(g, m, 'm_MainScreenOuterDistanceSqr')
    local h = get_num(g, m, 'm_MainScreenHudDistanceSqr')
    if not o or o > 1e10 or o == sq then o = 1225 end
    if not h or h > 1e10 then h = 100 end
    rec = { obj = m, outer = o, hud = h }
    records[k] = rec
  end

  local should_expand = always_on or (pulse_timer > 0)
  local target_o = should_expand and sq or rec.outer

  local cur_o = get_num(g, m, 'm_MainScreenOuterDistanceSqr')
  local cur_h = get_num(g, m, 'm_MainScreenHudDistanceSqr')

  -- 仅在当前内存值与目标值真正不一致时才执行 1 次写入，平时 0 内存写入！
  if cur_o ~= target_o then
    pcall(g.set, m, 'm_MainScreenOuterDistanceSqr', target_o)
  end
  if cur_h and cur_h > 1e10 then
    pcall(g.set, m, 'm_MainScreenHudDistanceSqr', rec.hud)
  end

  if always_on then
    ctx.report('active', '常驻模式：特殊奇波范围 ' .. meters .. 'm (按F9切回安全脉冲)')
  elseif pulse_timer > 0 then
    ctx.report('active', string.format('雷达扫描中 (%.1fs 后自动恢复原版1225)', pulse_timer))
  else
    ctx.report('active', '安全待机：内存已恢复原版1225 (按V键扫描' .. pulse_seconds(ctx) .. '秒 / 按F9常驻)')
  end
end

function mod.on_stop(ctx)
  restore_all(ctx.game)
  records = {}
  pulse_timer = 0
  first_scan_done = false
  return true
end

return mod
