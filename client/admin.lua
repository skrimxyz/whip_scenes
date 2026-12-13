local PAGE <const> = 'scenes'
local view = { level = 'list', list = nil, scene = nil, reports = nil, busy = false, note = nil, confirm = nil,
    history = nil, of = 0, entry = nil, from = 'list' }

local DID <const> = { placed = 'placed it', edited = 'edited it', removed = 'took it down', staff = 'removed by staff',
    expired = 'ran out', deleted = 'gone with the character' }

local function refresh() Whip.core:RefreshDevPage(PAGE) end

local function short(text, n)
    if utf8.len(text) <= n then return text end
    return text:sub(1, utf8.offset(text, n) - 1) .. '...'
end

local function ago(m)
    if m < 1 then return 'just now' end
    if m < 60 then return ('%d min ago'):format(m) end
    if m < 1440 then return ('%d h ago'):format(m // 60) end
    return ('%d days ago'):format(m // 1440)
end

local function oneLine(text) return (text:gsub('\n', ' / ')) end

local function lasts(s)
    if s.left == SCENE_PERMANENT then return 'permanent' end
    if s.left < 60 then return ('%d min left'):format(s.left) end
    return ('%d h %d min left'):format(s.left // 60, s.left % 60)
end

local function away(s)
    local me = GetEntityCoords(PlayerPedId())
    return #(me - vector3(s.x, s.y, s.z))
end

local function loadReports(s)
    view.reports = nil
    if (s.reports or 0) == 0 then return end
    CreateThread(function()
        local rows = Whip.core:Callback('whip_scenes:admin:reports', s.id)
        if view.scene and view.scene.id == s.id then
            view.reports = type(rows) == 'table' and rows or {}
            refresh()
        end
    end)
end

local function open(s)
    view.level, view.scene, view.confirm = 'scene', s, nil
    loadReports(s)
end

local function load(keep)
    view.busy = true
    CreateThread(function()
        local list, why = Whip.core:Callback('whip_scenes:admin:list')
        view.busy = false
        if type(list) == 'table' then
            for _, s in ipairs(list) do s.away = away(s) end
            table.sort(list, function(a, b) return a.away < b.away end)
            view.list, view.note = list, nil
            if keep then
                view.scene = nil
                for _, s in ipairs(list) do
                    if s.id == keep then open(s) end
                end
                if not view.scene then view.level = 'list' end
            end
        else
            view.note = tostring(why or 'Could not read the scenes')
        end
        refresh()
    end)
end

local function loadHistory(sceneId)
    view.level, view.of, view.history, view.entry, view.note = 'history', sceneId or 0, nil, nil, nil
    CreateThread(function()
        local rows, why = Whip.core:Callback('whip_scenes:admin:history', view.of)
        if view.level ~= 'history' and view.level ~= 'entry' then return end
        view.history = type(rows) == 'table' and rows or {}
        view.note = type(rows) ~= 'table' and tostring(why or 'Could not read the history') or nil
        refresh()
    end)
end

local function act(callback, arg, done)
    view.busy, view.confirm = true, nil
    CreateThread(function()
        local ok, why = Whip.core:Callback(callback, arg)
        view.busy = false
        if ok == true then
            Whip.core:Notify(type(done) == 'function' and done(why) or done, 'success')
        else
            Whip.core:Notify(tostring(why or 'That did not work'), 'error')
        end
        view.level, view.scene = 'list', nil
        load()
    end)
end

local function teleport(s)
    local at = vector3(s.x, s.y, s.z)
    local f = s.flat
    if f and math.abs(f.nz) < 0.7 then at = at + vector3(f.nx, f.ny, 0.0) * 1.2 end
    local ped = PlayerPedId()
    RequestCollisionAtCoord(at.x, at.y, at.z)
    local found, ground = GetGroundZFor_3dCoord(at.x, at.y, at.z + 1.0, false)
    SetEntityCoords(ped, at.x, at.y, found and ground or at.z, false, false, false, false)
    if f and math.abs(f.nz) < 0.7 then SetEntityHeading(ped, (math.deg(math.atan(-f.nx, f.ny)) + 180.0) % 360.0) end
end

local function sceneRow(s)
    return {
        id = 'scene:' .. s.id, kind = 'open',
        label = ('%s · %s'):format(short(oneLine(s.text), 40), s.name),
        desc = ('%s%d m away · %s%s'):format(s.reports > 0 and ('%d report%s · '):format(s.reports, s.reports == 1 and '' or 's') or '',
            math.floor(s.away + 0.5), lasts(s), s.bucket ~= 0 and (' · bucket %d'):format(s.bucket) or ''),
    }
end

local function listRows()
    local rows = {
        { id = 'reload', label = 'Refresh', desc = 'Reads the scenes again' },
        { id = 'history', kind = 'open', label = 'History', desc = 'Every scene placed, edited, taken down or run out lately' },
    }
    local list = view.list or {}
    local reported = {}
    for _, s in ipairs(list) do
        if s.reports > 0 then reported[#reported + 1] = s end
    end
    table.sort(reported, function(a, b) return a.reports > b.reports end)
    if #reported > 0 then
        rows[#rows + 1] = { sep = ('Reported (%d)'):format(#reported) }
        for _, s in ipairs(reported) do rows[#rows + 1] = sceneRow(s) end
    end
    rows[#rows + 1] = { sep = ('Scenes up (%d)'):format(#list) }
    if view.busy and not view.list then
        rows[#rows + 1] = { label = 'Loading...', kind = 'note' }
    elseif view.note then
        rows[#rows + 1] = { label = view.note, kind = 'note' }
    elseif #list == 0 then
        rows[#rows + 1] = { label = 'Nobody has a scene up', kind = 'note' }
    end
    for _, s in ipairs(list) do rows[#rows + 1] = sceneRow(s) end
    return { rows = rows }
end

local function sceneRows()
    local s = view.scene
    if not s then
        return { title = 'Scene', back = 'Scenes', rows = { { label = view.busy and 'Loading...' or 'That scene is gone', kind = 'note' } } }
    end
    local rows = {
        { label = oneLine(s.text), kind = 'note' },
        { label = ('%s · character %d%s'):format(s.name, s.charId, s.online and ' · online' or ''), kind = 'note' },
        { label = ('%d m away · %s%s'):format(math.floor(s.away + 0.5), lasts(s), s.flat and ' · on a surface' or ' · facing you'), kind = 'note' },
        { id = 'tp', label = 'Teleport there', close = true, desc = s.bucket ~= 0 and ('It is in bucket %d: you only see it from there'):format(s.bucket) or 'In front of it' },
        { id = 'history', kind = 'open', label = 'History of this scene', desc = 'When it was placed and edited, and by whom' },
    }
    if s.reports > 0 then
        rows[#rows + 1] = { sep = ('Reports (%d)'):format(s.reports) }
        if not view.reports then
            rows[#rows + 1] = { label = 'Loading...', kind = 'note' }
        end
        for _, r in ipairs(view.reports or {}) do
            rows[#rows + 1] = { label = ('%s: %s'):format(r.name, r.reason), kind = 'note',
                desc = ('Character %d, %s'):format(r.charId, r.ago < 1 and 'just now' or ('%d min ago'):format(r.ago)) }
        end
        rows[#rows + 1] = { id = 'dismiss', label = 'Dismiss the reports', desc = 'The scene stays; its reports are cleared' }
    end
    local tail = {
        { sep = 'Take down' },
        { id = 'remove', label = view.confirm == 'remove' and 'Press again to remove it' or 'Remove this scene', desc = 'Gone for everyone at once' },
        { id = 'all', label = view.confirm == 'all' and ('Press again to remove every scene of %s'):format(s.name) or ('Remove all of %s\'s scenes'):format(s.name),
          desc = 'Every scene this character has up' },
    }
    for _, r in ipairs(tail) do rows[#rows + 1] = r end
    return { title = short(oneLine(s.text), 32), back = 'Scenes', rows = rows }
end

local function entryLabel(e)
    if e.action == 'staff' and e.by then return ('%s\'s scene: removed by %s'):format(e.name, e.by) end
    return ('%s %s'):format(e.name, DID[e.action] or e.action)
end

local function historyRows()
    local rows = {}
    if not view.history then
        rows[1] = { label = 'Loading...', kind = 'note' }
    elseif view.note then
        rows[1] = { label = view.note, kind = 'note' }
    elseif #view.history == 0 then
        rows[1] = { label = 'Nothing written down yet', kind = 'note' }
    end
    for i, e in ipairs(view.history or {}) do
        rows[#rows + 1] = { id = 'entry:' .. i, kind = 'open', label = entryLabel(e),
            desc = ('%s · %s'):format(short(oneLine(e.text), 44), ago(e.ago)) }
    end
    local title = view.of > 0 and 'History of this scene' or 'History'
    return { title = title, back = view.from == 'scene' and 'Scene' or 'Scenes', rows = rows }
end

local function entryRows()
    local e = view.entry
    local rows = {
        { label = oneLine(e.text), kind = 'note' },
        { label = entryLabel(e), kind = 'note', desc = ago(e.ago) },
        { label = ('Scene %d · written by %s (character %d)%s'):format(e.sceneId, e.name, e.charId, e.up and ' · still up' or ''), kind = 'note' },
        { id = 'tp', label = 'Teleport there', close = true, desc = e.bucket ~= 0 and ('It was in bucket %d'):format(e.bucket) or 'Where it stood' },
    }
    if view.of == 0 then
        rows[#rows + 1] = { id = 'history', kind = 'open', label = 'History of this scene', desc = 'Only its entries' }
    end
    return { title = short(oneLine(e.text), 32), back = 'History', rows = rows }
end

local function onSelect(id)
    id = tostring(id)
    if view.busy then return end
    if view.level == 'history' then
        local e = view.history and view.history[tonumber(id:sub(7)) or 0]
        if id:sub(1, 6) == 'entry:' and e then view.level, view.entry = 'entry', e end
        return
    end
    if view.level == 'entry' then
        local e = view.entry
        if id == 'tp' then
            teleport(e)
        elseif id == 'history' then
            view.from = 'history'
            loadHistory(e.sceneId)
        end
        return
    end
    if view.level == 'list' then
        if id == 'reload' then
            load()
        elseif id == 'history' then
            view.from = 'list'
            loadHistory(0)
        elseif id:sub(1, 6) == 'scene:' then
            local want = tonumber(id:sub(7))
            for _, s in ipairs(view.list or {}) do
                if s.id == want then open(s) end
            end
        end
        return
    end
    local s = view.scene
    if not s then return end
    if id ~= 'remove' and id ~= 'all' then view.confirm = nil end
    if id == 'tp' then
        teleport(s)
    elseif id == 'history' then
        view.from = 'scene'
        loadHistory(s.id)
    elseif id == 'dismiss' then
        act('whip_scenes:admin:dismiss', s.id, 'Reports dismissed')
    elseif id == 'remove' or id == 'all' then
        if view.confirm ~= id then
            view.confirm = id
        elseif id == 'remove' then
            act('whip_scenes:admin:remove', s.id, 'Scene removed')
        else
            act('whip_scenes:admin:removeAll', s.charId, function(n)
                return ('%d scene%s of %s removed'):format(n or 0, n == 1 and '' or 's', s.name)
            end)
        end
    end
end

Whip.register(function()
    Whip.core:RegisterDevPage(PAGE, {
        label = 'Scenes',
        desc = 'Every /scene up: who wrote it, go there, take it down',
        rows = function()
            if view.level == 'entry' and view.entry then return entryRows() end
            if view.level == 'history' then return historyRows() end
            if view.level == 'scene' then return sceneRows() end
            return listRows()
        end,
        onSelect = onSelect,
        onBack = function()
            if view.level == 'entry' then
                view.level, view.entry = 'history', nil
                return
            end
            if view.level == 'history' and view.from == 'scene' and view.scene then
                view.level, view.history, view.note = 'scene', nil, nil
                return
            end
            if view.level == 'history' and view.from == 'history' then
                view.from = 'list'
                return loadHistory(0)
            end
            view.level, view.scene, view.reports, view.confirm, view.history, view.note = 'list', nil, nil, nil, nil, nil
            load()
        end,
        onOpen = function()
            view.confirm = nil
            load(view.level == 'scene' and view.scene and view.scene.id or nil)
        end,
    })
end)
