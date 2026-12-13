SCENE_FONTS = { 'clean', 'condensed', 'poster', 'serif', 'typewriter', 'handwritten',
    'modern', 'soft', 'sport', 'signage', 'headline', 'marker', 'doodle', 'comic', 'elegant' }
SCENE_FONT_OK = {}
for _, key in ipairs(SCENE_FONTS) do SCENE_FONT_OK[key] = true end

SCENE_STYLE_MAX = 7

function SceneStyle(n)
    n = math.tointeger(tonumber(n) or 0)
    return n and n >= 0 and n <= SCENE_STYLE_MAX and n or 0
end

SCENE_LINES = 3

SCENE_ALIGNS = { 'center', 'left', 'right' }

function SceneAlign(a)
    return (a == 'left' or a == 'right') and a or 'center'
end
