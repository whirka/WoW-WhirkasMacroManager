# Whirka's Macro Manager

## v0.2.0-beta

- Export strings are much smaller (typically 3 to 5 times), and sending macros to another player is that much faster. Strings exported with v0.1.0-beta still import.
- To send macros to each other, both players need this version or later.

## v0.1.0-beta

First beta.

- Automatic backups of your macros at login and logout, whenever they've changed (the last 10 per character are kept; choose how many in Settings). Back up by hand at any time with `/mm backup`: those are kept until you delete them.
- Restore a backup, all of it or just the macros you tick. Optionally delete macros the backup doesn't have, to get back exactly what you had.
- Export any macros, or a whole backup, as a text string to copy anywhere. Import one with `/mm import`.
- Send macros to another player who has Whirka's Macro Manager, or to your party, raid or guild. They're asked first, and what they receive waits in their inbox until they import it.
- Every import shows what will happen first: which macros are new, which you already have, and which would replace yours. With the same name, choose to keep both, replace yours, or skip it.
- Macros that run scripts or click buttons (`/run`, `/script`, `/click`...) are flagged before you import them.
- Your macros are backed up automatically before every import or restore, so you can always undo it.
- Choose who can offer you macros: anyone, only friends, guild and group, or nobody.
