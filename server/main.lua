local core = exports.whip_core
local MAX_TOTAL <const> = 500
local MAX_CHARS <const> = 150
local MAX_REASON <const> = 120
local SWEEP_MS <const> = 30000
local FOLLOW_MS <const> = 2500
local PRUNE_MS <const> = 6 * 3600 * 1000
local RETRY_MS <const> = 30000

local scenes = {}
local count = 0
local ready = false
local loading = false
local sweeping = false
local following = false
local pruning = false
local pending = {}
local seenIn = {}

local function clean(text, max, lines)
    if type(text) ~= 'string' then return nil end
    local out = {}
    for raw in (text:gsub('\r\n?', '\n') .. '\n'):gmatch('(.-)\n') do
        local line = raw:gsub('[%c]', ' '):gsub('%s+', ' '):match('^%s*(.-)%s*$')
        if line ~= '' then
            if #out < (lines or 1) then out[#out + 1] = line else out[#out] = out[#out] .. ' ' .. line end
        end
    end
    text = table.concat(out, '\n')
    local len = utf8.len(text)
    if not len or len == 0 then return nil end
    if len > max then text = text:sub(1, utf8.offset(text, max + 1) - 1) end
    return text
end

local function maxLength() return math.max(1, math.min(MAX_CHARS, math.floor(Config.MaxLength))) end

local function banned(text)
    local low = text:lower()
    for _, word in ipairs(Config.BannedWords or {}) do
        local w = type(word) == 'string' and word:lower():match('^%s*(.-)%s*$') or ''
        if w ~= '' and low:find('%f[%w]' .. w:gsub('%p', '%%%0') .. '%f[%W]') then return true end
    end
    return false
end

local function readable(text, color)
    text = clean(text, maxLength(), SCENE_LINES)
    if not text then return nil, 'Write something first' end
    if banned(text) then return nil, 'That text is not allowed here' end
    if not Config.Colors then return text, SCENE_WHITE end
    color = SceneColor(color)
    if not color then return nil, 'Pick a lighter colour' end
    return text, color
end

local function expiry(minutes)
    if minutes == SCENE_PERMANENT then
        if not Config.Permanent then return nil, 'Permanent scenes are off on this server' end
        return 0
    end
    local most = math.max(1, math.floor(Config.Lifetime))
    if minutes <= 0 then minutes = most end
    return os.time() + math.min(most, math.floor(minutes)) * 60
end

local function minutesLeft(s)
    if s.expires == 0 then return SCENE_PERMANENT end
    return math.max(0, math.ceil((s.expires - os.time()) / 60))
end

local function wire(s)
    local w = { id = s.id, x = s.x, y = s.y, z = s.z, text = s.text, color = s.color, bg = s.bg, font = s.font, size = s.size, style = s.style,
        align = s.align }
    if s.flat then
        local f = s.flat
        w.nx, w.ny, w.nz, w.ux, w.uy, w.uz = f.nx, f.ny, f.nz, f.ux, f.uy, f.uz
    end
    return w
end

local function toBucket(bucket, event, ...)
    for _, id in ipairs(GetPlayers()) do
        local src = tonumber(id)
        if src and GetPlayerRoutingBucket(src) == bucket then TriggerClientEvent(event, src, ...) end
    end
end

