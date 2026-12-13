local CELL_W, CELL_H <const> = 1024, 256
local CELLS <const> = 8
local PREVIEW <const> = CELLS + 1
local MPP <const> = 0.0017
local IDLE_MS <const> = 30000
local FADE_M <const> = 1.5
local TXD, TEX <const> = 'whip_scenes_txd', 'scenes'
local URL <const> = ('nui://%s/html/scene/index.html?w=%d&h=%d&cells=%d'):format(GetCurrentResourceName(), CELL_W, CELL_H, PREVIEW)

Scenes = {}

local list = {}
local cells = {}
local cellText = {}
local shown = {}
local dui, ready, failed = nil, false, false
local lastUsed = 0
local drawing = false
local preview = nil
local editing = nil
local previewText = false
local previewLook = { color = SCENE_WHITE, bg = 'dark', font = 'clean', style = 0, align = 'center' }
local previewScale = 1.0
local hidden = false

local function send(cell, text, look)
    cellText[cell] = text and { text, look } or nil
    if dui and ready then
        SendDuiMessage(dui, json.encode(text and { cell = cell - 1, text = text, color = look.color, bg = look.bg,
            font = look.font, style = look.style, align = look.align }
            or { cell = cell - 1, clear = true }))
    end
end

local function release()
    if not dui then return end
    local handle = dui
    dui, ready = nil, false
    pcall(DestroyDui, handle)
    for i = 1, PREVIEW do cells[i], cellText[i] = nil, nil end
    for _, s in pairs(list) do s.cell = nil end
end

local function ensure()
    lastUsed = GetGameTimer()
    if dui then return ready end
    if failed then return false end
    local ok, handle = pcall(CreateDui, URL, CELL_W, CELL_H * PREVIEW)
    if not ok or not handle then
        failed = true
        print(('[whip_scenes] the game refused the scene browser: %s'):format(tostring(handle)))
        return false
    end
    dui, ready = handle, false
    CreateRuntimeTextureFromDuiHandle(CreateRuntimeTxd(TXD), TEX, GetDuiHandle(handle))
    CreateThread(function()
        local till = GetGameTimer() + 10000
        while dui == handle and not IsDuiAvailable(handle) and GetGameTimer() < till do Wait(50) end
        Wait(150)
        if dui ~= handle then return end
        ready = true
        for i = 1, PREVIEW do
            local held = cellText[i]
            if held then send(i, held[1], held[2]) end
        end
    end)
    return false
end

local function cameraForward()
    local rot = GetFinalRenderedCamRot(2)
    local p, h = math.rad(rot.x), math.rad(rot.z)
    local c = math.cos(p)
    return -math.sin(h) * c, math.cos(h) * c, math.sin(p)
end
Scenes.cameraForward = cameraForward

local function quad(cell, pos, alpha, flat, bb, scale)
    if hidden then return end
    local size = (Config.Size or 1.0) * scale
    local w, h = CELL_W * MPP * size, CELL_H * MPP * size
    local rx, ry, rz, ux, uy, uz
    if flat then
        rx, ry, rz = SceneRight(flat)
        ux, uy, uz = flat.ux, flat.uy, flat.uz
    else
        rx, ry, rz, ux, uy, uz = bb[1], bb[2], bb[3], bb[4], bb[5], bb[6]
    end
    WorldQuad.draw(TXD, TEX, pos.x, pos.y, pos.z, rx, ry, rz, ux, uy, uz, w, h,
        0.0, (cell - 1) / PREVIEW, 1.0, cell / PREVIEW, alpha, 255, 255, 255)
end

local function visible(cam, pos, ignore)
    local d = pos - cam
    local len = #d
    if len < 0.3 then return true end
    local to = pos - d / len * 0.2
    local probe = StartExpensiveSynchronousShapeTestLosProbe(cam.x, cam.y, cam.z, to.x, to.y, to.z, 19, ignore, 7)
    local _, hit = GetShapeTestResult(probe)
    return hit ~= 1
end

local function claim(id)
    for i = 1, CELLS do
        if not cells[i] then cells[i] = id; return i end
    end
    for i = 1, CELLS do
        if not shown[cells[i]] then
            local old = list[cells[i]]
            if old then old.cell = nil end
            cells[i] = id
            return i
        end
    end
end

local function drawLoop()
    drawing = true
    local bb = {}
    while next(shown) or preview do
        local range = Config.DrawDistance or 10.0
        local cam = GetFinalRenderedCamCoord()
        bb[1], bb[2], bb[3], bb[4], bb[5], bb[6] = WorldQuad.billboardBasis(cameraForward())
        for id in pairs(shown) do
            local s = list[id]
            if s and s.cell and id ~= editing then
                local target = s.seen and 255 or 0
                local fade = range - #(s.pos - cam)
                if fade < FADE_M then target = math.floor(target * math.max(0, fade) / FADE_M) end
                s.alpha = s.alpha + (target - s.alpha) * 0.2
                if s.alpha >= 1 and ready then quad(s.cell, s.pos, math.floor(s.alpha), s.flat or false, bb, s.scale) end
            end
        end
        if preview and preview.pos and ready then quad(PREVIEW, preview.pos, 235, preview.flat or false, bb, previewScale) end
        Wait(0)
    end
    drawing = false
end

local function startDrawing()
    if not drawing then
        drawing = true
        CreateThread(drawLoop)
    end
end

