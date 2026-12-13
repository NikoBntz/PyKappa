# Inventory UI TDD Evidence

## Source plan

`/home/niko/.copilot/session-state/ab221f96-212e-4ee6-b663-1e40b7568307/plan.md`

## User journeys

- Open the inventory in city, house, or duel; see configured items and current counts.
- Pause gameplay while the panel is open; close with B or Escape and restore gameplay.
- Use an owned item only from a minigame's own item row; the inventory panel is read-only.
- Keep B available to the alphabet-key music minigame.

## Test evidence

| Guarantee | Test | Result |
|---|---|---|
| City mounts the shared inventory, shows counts, and pauses/resumes via B and Escape | `_test_city_inventory_panel` in `tests/gameplay/inventory_ui_test.gd` | PASS |
| House mounts the shared inventory panel and starts it closed | `_test_house_pickups_and_no_house_use` | PASS |
| House item pickups render their assigned sprite in the world instead of an initials marker | `_test_house_pickups_and_no_house_use` | PASS |
| Collected pickups hide and disable collision, reject duplicate pickup, then restore visibility/collision and stock on respawn | `_test_pickup_respawn` | PASS |
| Inventory cards never mount a use button; item use stays inside minigames | `_test_inventory_list`, `_test_duel_panel_view_only` | PASS |
| Duel defense row keeps its usable item buttons outside the panel | `_test_duel_panel_view_only` | PASS |
| House minigame input keeps B when the inventory toggle is disabled | `_test_toggle_disabled_during_music_battle` | PASS |
| The persistent `B: INVENTARIO` hint is absent while B/Escape controls still work | `_test_city_inventory_panel` | PASS |
| Every configured item renders a framed icon slot; unowned items stay listed but dimmed; missing sprites show a placeholder | `_test_inventory_slots` | PASS |
| An assigned item `icon` texture renders inside the slot | `_test_inventory_slots` | PASS |
| Each item effect/target produces readable Spanish copy with clean number formatting | `_test_item_descriptions` | PASS |
| Focusing an item card shows a tooltip with name, effect, target, and stock; focusing close hides it | `_test_inventory_tooltip` | PASS |

## RED/GREEN

- RED: `godot --headless --path . --script tests/gameplay/inventory_ui_test.gd` failed with `The city should mount the shared inventory panel.`
- RED: after adding the sprite assertion, the same test failed with `The inventory panel should use a framed texture from the supplied GUI sheet.`
- RED: the toggle-hint assertion failed with `The persistent B: INVENTARIO hint should not be displayed.`
- GREEN: the same command printed `Inventory minigame tests passed.` and exited 0.
- GREEN: `_test_inventory_slots` covers framed slots, dimmed unowned items, placeholder initials, and assigned icon textures inside the same suite.
- GREEN: `godot --headless --path . --editor --quit` exited 0.
- GREEN: `godot --headless --path . --script tests/gameplay/tintin_playability_test.gd` printed `Tintín playability tests passed.` and exited 0.
- GREEN: `godot --headless --path . --script tests/gameplay/day_night_flow_test.gd` printed `Day/night flow tests passed.` and exited 0.

## Coverage and known gaps

No coverage runner or coverage configuration exists for these Godot `SceneTree` tests, so no percentage is reported. Tests cover panel mounting, sprite-sheet use, stock display, read-only cards, pause/resume, and minigame key protection. Test runs still print an invalid audio UID fallback and ObjectDB cleanup diagnostics; they exit successfully.