local function history(action, s, actor)
    MySQL.insert('INSERT INTO `whip_scenes_log` (`sceneId`, `charId`, `actor`, `action`, `text`, `bucket`, `x`, `y`, `z`, `at`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { s.id, s.charId, actor or 0, action, s.text, s.bucket, s.x, s.y, s.z, os.time() })
end

local function inBucket(bucket)
    local out = {}
    for _, s in pairs(scenes) do
        if s.bucket == bucket then out[#out + 1] = wire(s) end
    end
    return out
end

local function follow()
    if count <= 0 then
        following = false
        return
    end
    for _, p in ipairs(GetPlayers()) do
        local src = tonumber(p)
        if src then
            local bucket, was = GetPlayerRoutingBucket(src), seenIn[src]
            seenIn[src] = bucket
            if was and was ~= bucket then TriggerClientEvent('whip_scenes:all', src, inBucket(bucket)) end
        end
    end
    SetTimeout(FOLLOW_MS, follow)
end

local function keepFollowing()
    if following then return end
    following = true
    SetTimeout(FOLLOW_MS, follow)
end

local function prune()
    MySQL.update('DELETE FROM `whip_scenes_log` WHERE `at` < ?', { os.time() - math.max(1, math.floor(Config.HistoryDays or 14)) * 86400 })
    SetTimeout(PRUNE_MS, prune)
end

local function keepPruning()
    if pruning then return end
    pruning = true
    prune()
end

local function remove(id, action, actor)
    local s = scenes[id]
    if not s then return end
    scenes[id] = nil
    count = count - 1
    MySQL.update('DELETE FROM `whip_scenes` WHERE `id` = ?', { id })
    history(action or 'removed', s, actor)
    toBucket(s.bucket, 'whip_scenes:gone', id)
end

local function sweep()
    local now = os.time()
    local timed = false
    for id, s in pairs(scenes) do
        if s.expires ~= 0 and s.expires <= now then remove(id, 'expired') elseif s.expires ~= 0 then timed = true end
    end
    if timed then
        SetTimeout(SWEEP_MS, sweep)
    else
        sweeping = false
    end
end

local function keepSweeping()
    if sweeping then return end
    sweeping = true
    SetTimeout(SWEEP_MS, sweep)
end

local function ownedBy(charId)
    local n = 0
    for _, s in pairs(scenes) do
        if s.charId == charId then n = n + 1 end
    end
    return n
end

local function crowded(source, bucket, x, y, z)
    local most = math.floor(Config.AreaMax or 0)
    if most <= 0 or core:HasPermission(source, 'whip_scenes.manage') then return false end
    local at, r, n = vector3(x, y, z), Config.AreaRadius or 10.0, 0
    for _, s in pairs(scenes) do
        if s.bucket == bucket and #(vector3(s.x, s.y, s.z) - at) <= r then n = n + 1 end
    end
    return n >= most
end

local function place(source, player, text, x, y, z, mode, nx, ny, nz, heading, color, bg, font, size, minutes, style, align)
    if not ready then return false, 'Scenes are still loading, try again in a moment' end
    local why
    text, why = readable(text, color)
    if not text then return false, why end
    color = why
    local flat = nil
    if mode == 'flat' then
        flat = SceneSurface(nx, ny, nz, heading)
        if not flat then return false, 'It cannot lie on that' end
    end
    local charId = player.charId
    if ownedBy(charId) + (pending[charId] or 0) >= Config.PerPlayer then
        return false, ('You can have %d scenes up at once. Remove one first'):format(Config.PerPlayer)
    end
    if count >= MAX_TOTAL then return false, 'There are too many scenes right now' end
    local bucket = GetPlayerRoutingBucket(source)
    if crowded(source, bucket, x, y, z) then
        return false, ('There are already %d scenes around here'):format(math.floor(Config.AreaMax))
    end
    local expires, refused = expiry(minutes)
    if not expires then return false, refused end
    local s = {
        x = x, y = y, z = z, text = text, color = color, bg = bg, font = font, size = size, style = style, align = align,
        flat = flat, charId = player.charId, bucket = bucket, expires = expires, reports = 0,
    }
    count = count + 1
    pending[charId] = (pending[charId] or 0) + 1
    local ok, id = pcall(MySQL.insert.await,
        'INSERT INTO `whip_scenes` (`charId`, `bucket`, `x`, `y`, `z`, `text`, `color`, `plain`, `bg`, `font`, `size`, `style`, `align`, `flat`, `expires`) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
        { s.charId, s.bucket, x, y, z, text, color, bg == 'none' and 1 or 0, bg, font, size, style, align, flat and json.encode(flat) or nil, s.expires })
    pending[charId] = pending[charId] > 1 and pending[charId] - 1 or nil
    if not ok or not id then
        count = count - 1
        return false, 'The scene could not be saved, try again'
    end
    s.id = id
    scenes[id] = s
    toBucket(s.bucket, 'whip_scenes:add', wire(s))
    if expires ~= 0 then keepSweeping() end
    keepFollowing()
    history('placed', s, player.charId)
    core:LogActivity(source, 'scene_placed', { detail = text })
    return true
end

local function change(source, player, id, text, color, bg, font, size, minutes, style, align)
    local s = scenes[id]
    if not s then return false, 'That scene is gone' end
    if s.charId ~= player.charId then return false, 'That scene is not yours' end
    local why
    text, why = readable(text, color)
    if not text then return false, why end
    color = why
    local expires = s.expires
    if minutes ~= 0 then
        local refused
        expires, refused = expiry(minutes)
        if not expires then return false, refused end
    end
    if text == s.text and color == s.color and bg == s.bg and font == s.font and size == s.size and style == s.style
        and align == s.align and expires == s.expires then
        return true
    end
    s.text, s.color, s.bg, s.font, s.size, s.style, s.align, s.expires = text, color, bg, font, size, style, align, expires
    if expires ~= 0 then keepSweeping() end
    MySQL.update('UPDATE `whip_scenes` SET `text` = ?, `color` = ?, `plain` = ?, `bg` = ?, `font` = ?, `size` = ?, `style` = ?, `align` = ?, `expires` = ? WHERE `id` = ?',
        { text, color, bg == 'none' and 1 or 0, bg, font, size, style, align, expires, id })
    history('edited', s, player.charId)
    toBucket(s.bucket, 'whip_scenes:update', wire(s))
    core:LogActivity(source, 'scene_edited', { detail = text })
    return true
end

local function report(source, player, id, reason)
    local s = scenes[id]
    if not s then return false, 'That scene is gone' end
    if s.charId == player.charId then return false, 'That scene is yours' end
    reason = clean(reason, MAX_REASON)
    if not reason then return false, 'Say what is wrong with it' end
    local ok, added = pcall(MySQL.update.await,
        'INSERT IGNORE INTO `whip_scenes_reports` (`sceneId`, `charId`, `reason`, `at`) VALUES (?, ?, ?, ?)',
        { id, player.charId, reason, os.time() })
    if not ok or added == nil then return false, 'The report could not be sent, try again' end
    if added == 0 then return false, 'You have reported that scene already' end
    if scenes[id] then s.reports = s.reports + 1 end
    core:LogActivity(source, 'scene_reported', { detail = ('scene %d: %s'):format(id, reason) })
    for _, p in ipairs(GetPlayers()) do
        local src = tonumber(p)
        if src and core:HasPermission(src, 'whip_scenes.manage') then
            core:NotifyPlayer(src, 'A scene was reported: /w → Scenes', 'info')
        end
    end
    return true
end

local function sceneAt(source, _, id)
    local s = scenes[id]
    if s and s.bucket == GetPlayerRoutingBucket(source) then return vector3(s.x, s.y, s.z) end
end

local function nearScene()
    return { at = sceneAt, range = function() return Config.DrawDistance + 2.0 end, message = 'You are too far from that scene' }
end

local function load()
    local made, why = core:EnsureTable('whip_scenes', [[CREATE TABLE IF NOT EXISTS `whip_scenes` (
        `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
        `charId` INT NOT NULL,
        `bucket` INT NOT NULL DEFAULT 0,
        `x` DOUBLE NOT NULL, `y` DOUBLE NOT NULL, `z` DOUBLE NOT NULL,
        `text` VARCHAR(600) NOT NULL,
        `color` CHAR(7) NOT NULL DEFAULT '#ffffff',
        `plain` TINYINT(1) NOT NULL DEFAULT 0,
        `bg` VARCHAR(12) NOT NULL DEFAULT 'dark',
        `font` VARCHAR(16) NOT NULL DEFAULT 'clean',
        `size` VARCHAR(8) NOT NULL DEFAULT 'medium',
        `style` TINYINT UNSIGNED NOT NULL DEFAULT 0,
        `align` VARCHAR(6) NOT NULL DEFAULT 'center',
        `flat` VARCHAR(255) NULL,
        `expires` INT UNSIGNED NOT NULL,
        PRIMARY KEY (`id`), KEY `expires` (`expires`), KEY `charId` (`charId`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]], {
        { id = '002_style', statements = {
            { sql = 'ALTER TABLE `whip_scenes` ADD COLUMN `style` TINYINT UNSIGNED NOT NULL DEFAULT 0 AFTER `size`',
              unless = { column = { 'whip_scenes', 'style' } } } } },
        { id = '003_bg', statements = {
            { sql = 'ALTER TABLE `whip_scenes` ADD COLUMN `bg` VARCHAR(12) NOT NULL DEFAULT \'dark\' AFTER `plain`',
              unless = { column = { 'whip_scenes', 'bg' } } },
            'UPDATE `whip_scenes` SET `bg` = \'none\' WHERE `plain` = 1' } },
        { id = '004_align_tilt', statements = {
            { sql = 'ALTER TABLE `whip_scenes` ADD COLUMN `align` VARCHAR(6) NOT NULL DEFAULT \'center\' AFTER `style`',
              unless = { column = { 'whip_scenes', 'align' } } } } },
    })
    if made then
        made, why = core:EnsureTable('whip_scenes_reports', [[CREATE TABLE IF NOT EXISTS `whip_scenes_reports` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `sceneId` INT UNSIGNED NOT NULL,
            `charId` INT NOT NULL,
            `reason` VARCHAR(500) NOT NULL,
            `at` INT UNSIGNED NOT NULL,
            PRIMARY KEY (`id`), UNIQUE KEY `once` (`sceneId`, `charId`),
            CONSTRAINT `whip_scenes_reports_scene` FOREIGN KEY (`sceneId`) REFERENCES `whip_scenes` (`id`) ON DELETE CASCADE
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]])
    end
    if made then
        made, why = core:EnsureTable('whip_scenes_log', [[CREATE TABLE IF NOT EXISTS `whip_scenes_log` (
            `id` INT UNSIGNED NOT NULL AUTO_INCREMENT,
            `sceneId` INT UNSIGNED NOT NULL,
            `charId` INT NOT NULL,
            `actor` INT NOT NULL DEFAULT 0,
            `action` VARCHAR(16) NOT NULL,
            `text` VARCHAR(600) NOT NULL,
            `bucket` INT NOT NULL DEFAULT 0,
            `x` DOUBLE NOT NULL, `y` DOUBLE NOT NULL, `z` DOUBLE NOT NULL,
            `at` INT UNSIGNED NOT NULL,
            PRIMARY KEY (`id`), KEY `at` (`at`), KEY `sceneId` (`sceneId`)) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4]])
    end
    if not made then error(why, 0) end
    local now = os.time()
    scenes, count = {}, 0
    keepPruning()
    for _, r in ipairs(MySQL.query.await('SELECT * FROM `whip_scenes` WHERE `expires` > 0 AND `expires` <= ?', { now }) or {}) do
        history('expired', r)
    end
    MySQL.update.await('DELETE FROM `whip_scenes` WHERE `expires` > 0 AND `expires` <= ?', { now })
    local rows = MySQL.query.await([[SELECT s.*, (SELECT COUNT(*) FROM `whip_scenes_reports` r WHERE r.`sceneId` = s.`id`) AS `reports`
        FROM `whip_scenes` s ORDER BY s.`id` LIMIT ?]], { MAX_TOTAL }) or {}
    for _, r in ipairs(rows) do
        local flat = r.flat and json.decode(r.flat) or nil
        local s = {
            id = r.id, x = r.x, y = r.y, z = r.z, text = r.text, color = SceneColor(r.color) or SCENE_WHITE, bg = SceneBackground(r.bg),
            font = SCENE_FONT_OK[r.font] and r.font or 'clean', size = SCENE_SIZE_SCALE[r.size] and r.size or 'medium', style = SceneStyle(r.style),
            align = SceneAlign(r.align),
            flat = type(flat) == 'table' and flat or nil, charId = r.charId, bucket = r.bucket, expires = r.expires, reports = tonumber(r.reports) or 0,
        }
        scenes[s.id] = s
        count = count + 1
        toBucket(s.bucket, 'whip_scenes:add', wire(s))
    end
    ready = true
    keepSweeping()
    keepFollowing()
end

local function startLoading()
    if ready or loading then return end
    loading = true
    CreateThread(function()
        local ok, err = pcall(load)
        loading = false
        if ok then return end
        print(('[whip_scenes] the scenes could not be loaded, trying again in %d s: %s'):format(RETRY_MS // 1000, tostring(err)))
        SetTimeout(RETRY_MS, startLoading)
    end)
end

AddEventHandler('playerDropped', function()
    seenIn[source] = nil
end)

AddEventHandler('whip_core:character:deleted', function(e)
    if GetInvokingResource() ~= 'whip_core' or type(e) ~= 'table' then return end
    local charId = tonumber(e.charId)
    if not charId then return end
    CreateThread(function()
        if not core:IsCharacterDeleted(charId) then return end
        for id, s in pairs(scenes) do
            if s.charId == charId then remove(id, 'deleted') end
        end
    end)
end)

Whip.register(function()
    Whip.core:RegisterPermission('whip_scenes.manage', {
        label = 'Scene moderator',
        description = 'Is told when a scene is reported.',
    })

    Whip.core:SecureCallback('whip_scenes:place', {
        rateLimit = 2000, burst = 2,
        params = {
            { 'text', 'string', MAX_CHARS * 4 },
            { 'x', 'number', -10000, 10000 },
            { 'y', 'number', -10000, 10000 },
            { 'z', 'number', -500, 3000 },
            { 'mode', 'enum', { 'face', 'flat' }, 'face' },
            { 'nx', 'number', -1, 1, 0 },
            { 'ny', 'number', -1, 1, 0 },
            { 'nz', 'number', -1, 1, 1 },
            { 'heading', 'number', 0, 360, 0 },
            { 'color', 'string', 7 },
            { 'bg', 'enum', SCENE_BACKGROUNDS, 'dark' },
            { 'font', 'enum', SCENE_FONTS, 'clean' },
            { 'size', 'enum', SCENE_SIZES, 'medium' },
            { 'minutes', 'int', SCENE_PERMANENT, 1440, 0 },
            { 'style', 'int', 0, SCENE_STYLE_MAX, 0 },
            { 'align', 'enum', SCENE_ALIGNS, 'center' },
        },
        near = {
            at = function(_, _, _, x, y, z) return vector3(x, y, z) end,
            range = function() return Config.Reach + 1.5 end,
            message = 'That is too far from you',
        },
    }, place)

    Whip.core:SecureCallback('whip_scenes:mineHere', {
        rateLimit = 1000, burst = 3,
    }, function(source, player)
        local bucket, ids = GetPlayerRoutingBucket(source), {}
        for id, s in pairs(scenes) do
            if s.charId == player.charId and s.bucket == bucket then ids[#ids + 1] = id end
        end
        return ids
    end)

    Whip.core:SecureCallback('whip_scenes:mine', {
        rateLimit = 1000, burst = 2,
        params = { { 'id', 'id' } },
        near = nearScene(),
    }, function(_, player, id)
        local s = scenes[id]
        if not s then return false, 'That scene is gone' end
        if s.charId ~= player.charId then return false, 'That scene is not yours' end
        local w = wire(s)
        w.left = minutesLeft(s)
        return w
    end)

    Whip.core:SecureCallback('whip_scenes:edit', {
        rateLimit = 1500, burst = 2,
        params = {
            { 'id', 'id' },
            { 'text', 'string', MAX_CHARS * 4 },
            { 'color', 'string', 7 },
            { 'bg', 'enum', SCENE_BACKGROUNDS, 'dark' },
            { 'font', 'enum', SCENE_FONTS, 'clean' },
            { 'size', 'enum', SCENE_SIZES, 'medium' },
            { 'minutes', 'int', SCENE_PERMANENT, 1440, 0 },
            { 'style', 'int', 0, SCENE_STYLE_MAX, 0 },
            { 'align', 'enum', SCENE_ALIGNS, 'center' },
        },
        near = nearScene(),
    }, change)

    Whip.core:SecureCallback('whip_scenes:report', {
        rateLimit = 5000, burst = 2,
        params = { { 'id', 'id' }, { 'reason', 'string', MAX_REASON * 4 } },
        near = nearScene(),
    }, report)

    Whip.core:SecureCallback('whip_scenes:list', {
        rateLimit = 2000, burst = 3,
    }, function(source)
        local bucket = GetPlayerRoutingBucket(source)
        seenIn[source] = bucket
        return inBucket(bucket)
    end)

    Whip.core:SecureEvent('whip_scenes:remove', {
        rateLimit = 500, burst = 3,
        params = { { 'id', 'id' } },
        near = nearScene(),
    }, function(source, player, id)
        local s = scenes[id]
        if not s then return false, 'That scene is gone' end
        local mod = s.charId ~= player.charId
        if mod and not core:HasPermission(source, 'whip_scenes.manage') then
            return false, 'That scene is not yours'
        end
        remove(id, mod and 'staff' or 'removed', player.charId)
        core:NotifyPlayer(source, 'Scene removed', 'success')
        core:LogActivity(source, mod and 'scene_removed_other' or 'scene_removed', { detail = s.text })
    end)

    startLoading()
end)

local LIMIT <const> = { burst = 2, everyMs = 1500 }

SceneStore = {
    all = function() return scenes end,
    left = minutesLeft,
    remove = remove,
}

Whip.command('scene', { rateLimit = LIMIT, console = false }, function(source)
    if not Whip.core:GetCharId(source) then return end
    TriggerClientEvent('whip_scenes:open', source)
end)

Whip.sayStarted()