CreateThread(function()
    while true do
        local sleep = 1500
        if next(list) then
            local range = Config.DrawDistance or 10.0
            local cam = GetFinalRenderedCamCoord()
            local ped = PlayerPedId()
            local veh = GetVehiclePedIsIn(ped, false)
            local ignore = veh ~= 0 and veh or ped
            local near = {}
            for id, s in pairs(list) do
                local d = #(s.pos - cam)
                if d <= range then near[#near + 1] = { id = id, d = d } end
                if d <= range + 20.0 then sleep = 250 end
            end
            table.sort(near, function(a, b) return a.d < b.d end)
            local now = {}
            for i = 1, math.min(#near, CELLS) do now[near[i].id] = true end
            shown = now
            for id in pairs(now) do
                local s = list[id]
                s.seen = visible(cam, s.pos, ignore)
                if s.seen and not s.cell then
                    ensure()
                    s.cell = claim(id)
                    s.alpha = 0
                    if s.cell then send(s.cell, s.text, s.look) end
                end
            end
            if next(now) then
                lastUsed = GetGameTimer()
                startDrawing()
            end
        else
            shown = {}
        end
        if dui and not preview and not next(shown) and GetGameTimer() - lastUsed > IDLE_MS then release() end
        Wait(sleep)
    end
end)

local function add(s)
    if type(s) ~= 'table' or type(s.id) ~= 'number' or type(s.text) ~= 'string' then return end
    local x, y, z = tonumber(s.x), tonumber(s.y), tonumber(s.z)
    if not x or not y or not z then return end
    local flat = nil
    if tonumber(s.nx) and tonumber(s.ux) then
        flat = { nx = s.nx, ny = s.ny, nz = s.nz, ux = s.ux, uy = s.uy, uz = s.uz }
    end
    list[s.id] = { id = s.id, pos = vector3(x, y, z), text = s.text, flat = flat, alpha = 0, scale = SCENE_SIZE_SCALE[s.size] or 1.0,
        look = { color = SceneColor(s.color) or SCENE_WHITE, bg = SceneBackground(s.bg),
            font = SCENE_FONT_OK[s.font] and s.font or 'clean', style = SceneStyle(s.style), align = SceneAlign(s.align) } }
end

local function update(s)
    local old = type(s) == 'table' and list[s.id]
    if not old then return add(s) end
    add(s)
    local new = list[s.id]
    new.cell, new.alpha, new.seen = old.cell, old.alpha, old.seen
    if new.cell then send(new.cell, new.text, new.look) end
end

local function gone(id)
    local s = list[id]
    if not s then return end
    list[id] = nil
    shown[id] = nil
    if s.cell and cells[s.cell] == id then
        cells[s.cell] = nil
        send(s.cell, false)
    end
end

local function replace(all)
    for id in pairs(list) do gone(id) end
    if type(all) ~= 'table' then return end
    for _, s in ipairs(all) do add(s) end
end

RegisterNetEvent('whip_scenes:add', update)
RegisterNetEvent('whip_scenes:gone', gone)
RegisterNetEvent('whip_scenes:update', update)
RegisterNetEvent('whip_scenes:all', replace)

local function sync()
    replace(Whip.core:Callback('whip_scenes:list'))
end

AddEventHandler('whip_core:player:loaded', function()
    CreateThread(sync)
end)

AddEventHandler('whip_core:player:logout', function()
    for id in pairs(list) do gone(id) end
end)

CreateThread(function()
    if Whip.core:IsPlayerLoaded() then sync() end
end)

AddEventHandler('whip_core:ui:cleanScreen', function(state)
    hidden = type(state) == 'table' and state.on and state.world and true or false
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then release() end
end)

function Scenes.aimed()
    local cam = GetFinalRenderedCamCoord()
    local fx, fy, fz = cameraForward()
    local fwd = vector3(fx, fy, fz)
    local me = GetEntityCoords(PlayerPedId())
    local range = Config.DrawDistance or 10.0
    local best, bestScore = nil, nil
    for id, s in pairs(list) do
        local d = s.pos - cam
        local along = d.x * fwd.x + d.y * fwd.y + d.z * fwd.z
        if along > 0 and along <= range then
            local off = #(d - fwd * along)
            if off <= 1.0 and (not bestScore or off < bestScore) then best, bestScore = id, off end
        end
    end
    if best then return best end
    for id, s in pairs(list) do
        local d = #(s.pos - me)
        if d <= 2.5 and (not bestScore or d < bestScore) then best, bestScore = id, d end
    end
    return best
end

function Scenes.startPreview()
    preview = { pos = nil }
    ensure()
    startDrawing()
end

function Scenes.previewText(text)
    previewText = type(text) == 'string' and text ~= '' and text or false
    send(PREVIEW, previewText, previewLook)
end

function Scenes.previewLook(color, bg, font, style, align)
    previewLook = { color = SceneColor(color) or SCENE_WHITE, bg = SceneBackground(bg),
        font = SCENE_FONT_OK[font] and font or 'clean', style = SceneStyle(style), align = SceneAlign(align) }
    if previewText then send(PREVIEW, previewText, previewLook) end
end

function Scenes.previewSize(size)
    previewScale = SCENE_SIZE_SCALE[size] or 1.0
end

function Scenes.previewAt(pos, flat)
    if preview then
        preview.pos, preview.flat = pos, flat
        lastUsed = GetGameTimer()
    end
end

function Scenes.editStart(id)
    local s = list[id]
    if not s then return nil end
    editing = id
    Scenes.startPreview()
    Scenes.previewAt(s.pos, s.flat or false)
    return s
end

function Scenes.stopPreview()
    editing = nil
    preview = nil
    previewText = false
    send(PREVIEW, false)
end
