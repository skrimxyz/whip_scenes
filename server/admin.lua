local ACE <const> = 'whip.devtools'
local core = exports.whip_core

local function list()
    local rows, ids, seen = {}, {}, {}
    for _, s in pairs(SceneStore.all()) do
        rows[#rows + 1] = {
            id = s.id, text = s.text, charId = s.charId, bucket = s.bucket, x = s.x, y = s.y, z = s.z,
            flat = s.flat and { nx = s.flat.nx, ny = s.flat.ny, nz = s.flat.nz } or nil,
            left = SceneStore.left(s), reports = s.reports or 0,
        }
        if not seen[s.charId] then
            seen[s.charId] = true
            ids[#ids + 1] = s.charId
        end
    end
    local names = #ids > 0 and core:GetCharacterNames(ids) or {}
    if type(names) ~= 'table' then names = {} end
    for _, r in ipairs(rows) do
        r.name = names[r.charId] or ('character %d'):format(r.charId)
        local p = core:GetPlayer({ charId = r.charId })
        r.online = p ~= nil and p.source ~= nil
    end
    return rows
end

local function reports(_, _, id)
    if not SceneStore.all()[id] then return false, 'That scene is gone' end
    local ok, rows = pcall(MySQL.query.await,
        'SELECT `charId`, `reason`, `at` FROM `whip_scenes_reports` WHERE `sceneId` = ? ORDER BY `at`', { id })
    if not ok or type(rows) ~= 'table' then return false, 'Could not read the reports' end
    local ids = {}
    for _, r in ipairs(rows) do ids[#ids + 1] = r.charId end
    local names = #ids > 0 and core:GetCharacterNames(ids) or {}
    if type(names) ~= 'table' then names = {} end
    local now = os.time()
    for _, r in ipairs(rows) do
        r.name = names[r.charId] or ('character %d'):format(r.charId)
        r.ago = math.max(0, math.floor((now - r.at) / 60))
    end
    return rows
end

local function dismiss(source, _, id)
    local s = SceneStore.all()[id]
    if not s then return false, 'That scene is gone' end
    local ok = pcall(MySQL.update.await, 'DELETE FROM `whip_scenes_reports` WHERE `sceneId` = ?', { id })
    if not ok then return false, 'Could not clear the reports' end
    s.reports = 0
    core:LogActivity(source, 'scene_reports_dismissed', { detail = ('character %d: %s'):format(s.charId, s.text) })
    return true
end

local HISTORY_ROWS <const> = 100

local function history(_, _, sceneId)
    local sql = 'SELECT `id`, `sceneId`, `charId`, `actor`, `action`, `text`, `bucket`, `x`, `y`, `z`, `at` FROM `whip_scenes_log`'
    local args = {}
    if sceneId > 0 then
        sql = sql .. ' WHERE `sceneId` = ?'
        args[1] = sceneId
    end
    args[#args + 1] = HISTORY_ROWS
    local ok, rows = pcall(MySQL.query.await, sql .. ' ORDER BY `id` DESC LIMIT ?', args)
    if not ok or type(rows) ~= 'table' then return false, 'Could not read the history' end
    local ids, seen = {}, {}
    for _, r in ipairs(rows) do
        for _, c in ipairs({ r.charId, r.actor }) do
            if c and c > 0 and not seen[c] then
                seen[c] = true
                ids[#ids + 1] = c
            end
        end
    end
    local names = #ids > 0 and core:GetCharacterNames(ids) or {}
    if type(names) ~= 'table' then names = {} end
    local now = os.time()
    for _, r in ipairs(rows) do
        r.name = names[r.charId] or ('character %d'):format(r.charId)
        r.by = r.actor and r.actor > 0 and (names[r.actor] or ('character %d'):format(r.actor)) or nil
        r.ago = math.max(0, math.floor((now - r.at) / 60))
        r.up = SceneStore.all()[r.sceneId] ~= nil
    end
    return rows
end

local function remove(source, _, id)
    local s = SceneStore.all()[id]
    if not s then return false, 'That scene is gone' end
    SceneStore.remove(id, 'staff', core:GetCharId(source))
    core:LogActivity(source, 'scene_admin_removed', { detail = ('character %d: %s'):format(s.charId, s.text) })
    return true
end

local function removeAll(source, _, charId)
    local gone = {}
    for id, s in pairs(SceneStore.all()) do
        if s.charId == charId then gone[#gone + 1] = id end
    end
    local by = core:GetCharId(source)
    for _, id in ipairs(gone) do SceneStore.remove(id, 'staff', by) end
    if #gone > 0 then
        core:LogActivity(source, 'scene_admin_removed_all', { detail = ('character %d: %d scenes'):format(charId, #gone) })
    end
    return true, #gone
end

Whip.register(function()
    Whip.core:SecureCallback('whip_scenes:admin:list', { ace = ACE, rateLimit = 500, burst = 3 }, list)
    Whip.core:SecureCallback('whip_scenes:admin:reports', {
        ace = ACE, rateLimit = 250, burst = 4, params = { { 'id', 'id' } },
    }, reports)
    Whip.core:SecureCallback('whip_scenes:admin:dismiss', {
        ace = ACE, rateLimit = 500, burst = 3, params = { { 'id', 'id' } },
    }, dismiss)
    Whip.core:SecureCallback('whip_scenes:admin:history', {
        ace = ACE, rateLimit = 500, burst = 3, params = { { 'sceneId', 'int', 0, 4294967295, 0 } },
    }, history)
    Whip.core:SecureCallback('whip_scenes:admin:remove', {
        ace = ACE, rateLimit = 500, burst = 3, params = { { 'id', 'id' } },
    }, remove)
    Whip.core:SecureCallback('whip_scenes:admin:removeAll', {
        ace = ACE, rateLimit = 1000, burst = 2, params = { { 'charId', 'id', 1, 4294967295 } },
    }, removeAll)
end)
