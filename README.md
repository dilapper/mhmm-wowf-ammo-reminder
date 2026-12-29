<img src="icon.png" alt="Mhmm Hunter Ammo Reminder icon" width="128">

# Mhmm Hunter Ammo Reminder

For Hunters who run out of ammo at the worst moment.

It shows nothing while your equipped ammo is at or above the threshold (default 200). When the count drops below it, an icon of your ammo appears with a pulsing green glow and the remaining count. If you have a bow, gun or crossbow equipped and no ammo at all, the icon shows with a count of 0.

While the icon is unlocked, a dimmed placeholder is always visible so you can position it.

## Install

Copy the `MhmmHunterAmmoReminder` folder into your `Interface/AddOns` directory.

## Options

Open the options panel from Esc > Options > AddOns > Mhmm Hunter Ammo Reminder, or with `/mhmmammo options`. You can set the warning threshold (10-2000), the icon scale from 0% to 200% (100% is the default), lock or unlock the position, and reset the position and scale. Changing the scale keeps the icon centred where it is. The icon has a border coloured by the ammo's rarity; untick **Show ammo rarity on the icon border** for a plain white border.

## Positioning

The icon starts unlocked. Drag it where you want it, then click **Lock position**.

| Command | Effect |
| --- | --- |
| `/mhmmammo unlock` | Unlock the icon so it can be dragged |
| `/mhmmammo lock` | Lock it in place |
| `/mhmmammo options` | Open the options panel |
| `/mhmmammo scale <0-200>` | Set icon scale in percent (100 = default) |
| `/mhmmammo threshold <n>` | Warn when ammo is below this number (default 200) |
| `/mhmmammo rarity [on\|off]` | Show or hide ammo rarity on the border (no argument toggles) |
| `/mhmmammo reset` | Reset position |
| `/mhmmammo test` | Force the icon visible and glowing (until reload) |
| `/mhmmammo status` | Print what the addon sees (for bug reports) |
| `/mhmmammo all` | Toggle between Hunter-only and all classes (for testing) |


A WoW Forever Addon created by and for the Mhmm Guild, developed using AI. These Addons are simple, lightweight and QOL.
