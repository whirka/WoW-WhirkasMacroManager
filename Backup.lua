-- Whirka's Macro Manager: backups of your macros, kept in the saved data.
--
-- Automatic: at login and logout, only when the macros changed since this
-- character's last backup; the oldest past `keepAutoBackups` are dropped.
-- Also automatic: one just before every import or restore, so it can be
-- undone. By hand: /mm backup or the Backups tab; never dropped.
-- Restoring goes through the review window (Review.lua) like any import.

local _, ns = ...
local Codec, Logic = ns.Codec, ns.Logic

local KIND_TEXT = { auto = "Automatic", manual = "Kept", before = "Before a change" }
ns.BACKUP_KIND_TEXT = KIND_TEXT

local function Snapshot()
	local current = ns.ReadMacros()
	local macros = {}
	for _, m in ipairs(ns.AllMacros(current)) do
		table.insert(macros, { name = m.name, icon = m.icon, body = m.body, scope = m.scope })
	end
	return macros, #current.account, #current.character
end

-- kind: "auto", "manual" (kept until deleted) or "before" (before an import)
function ns.TakeBackup(kind, label)
	local macros, account, character = Snapshot()
	local b = {
		time = time(), kind = kind, label = label, char = ns.CharKey(),
		account = account, character = character,
		fingerprint = Codec.Fingerprint(macros), macros = macros,
	}
	table.insert(ns.db.backups, 1, b)
	Logic.PruneBackups(ns.db.backups, b.char, ns.db.keepAutoBackups)
	ns.Log("Backup (%s): %d account and %d character macros", label or kind, account, character)
	if ns.RefreshWindow then ns.RefreshWindow() end
	return b
end

function ns.BackupNow(label)
	local b = ns.TakeBackup("manual", label or "Made by hand")
	ns.Print("Backed up %d account and %d character macro%s.", b.account, b.character, ns.S(b.character))
	return b
end

function ns.DeleteBackup(b)
	for i, x in ipairs(ns.db.backups) do
		if x == b then
			table.remove(ns.db.backups, i)
			break
		end
	end
	if ns.RefreshWindow then ns.RefreshWindow() end
end

-- A backup's name in messages: "Dec 03 18:58 (Whirka - Realm)"
function ns.BackupTitle(b)
	return ("%s (%s)"):format(date("%b %d %H:%M", b.time), b.char or "?")
end

-- Backs up when the macros changed since this character's last backup
local function AutoBackup(label)
	if not (ns.db and ns.db.autoBackup) then return end
	local macros = Snapshot()
	-- None at all: not loaded yet, or nothing to keep
	if #macros == 0 then return end
	local key = ns.CharKey()
	for _, b in ipairs(ns.db.backups) do
		if b.char == key then
			if b.fingerprint == Codec.Fingerprint(macros) then return end
			break
		end
	end
	ns.TakeBackup("auto", label)
end
ns.AutoBackup = AutoBackup

local loginDone = false
local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("PLAYER_LOGOUT")
events:SetScript("OnEvent", function(_, event)
	if event == "PLAYER_ENTERING_WORLD" and not loginDone then
		loginDone = true
		-- Macros may not be loaded the moment the world shows
		C_Timer.After(10, function() AutoBackup("At login") end)
	elseif event == "PLAYER_LOGOUT" then
		AutoBackup("At logout")
	end
end)
