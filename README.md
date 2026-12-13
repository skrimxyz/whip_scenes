# whip_scenes

RP scenes for the [WHIP](https://whipfx.net) FiveM framework: a short text placed where the player looks, seen in the
world by everyone near it.

- **`/scene`**, or a key of your own, opens the panel. Write up to 3 lines, then place the text where you look.
  - **Facing you** (turns to every viewer) or **on the surface** (lies on a wall, floor or table like a sticker).
    Press `Tab` to switch.
  - 15 fonts, 14 backgrounds (paper, note, tape, police tape, cardboard, receipt, wood, chalk, screen and more), text
    colour, bold / italic / underline, left / centre / right, small / medium / large.
  - How long it stays: 1 h, 6 h, 12 h, 24 h or permanent (each limited by the settings).
- **Edit a scene**: look at one of your own scenes and click it to change its text or look, or remove it.
- **Report**: look at someone else's scene and say what is wrong with it. Staff are told.
- Scenes are saved in the database and survive restarts until they run out.
- Only players in the same routing bucket see a scene, so apartments and instances keep their own.
- Scenes are drawn only with line of sight, so walls hide them.
- Cheap on resources: one small browser paints every scene on screen into one texture, and it is closed when no scene
  is near. Nothing runs per frame while no scene is near and the panel is shut.

## Requirements

- [whip_core](https://github.com/WHIPFX/whip_core) 1.6 or newer (tested on 1.6.3). No changes to whip_core are needed.
- oxmysql, started before WHIP, as WHIP already needs.
- OneSync, as WHIP already needs.

## Install

1. Put the `whip_scenes` folder in your `resources` folder.
2. Add it to `server.cfg` after WHIP's own resources:
   ```
   ensure whip_scenes
   ```
3. The database tables (`whip_scenes`, `whip_scenes_reports`, `whip_scenes_log`) are created by themselves on first
   start. There is no SQL to import.

## Settings

`/whip` → Settings → **Scenes**:

| Group | Setting | Default |
|---|---|---|
| Players | Longest scene (characters) | 120 |
| | Scenes per character | 3 |
| | Longest lifetime (minutes) | 1440 |
| | Permanent scenes | on |
| | Coloured text | on |
| Moderation | Banned words | none |
| | Scenes per area / area radius | 5 within 10 m |
| | Keep history for (days) | 14 |
| In the world | Seen from (metres) | 10 |
| | Placing reach (metres) | 6 |
| | Text size | 1.0 |

The same defaults are in `config.lua`.

## Staff

- **`/w` → Scenes** (needs the `whip.devtools` ace): every scene that is up, who placed it and where, and its
  reports.
  - Teleport to a scene, remove it, or remove all of one player's scenes.
  - Clear a scene's reports.
  - **History**: what was placed, edited, removed or ran out, kept for the days set above.
- **Scene moderator** permission (`whip_scenes.manage`): told in game when a scene is reported, and not held to the
  scenes-per-area limit.

## Keys

To open the panel with a key, bind **Scenes: open the panel** in Settings → Key Bindings → FiveM. It has no key by
default; a server can give it one with `OpenKey` in `config.lua` (players who already bound it keep theirs).

| While placing | |
|---|---|
| `Click` | place |
| `Tab` | facing you / on the surface |
| `Shift` | show or hide the cursor |
| `Esc` | cancel |

In the panel: `Enter` saves, `Shift+Enter` starts a new line, `Ctrl+B / I / U` for bold, italic and underline.

## Credits

Barlow Condensed 800 Italic (`html/fonts`) is © The Barlow Project Authors, under the SIL Open Font License 1.1
(`html/fonts/OFL-BarlowCondensed.txt`). The other fonts come from whip_core or Windows.
