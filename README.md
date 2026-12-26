# Mhmm Ammo Reminder

For Hunters who run out of ammo at the worst moment.

It shows nothing while your equipped ammo is at or above the threshold (default 200). When the count drops below it, an icon of your ammo appears with a pulsing green glow and the remaining count. If you have a bow, gun or crossbow equipped and no ammo at all, the icon shows with a count of 0.

While the icon is unlocked, a dimmed placeholder is always visible so you can position it.

## Install

Copy the `ShowLowHunterAmmo` folder into your `Interface/AddOns` directory.

## Options

Open the options panel from Esc > Options > AddOns > Mhmm Ammo Reminder, or with `/sla options`. You can set the warning threshold (10-2000), the icon scale from 0% to 200% (100% is the default), lock or unlock the position, and reset the position and scale. Changing the scale keeps the icon centred where it is.

## Positioning

The icon starts unlocked. Drag it where you want it, then click **Lock position**.

| Command | Effect |
| --- | --- |
| `/sla unlock` | Unlock the icon so it can be dragged |
| `/sla lock` | Lock it in place |
| `/sla options` | Open the options panel |
| `/sla scale <0-200>` | Set icon scale in percent (100 = default) |
| `/sla threshold <n>` | Warn when ammo is below this number (default 200) |
| `/sla reset` | Reset position |
| `/sla test` | Force the icon visible and glowing (until reload) |
| `/sla status` | Print what the addon sees (for bug reports) |
| `/sla all` | Toggle between Hunter-only and all classes (for testing) |

`/ammo` also works as an alias.

A WoW Forever Addon created by and for the Mhmm Guild, developed using AI. These Addons are simple, lightweight and QOL.
