local BLOCK <const> = 'place'
local SETTLE_MS <const> = 200
local K <const> = { click = 24, enter = 191, tab = 37, back = 194, esc = 200, escAlt = 322, shift = 21 }
local REASON_MAX <const> = 120

local open = false
local step = 'edit'
local text = ''
local busy = false
local hit = nil
local aiming = nil
local mode = 'face'
local color = SCENE_WHITE
local bg = 'dark'
local font = 'clean'
local size = 'medium'
local style = 0
local align = 'center'
local minutes = 0
local gen = 0
local stepAt = 0
local editing = nil
local kept = nil
local own = {}
local picked = nil
local purpose = 'edit'
local reporting = nil

local function aim()
    local cam = GetFinalRenderedCamCoord()
    local fx, fy, fz = Scenes.cameraForward()
    local ped = PlayerPedId()
    local me = GetEntityCoords(ped)
    local reach = Config.Reach or 6.0
    local to = cam + vector3(fx, fy, fz) * (#(me - cam) + reach)
    local veh = GetVehiclePedIsIn(ped, false)
    local probe = StartExpensiveSynchronousShapeTestLosProbe(cam.x, cam.y, cam.z, to.x, to.y, to.z, 19,
        veh ~= 0 and veh or ped, 7)
    local _, didHit, at, normal = GetShapeTestResult(probe)
    if didHit ~= 1 then return nil end
    local heading = GetFinalRenderedCamRot(2).z % 360.0
    local flat = mode == 'flat' and SceneSurface(normal.x, normal.y, normal.z, heading) or false
    if mode == 'flat' and not flat then return nil end
    local pos = flat and at + normal * 0.015 or at + normal * 0.12 + vector3(0.0, 0.0, 0.05)
    if #(pos - me) > reach then return nil end
    return { pos = pos, nx = normal.x, ny = normal.y, nz = normal.z, heading = heading, flat = flat }
end

local function toEdit()
    step, stepAt = 'edit', GetGameTimer()
    Whip.core:UnblockControls(BLOCK)
    Whip.core:SetScreenOpen(true, 'whip_scenes', { keepHud = true })
    SetNuiFocus(true, true)
    SendNUIMessage({ t = 'step', step = 'edit' })
end

local function toPlace()
    step, stepAt = 'place', GetGameTimer()
    SetNuiFocus(false, false)
    Whip.core:SetScreenOpen(false, 'whip_scenes')
    Whip.core:BlockControls(BLOCK, { groups = { 'combat' }, controls = { K.enter, K.back, K.shift, 199, K.esc, K.escAlt }, mode = true })
    SendNUIMessage({ t = 'step', step = 'place' })
end

local function pickable(id)
    if not id then return false end
    if purpose == 'edit' then return own[id] == true end
    return own[id] ~= true
end

local function toPick(why)
    busy = true
    CreateThread(function()
        local ids = Whip.core:Callback('whip_scenes:mineHere')
        busy = false
        if not open or step ~= 'edit' or editing or reporting then return end
        own = {}
        for _, id in ipairs(type(ids) == 'table' and ids or {}) do own[id] = true end
        if why == 'edit' and not next(own) then
            Whip.core:Notify('You have no scene up here', 'error')
            return
        end
        purpose = why
        toPlace()
        step, picked = 'pick', nil
        Scenes.previewAt(false, false)
        SendNUIMessage({ t = 'step', step = 'pick', purpose = purpose })
        SendNUIMessage({ t = 'pick', ok = false })
    end)
end

local function close()
    if not open then return end
    open, busy, hit = false, false, nil
    gen = gen + 1
    local mine = gen
    Whip.core:BlockControls(BLOCK, { controls = { 199, K.esc, K.escAlt } })
    SetTimeout(400, function()
        if gen == mine and not open then Whip.core:UnblockControls(BLOCK) end
    end)
    SendNUIMessage({ t = 'close' })
    SetNuiFocus(false, false)
    Whip.core:SetScreenOpen(false, 'whip_scenes')
    Scenes.stopPreview()
    if kept then
        color, bg, font, size, minutes, style = kept.color, kept.bg, kept.font, kept.size, kept.minutes, kept.style
        align = kept.align
    end
    editing, kept, reporting = nil, nil, nil
end

local function save()
    if busy or not open or not editing then return end
    if text == '' then
        Whip.core:Notify('Write the scene first', 'error')
        return
    end
    busy = true
    local id = editing
    CreateThread(function()
        local ok, why = Whip.core:Callback('whip_scenes:edit', id, text, Config.Colors and color or SCENE_WHITE, bg, font, size, minutes, style, align)
        busy = false
        if ok == true then
            close()
            Whip.core:Notify('Scene changed', 'success')
        else
            Whip.core:Notify(type(why) == 'string' and why ~= '' and why or 'The scene was not changed', 'error')
        end
    end)
end

local function place()
    if busy or not open or step ~= 'place' then return end
    if text == '' then
        Whip.core:Notify('Write the scene first', 'error')
        return
    end
    if not hit then
        Whip.core:Notify('Look at a spot near you', 'error')
        return
    end
    busy = true
    local at = hit
    CreateThread(function()
        local p = at.pos
        local ok, why = Whip.core:Callback('whip_scenes:place', text, p.x, p.y, p.z, mode, at.nx, at.ny, at.nz, at.heading,
            Config.Colors and color or SCENE_WHITE, bg, font, size, minutes, style, align)
        busy = false
        if ok == true then
            close()
            Whip.core:Notify('Scene placed', 'success')
        else
            Whip.core:Notify(type(why) == 'string' and why ~= '' and why or 'The scene was not placed', 'error')
        end
    end)
end

local function sendReport()
    if busy or not open or not reporting then return end
    if text == '' then
        Whip.core:Notify('Say what is wrong with it', 'error')
        return
    end
    busy = true
    local id, reason = reporting, text
    CreateThread(function()
        local ok, why = Whip.core:Callback('whip_scenes:report', id, reason)
        busy = false
        if ok == true then
            close()
            Whip.core:Notify('Report sent to the staff', 'success')
        else
            Whip.core:Notify(type(why) == 'string' and why ~= '' and why or 'The report was not sent', 'error')
        end
    end)
end

local function setMode(m)
    if m ~= 'face' and m ~= 'flat' then return end
    mode = m
    SendNUIMessage({ t = 'mode', mode = mode })
end

local pick

local function keys()
    if GetGameTimer() - stepAt < SETTLE_MS then return end
    if step == 'pick' then
        if IsDisabledControlJustPressed(0, K.esc) or IsDisabledControlJustPressed(0, K.escAlt)
            or IsDisabledControlJustPressed(0, K.back) or IsDisabledControlJustReleased(0, K.shift) then
            return toEdit()
        end
        if IsDisabledControlJustPressed(0, K.click) or IsDisabledControlJustPressed(0, K.enter) then pick() end
        return
    end
    if IsDisabledControlJustPressed(0, K.esc) or IsDisabledControlJustPressed(0, K.escAlt) then return close() end
    if IsDisabledControlJustPressed(0, K.back) or IsDisabledControlJustReleased(0, K.shift) then return toEdit() end
    if editing then
        if IsDisabledControlJustPressed(0, K.enter) then save() end
        return
    end
    if IsDisabledControlJustPressed(0, K.tab) then setMode(mode == 'face' and 'flat' or 'face') end
    if IsDisabledControlJustPressed(0, K.click) or IsDisabledControlJustPressed(0, K.enter) then place() end
end

local function frame()
    while open do
        if step == 'pick' then
            local mine = pickable(Scenes.aimed())
            if mine ~= picked then
                picked = mine
                SendNUIMessage({ t = 'pick', ok = mine })
            end
        elseif not editing then
            hit = aim()
            if hit then Scenes.previewAt(hit.pos, hit.flat) else Scenes.previewAt(false, false) end
            if (hit ~= nil) ~= aiming then
                aiming = hit ~= nil
                SendNUIMessage({ t = 'aim', ok = aiming })
            end
        end
        if step ~= 'edit' then keys() end
        Wait(0)
    end
end

local function inputFree()
    local till = GetGameTimer() + 600
    repeat
        if Whip.core:IsGameInputFree() and not Whip.core:IsAnyScreenOpen() then return true end
        Wait(50)
    until GetGameTimer() > till
    return false
end

RegisterNetEvent('whip_scenes:open', function()
    if open or not inputFree() then return end
    open, text, busy, hit, aiming = true, '', false, nil, nil
    gen = gen + 1
    local colors = Config.Colors and true or false
    SendNUIMessage({ t = 'open', max = Config.MaxLength, mode = mode, colors = colors, color = color,
        bg = bg, backgrounds = SCENE_BACKGROUNDS, font = font, fonts = SCENE_FONTS, size = size, style = style, align = align, lines = SCENE_LINES,
        durations = SceneDurations(), minutes = minutes })
    toEdit()
    Scenes.startPreview()
    Scenes.previewLook(colors and color or SCENE_WHITE, bg, font, style, align)
    Scenes.previewSize(size)
    Scenes.previewText(false)
    CreateThread(frame)
end)

local function editScene(s)
    Scenes.stopPreview()
    if not Scenes.editStart(s.id) then
        Whip.core:Notify('That scene is not near you', 'error')
        return close()
    end
    kept = kept or { color = color, bg = bg, font = font, size = size, minutes = minutes, style = style, align = align }
    minutes = 0
    color = SceneColor(s.color) or SCENE_WHITE
    bg = SceneBackground(s.bg)
    font = SCENE_FONT_OK[s.font] and s.font or 'clean'
    size = SCENE_SIZE_SCALE[s.size] and s.size or 'medium'
    style = SceneStyle(s.style)
    align = SceneAlign(s.align)
    open, editing, busy, hit = true, s.id, false, nil
    text = type(s.text) == 'string' and s.text or ''
    gen = gen + 1
    local colors = Config.Colors and true or false
    SendNUIMessage({ t = 'open', max = Config.MaxLength, mode = s.nx and 'flat' or 'face', colors = colors, color = color,
        bg = bg, backgrounds = SCENE_BACKGROUNDS, font = font, fonts = SCENE_FONTS, size = size, style = style, align = align, lines = SCENE_LINES, edit = true, text = text,
        durations = SceneDurations(), minutes = 0, left = tonumber(s.left) })
    toEdit()
    Scenes.previewLook(colors and color or SCENE_WHITE, bg, font, style, align)
    Scenes.previewSize(size)
    Scenes.previewText(text)
end

local function reportScene(id)
    Scenes.stopPreview()
    open, reporting, busy, hit, text = true, id, false, nil, ''
    gen = gen + 1
    SendNUIMessage({ t = 'open', max = REASON_MAX, report = true })
    toEdit()
end

function pick()
    if busy then return end
    local id = Scenes.aimed()
    if not pickable(id) then
        Whip.core:Notify(purpose == 'edit' and 'Look at one of your scenes' or 'Look at someone else\'s scene', 'error')
        return
    end
    if purpose == 'report' then return reportScene(id) end
    busy = true
    CreateThread(function()
        local s, why = Whip.core:Callback('whip_scenes:mine', id)
        busy = false
        if not open or step ~= 'pick' then return end
        if type(s) ~= 'table' or type(s.id) ~= 'number' then
            Whip.core:Notify(type(why) == 'string' and why ~= '' and why or 'That scene cannot be edited', 'error')
            return
        end
        editScene(s)
    end)
end

RegisterNUICallback('text', function(body, reply)
    reply({})
    if not open or type(body) ~= 'table' or type(body.text) ~= 'string' then return end
    local most = reporting and REASON_MAX or Config.MaxLength
    local lines = {}
    for raw in (body.text:gsub('\r\n?', '\n') .. '\n'):gmatch('(.-)\n') do
        local line = raw:gsub('[%c]', ' '):match('^%s*(.-)%s*$')
        if line ~= '' and #lines < (reporting and 1 or SCENE_LINES) then lines[#lines + 1] = line end
    end
    local t = table.concat(lines, '\n')
    local len = utf8.len(t)
    if len and len > most then t = t:sub(1, utf8.offset(t, most + 1) - 1) end
    text = t
    if not reporting then Scenes.previewText(text) end
end)

RegisterNUICallback('mode', function(body, reply)
    reply({})
    if open and not editing and type(body) == 'table' then setMode(body.mode) end
end)

RegisterNUICallback('color', function(body, reply)
    reply({})
    if not open or not Config.Colors or type(body) ~= 'table' then return end
    local c = SceneColor(body.color)
    if not c then return end
    color = c
    Scenes.previewLook(color, bg, font, style, align)
end)

RegisterNUICallback('background', function(body, reply)
    reply({})
    if not open or type(body) ~= 'table' or not SCENE_BACKGROUND_OK[body.bg] then return end
    bg = body.bg
    Scenes.previewLook(Config.Colors and color or SCENE_WHITE, bg, font, style, align)
end)

RegisterNUICallback('font', function(body, reply)
    reply({})
    if not open or type(body) ~= 'table' or not SCENE_FONT_OK[body.font] then return end
    font = body.font
    Scenes.previewLook(Config.Colors and color or SCENE_WHITE, bg, font, style, align)
end)

RegisterNUICallback('style', function(body, reply)
    reply({})
    if not open or reporting or type(body) ~= 'table' then return end
    style = SceneStyle(body.style)
    Scenes.previewLook(Config.Colors and color or SCENE_WHITE, bg, font, style, align)
end)

RegisterNUICallback('align', function(body, reply)
    reply({})
    if not open or reporting or type(body) ~= 'table' then return end
    align = SceneAlign(body.align)
    Scenes.previewLook(Config.Colors and color or SCENE_WHITE, bg, font, style, align)
end)

RegisterNUICallback('size', function(body, reply)
    reply({})
    if not open or type(body) ~= 'table' or not SCENE_SIZE_SCALE[body.size] then return end
    size = body.size
    Scenes.previewSize(size)
end)

RegisterNUICallback('minutes', function(body, reply)
    reply({})
    local n = type(body) == 'table' and tonumber(body.minutes)
    if not open or reporting or not n or n ~= math.floor(n) then return end
    if n == 0 then
        if editing then minutes = 0 end
        return
    end
    for _, m in ipairs(SceneDurations()) do
        if m == n then minutes = m end
    end
end)

RegisterNUICallback('pick', function(body, reply)
    reply({})
    local why = type(body) == 'table' and body.purpose == 'report' and 'report' or 'edit'
    if open and step == 'edit' and not editing and not reporting and not busy then toPick(why) end
end)

RegisterNUICallback('remove', function(_, reply)
    reply({})
    if not open or not editing or busy then return end
    TriggerServerEvent('whip_scenes:remove', editing)
    close()
end)

RegisterNUICallback('cursor', function(_, reply)
    reply({})
    if open and step == 'edit' and not reporting then toPlace() end
end)

RegisterNUICallback('next', function(_, reply)
    reply({})
    if not open or step ~= 'edit' then return end
    if reporting then sendReport() elseif editing then save() else toPlace() end
end)

RegisterNUICallback('close', function(_, reply)
    reply({})
    close()
end)

AddEventHandler('whip_core:ui:cleanScreen', function(state)
    if type(state) == 'table' and state.on then close() end
end)

RegisterCommand('+whip_scenes', function()
    if open or Whip.core:IsGameInputFree() == false then return end
    ExecuteCommand('scene')
end, false)
RegisterCommand('-whip_scenes', function() end, false)
RegisterKeyMapping('+whip_scenes', 'Scenes: open the panel', 'keyboard', Config.OpenKey or '')

AddEventHandler('whip_core:player:died', close)
AddEventHandler('whip_core:player:logout', close)

AddEventHandler('whip_core:player:loaded', function()
    TriggerEvent('chat:addSuggestion', '/scene', 'Place a scene: a text where you look')
    TriggerEvent('chat:removeSuggestion', '/scenedelete')
end)

AddEventHandler('onResourceStop', function(name)
    if name == GetCurrentResourceName() then close() end
end)
