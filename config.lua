Config = {
    MaxLength    = 120,     -- characters in one scene (10 to 150)
    PerPlayer    = 3,       -- scenes one character may have up at once
    Lifetime     = 1440,    -- the longest a scene may stay, in minutes (players pick up to this)
    Permanent    = true,    -- players may also put a scene up for good (it stays until removed)
    DrawDistance = 10.0,    -- metres a scene is seen from (with line of sight)
    Reach        = 6.0,     -- metres from the player a scene may be placed
    Size         = 1.0,     -- the text's size in the world
    Colors       = true,    -- players may pick the text's colour (else every scene is white)
    BannedWords  = {},      -- words and phrases a scene may not hold (server only)
    AreaMax      = 5,       -- at most this many scenes within AreaRadius of each other (0: no limit)
    AreaRadius   = 10.0,    -- metres
    HistoryDays  = 14,      -- days /w → Scenes keeps the history of placed, edited and removed scenes
    OpenKey      = '',      -- default key for "Scenes: open the panel" ('' = none; players bind it in Key Bindings → FiveM)
}
