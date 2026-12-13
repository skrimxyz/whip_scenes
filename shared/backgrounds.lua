SCENE_BACKGROUNDS = { 'dark', 'none', 'paper', 'note', 'tape', 'sign', 'chalk',
    'caution', 'police', 'cardboard', 'receipt', 'wood', 'danger', 'screen' }
SCENE_BACKGROUND_OK = {}
for _, key in ipairs(SCENE_BACKGROUNDS) do SCENE_BACKGROUND_OK[key] = true end

function SceneBackground(key)
    return SCENE_BACKGROUND_OK[key] and key or 'dark'
end
