# Bag taint

**The bug:** using an item from the SnugUX bags sometimes gets blocked:
`ADDON_ACTION_FORBIDDEN: SnugUX tried to call UseContainerItem()`.
It happens mostly in combat, it's intermittent, and it has hit every bag.

**Status (2026-12-13):** not fixed. Attempt 5 didn't stop it: it happened
again on 12/12 at 20:37, three days after (BugGrabber session 415, same
ContainerFrame.lua:1611 path, locals 4 and 6: probably bag 4, slot 6). Cause
unknown. The debug log (`modules/qol/debuglog.lua`, added 12/13) is on to
catch the next one.

## What we know

- Blizzard's right-click (`ContainerFrameItemButton_OnClick`, ContainerFrame.lua)
  reads values off the button you clicked before it uses the item:
  `isExtended`, then the bag ID from the parent and the slot from `GetID()`.
  If an addon wrote any of those, the click counts as the addon's, and
  `UseContainerItem` is blocked in combat.
- Taint log from 12/5: `Execution tainted by SnugUX while reading field
  slotIndex ... BankUtil_IsAccountBankDepositRefundable ... ContainerFrame.lua:1606`,
  then `UseContainerItem()` blocked at :1611.
- Bagnon and Baganator create their buttons the same way we do, with the
  same template and `SetID` from addon code. BetterBags on live retail
  had the same report in late 2026 and its fix was untested.

## Attempts

| # | Change | Result | In the code now |
|---|---|---|---|
| 1 | Pass bag and slot IDs to `CreateFrame` instead of `SetID` | Came back (12/5 log: slotIndex still tainted) | **No.** Reverted to plain `SetID` on 2026-12-13 |
| 2 | Borrow Blizzard's own slot buttons instead of ours | Still happened (12/9, bag 0 slot 1) | No. Reverted byte for byte |
| 3 | Set `combinedBags` CVar, and a keybind override for bag 5 (both part of 2) | Didn't help, and caused its own problems | No. Reverted |
| 4 | Theory: the bank panel's `bankType`, read on click, was tainted via our `OpenAllBags`/`CloseAllBags`. Removed the X button's `CloseAllBags` and `OpenAllBags` in Sort's `arrive()` | Refuted (`issecurevariable` said clean: `true nil`) | No. Both restored |
| 5 | Stop calling `button:UpdateExtended()` in `drawButton` (12/9). It saves `isExtended` on the button, and Blizzard's click reads it first | Came back 12/12 20:37 | **Yes**, `bags.lua` drawButton. Harmless to leave out; revisit once the log names the field |

Separate, but found the same way: the damage meter skin called Blizzard's
`UpdateStatusBarColor`, which saves a colour on the row. Saved by us, that
tainted the meter and made it error in big groups (specIconID). Now the
colour is copied by hand. **Kept**, `damagemeterskin.lua` skinRow.

## When it happens again

1. `/reload` right after, so the game writes `SnugUX.lua` (SavedVariables)
   and `Logs\taint.log`.
2. Note which item, which bag slot, and whether you were in combat.
3. The debug log's `blocked` entry lists every value on the clicked button
   that an addon wrote, and which addon. That names the field.
