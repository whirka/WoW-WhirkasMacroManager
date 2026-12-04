-- Whirka's Macro Manager: default settings. Saved data (WhirkasMacroManagerDB, shared by all
-- your characters) starts from these; change them in game with /mm.

local _, ns = ...

ns.DEFAULTS = {
	-- Back up at login and logout, when the macros changed since the last
	-- backup of this character
	autoBackup = true,
	-- Automatic backups kept per character (the oldest go first). Backups made
	-- by hand, or marked "keep", are never dropped.
	keepAutoBackups = 10,
	-- Whose offers to send you macros you're asked about: "anyone", "known"
	-- (friends, guild and group) or "nobody" (declined without asking)
	acceptFrom = "anyone",

	-- Newest first: { time, kind, label, char, account, character, fingerprint, macros }
	backups = {},
	-- Macros other players sent, waiting to be reviewed. Newest first:
	-- { from, time, text (the export string), count, names }
	inbox = {},
	-- Named sets of macros, saved to load later: { name, time, macros }
	sets = {},
	-- Macros moved out of the game's list to free slots, waiting to be put
	-- back: { name, icon, body, scope, time, char }
	storage = {},
	log = {},
}

-- Lists: filled from the defaults only when missing, never merged
ns.LIST_KEYS = { backups = true, inbox = true, sets = true, storage = true, log = true }
