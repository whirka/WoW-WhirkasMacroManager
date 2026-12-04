**Summary (short description):**
Back up, export, import and share your macros. Automatic backups, copy-and-paste export strings, and sending macros straight to friends who have the addon.

---

# Whirka's Macro Manager

> ## ⚠️ Addon is in early development.
> Whirka's Macro Manager backs up your macros automatically and before every change it makes, so you can always restore them. Still, keep an eye on your macros after importing, and report anything odd.

Ever lost your macros to a reinstall, wanted to copy a friend's rotation macros, or set up the same macros on a new character for the tenth time? **Whirka's Macro Manager** keeps backups of your macros, turns them into text you can share anywhere, and sends them straight to other players who have the addon.

## Features

- **Automatic backups.** At login and logout, whenever your macros have changed. The last 10 per character are kept (you choose how many), and backups you make by hand stay until you delete them.
- **Restore** a whole backup or just the macros you pick. Optionally delete the macros the backup doesn't have, to get back exactly what you had.
- **Export** any of your macros, or a whole backup, as a single line of text. Paste it into a website, a file, or a message to a friend.
- **Import** an export string with `/mm import`: line breaks and text around it don't matter, and a damaged or cut-short string is caught before anything happens.
- **Search** your macros by name or text.
- **Sets:** save groups of macros under a name (your raid macros, your PvP ones...) and load them again with one click.
- **Storage beyond the game's limit:** move macros you don't need right now out of your macro list to free their slots, and put them back later.
- **Compare a backup with your macros now** before restoring: what changed, what's new, and what's only in yours. Hover over a macro to see both versions.
- **Send macros to other players** who have Whirka's Macro Manager: to one player, or to your party, raid or guild. They're asked first, and what they get waits in their inbox until they look it over.

## Safeguards

- **Look before you import.** Every import and restore shows what will happen: which macros are new, which you already have, and which would replace yours. With the same name, choose to keep both, replace yours, or skip it.
- **Backed up first.** Your macros are backed up just before every import or restore, so any change can be undone from the Backups tab.
- **Warns about scripts.** Macros that run scripts or click buttons for you (`/run`, `/script`, `/click`...) are flagged in orange. Hover over any macro to read it before importing.
- **You decide who can send you macros:** anyone (you're always asked), only friends, guild and group, or nobody.
- **Nothing runs on its own.** Received and pasted macros are only read, never run, and never added to your macros until you say so.

## Commands

| Command | What it does |
| --- | --- |
| `/mm` | Opens Whirka's Macro Manager |
| `/mm backup [name]` | Backs up your macros now |
| `/mm backups` | Your backups: restore, export, keep, delete |
| `/mm export` | All your macros as text to copy |
| `/mm import` | Paste macros someone exported |
| `/mm send [player]` | Sends the macros ticked in the window |
| `/mm storage` | Macros you moved out of your macro list |
| `/mm sets` | Your saved sets of macros |
| `/mm inbox` | Macros other players sent you |
| `/mm log` | What Whirka's Macro Manager did recently |

## Good to know

- **Sending needs Whirka's Macro Manager on both sides.** Export strings work with anyone who has the addon, wherever you share them.
- **Macros can't be changed during combat**: import or restore after the fight.
- **Backups and settings are shared by all your characters.** Account macros are in every backup; character macros belong to the character that made the backup, and restoring them on another character puts them on that one.
