SCENE_WHITE = '#ffffff'

function SceneColor(c)
    if type(c) ~= 'string' or not c:match('^#%x%x%x%x%x%x$') then return nil end
    local r, g, b = tonumber(c:sub(2, 3), 16), tonumber(c:sub(4, 5), 16), tonumber(c:sub(6, 7), 16)
    if math.max(r, g, b) < 80 then return nil end
    return c:lower()
end
