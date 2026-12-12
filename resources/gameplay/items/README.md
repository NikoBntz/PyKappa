# Inventory Item Sprites

The inventory panel renders each minigame item as a framed slot. Icons are
optional; items without one show a dimmed initial as a placeholder.

## Wiring a sprite

1. Drop the art at `res://sprites/Map_Sprites/gui/items/<item_id>.png`, for
   example `sprites/Map_Sprites/gui/items/garlic.png`.
2. Open the item resource in `resources/gameplay/items/` and assign the
   `Icon` field to that texture.
3. If the sprite lives inside a spritesheet, also set `Icon Region` to the
   pixel rectangle for that cell. Empty regions use the whole texture.

The slot draws a 32x32 area with nearest-neighbour filtering, so source art
looks sharpest at 32x32 (or an integer multiple) on the 480x270 base
resolution. The icon is letterboxed to keep its aspect ratio.
