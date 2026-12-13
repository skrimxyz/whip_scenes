SCENE_SIZES = { 'small', 'medium', 'large' }
SCENE_SIZE_SCALE = { small = 0.7, medium = 1.0, large = 1.4 }

SCENE_DURATIONS = { 60, 360, 720, 1440 }
SCENE_PERMANENT = -1

function SceneDurations()
    local most, out = math.max(1, math.floor(Config.Lifetime or 1440)), {}
    for _, m in ipairs(SCENE_DURATIONS) do
        if m < most then out[#out + 1] = m end
    end
    out[#out + 1] = most
    if Config.Permanent then out[#out + 1] = SCENE_PERMANENT end
    return out
end
