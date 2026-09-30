# Tien's Give Item

Project Zomboid B42 mod. The live code is under `Contents/mods/TienGiveItemMP/42/`. General engine findings (networking,
timed actions, vanilla Lua) go in `~/Zomboid/Workshop/ZomboidFixesB42/CLAUDE.md`; this file only holds the reasoning behind
this mod's code.

The Lua source has no comments on purpose. Non-obvious reasoning lives here; update this file when it changes.

## Files

- `shared/TienGiveItemMP_Core.lua`: constants, range and item checks, the duration formula, `Notify`.
- `shared/TimedActions/TienGiveItemAction.lua`: the timed action. Runs on the server in MP (`complete`), locally in single
  player (split screen).
- `client/TienGiveItemMP_ContextMenu.lua`: the Give entries (`OnFillInventoryObjectContextMenu`), unequip + batching.
- `client/TienGiveItemMP_Notifications.lua`: halo notes from the server's `received` / `given` / `tooFar` commands.
- `client/TienGiveItemMP_Options.lua`: `PZAPI.ModOptions` (menu layout combo, two note tick boxes). Saved values are loaded
  by vanilla at `OnGameStart` (`LoadMainScreenPanelIngame` → `MainOptions:create` → `addModOptionsPanel` → `load`).
- `media/sandbox-options.txt`: `TienGiveItemMP.GiveDistance` (1-10, default 2).

## How a give works

- One `TienGiveItemAction` per batch, `new(character, receiver, items)` where `items` is a Java `ArrayList`. A server-run
  action's `new` arguments are sent by parameter name (`NetTimedAction.set`) and `PZNetKahluaTableImpl` can send an
  `ArrayList` of one value type (type 26), so the whole batch travels as real items; ones the server cannot find are
  dropped from the list on arrival.
- **Duration** = vanilla main inventory → floor: `50 * min(weight, 3) * 0.1`, x0.5 Dexterous, x2 All Thumbs or awkward
  gloves, 1 with instant actions; the batch takes its heaviest item's time. This is the same formula as
  `ISDropWorldItemAction:getDuration` and Java `Transaction.getDuration` for a PlayerInventory → floor transaction.
  `adjustMaxTime` is the identity because vanilla MP transfers are timed by Java, which never applies the moodle and
  hand-pain factors.
- **Batches** copy `ISInventoryTransferAction:checkQueueList`: items of one full type weighing <= 0.1 (rounded to 3
  places) share a batch of up to 20; anything heavier is its own action. Grouping is by type across the whole selection.
- **Unequip first**, like `ISInventoryPaneContextMenu.dropItem`: `removeAttachedItem` locally, `ISUnequipAction(..., 1,
  "drop")` for hand items (near instant), `ISUnequipAction(..., 50)` for worn ones. All unequips are queued before the
  first give. `complete` still runs `ISTransferAction:removeItemOnCharacter` on the server as a safety net.
- **Server move** (`complete`): re-checks the receiver (alive, not an animal, not the giver) and range with
  `SERVER_SLACK` (the server's positions trail the clients'), then per item that is still giftable and still anywhere in the
  giver's inventory tree: `DoRemoveItem` + `sendRemoveItemFromContainer` on its container, then either
  `AddItem` + `sendAddItemToContainer` into the receiver's main inventory when `hasRoomFor(receiver, item)` (the hard
  capacity, 50 for a player; unlimited carry counts as empty), or onto the floor. `GameServer.sendAdd/RemoveItem...` for a
  container whose `getCharacter()` is a player (bags in the inventory too) go to that player's client only, which is
  exactly who needs them.
- **Floor**: the receiver's square, or the vehicle door square when seated (as vanilla's drop from a vehicle), else a
  neighbour that `ISTransferAction:canDropOnFloor` accepts and whose floor holds < 50 weight (vanilla `floorHasRoomFor`,
  including its "one item over 50" hack), else the base square anyway. Dropped like `ISDropWorldItemAction:complete`:
  `AddWorldInventoryItem(..., false)`, `setIgnoreRemoveSandbox(true)`, `transmitCompleteItemToClients`, and an `IsoRadio`
  object for radios. If no square exists at all the item stays with the giver.
- **isValid** (client only) keeps checking receiver and range (`CLIENT_SLACK`) for the whole action, but checks that the
  items are still carried only before `start`: the server's item-removal packets can arrive before the action's Done, and
  a false `isValid` then would stop the action and reset the rest of the queue.
- `stopOnWalk = false`, `stopOnRun = true`, the same as vanilla main inventory → floor. The anim is `Loot` at waist height,
  or `DropWhileMoving` when moving.

## Menu

- Only items in the player's own inventory tree (`container:isInCharacterInventory`), not favorited, not corpses, animals,
  force-drop heavy items, or lit candles/lanterns (vanilla replaces those with a new item when they are put out, so a queued
  give would lose track of them).
- Receivers: `getOnlinePlayers()` plus the local split-screen players, deduplicated; same floor, within `GiveDistance`
  tiles on both axes (vanilla Trade's rule, `ISWorldObjectContextMenuLogic`: `|dx| > 2 or |dy| > 2` greys it out);
  invisible players only for roles with `SeesInvisiblePlayers` (also vanilla's rule). Names are
  `getDisguisedDisplayName()`, as the vanilla Trade entry. Sorted nearest first. No receivers, no entry.
- Entries go right after vanilla's Drop (`insertOptionAfter`, appended when Drop is absent).

## Notes

- The server sends one command per batch to each side; the client gathers them per (local player, kind, other player)
  for 1 s after the last one and shows one halo line (plus a red one for items that fell to the floor). Item names are
  resolved on the client (`getItemNameFromFullType`) so they follow the client's language; `fullType` is `""` for a mixed
  batch. The other player's name is re-read locally by online ID, falling back to the server's `getDisplayName()`.
- In single player `sendServerCommand` does nothing, so `Notify` calls `TienGiveItemMP.OnNotify` directly.
- Every give is printed to the server console: `[TienGiveItemMP] <giver> gave <types> to <receiver> (<n> dropped ...)`.

## Testing alone

`scripts/mptest.sh` runs a no-Steam dedicated server and two no-Steam clients on this Mac, each with its own
`-cachedir` under `~/ZomboidTest` (see the header of the script). Server: `admin` / `admin`; clients connect to
127.0.0.1:16261. The server boots with the mod (checked 2026-09-30 on 42.21.0); the `AdvancedAnimator ...
NoSuchFileException .../AnimSets|actiongroups` and `ZipBackup ... Is a directory` errors at start are noise from the
symlinked mod folder having no animation folders, not problems with the mod.

## Art

`scripts/make_art.py` builds `42/icon.png` (128), `42/poster.png` and `preview.png` (512) from the game's own UI images:
the gift box of the "thank you" emote (`media/ui/emotes/thankyou.png`, 64 px pixel art, so it is scaled by whole
factors with nearest-neighbour to stay crisp) and the players icon of the server browser
(`media/ui/MP/mp_ui_playerCount.png`) on a green badge. Rerun it after a game update changes those images.
