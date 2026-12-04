-- Whirka's Macro Manager: storage (macros moved out of the game's list to
-- free slots) and sets (named groups of macros to load later). Both keep
-- copies in the saved data. Putting macros back into the game always goes
-- through the review window, like any import (Review.lua).

local _, ns = ...
local Logic = ns.Logic

local function Refresh()
	if ns.RefreshWindow then ns.RefreshWindow() end
end

local function Remove(list, items)
	local gone = {}
	for _, x in ipairs(items) do gone[x] = true end
	for i = #list, 1, -1 do
		if gone[list[i]] then table.remove(list, i) end
	end
end

-- Storage ---------------------------------------------------------------------

-- Moves macros into storage: copies are saved, then they're deleted from the
-- game (a backup is taken first). No questions: see MoveToStorage.
function ns.DoMoveToStorage(macros)
	if InCombatLockdown() then return ns.Print("Macros can't be changed in combat. Try again after the fight.") end
	ns.TakeBackup("before", "Before moving to storage")
	local plan = { creates = {}, edits = {}, deletes = {} }
	for _, m in ipairs(macros) do
		local kept = Logic.Keep(m)
		kept.time, kept.char = time(), ns.CharKey()
		table.insert(ns.db.storage, kept)
		table.insert(plan.deletes, { scope = m.scope, old = m })
	end
	local done = ns.ApplyPlan(plan)
	if not done then return end
	ns.Print("Moved %d macro%s to storage, freeing %d slot%s.%s", #macros, ns.S(#macros), done.delete, ns.S(done.delete),
		done.delete < #macros and " Some couldn't be removed from your macros (see /mm log); their copies are in storage anyway." or "")
	Refresh()
end

function ns.MoveToStorage(macros)
	if #macros == 0 then return ns.Print("Tick the macros to move first.") end
	ns.ConfirmYesNo(("Move %d macro%s to storage? They're kept by Whirka's Macro Manager and leave your macro list, freeing their slots.\n\nThey also leave your action bars: putting them back later doesn't put them back on your bars."):format(
		#macros, ns.S(#macros)), function() ns.DoMoveToStorage(macros) end)
end

-- Puts stored macros back, through the review window; those imported leave
-- storage
function ns.PutBack(stored)
	if #stored == 0 then return ns.Print("Tick the macros to put back first.") end
	ns.Review(stored, {
		title = ("Put back %d macro%s from storage"):format(#stored, ns.S(#stored)),
		onDone = function(imported)
			Remove(ns.db.storage, imported)
			Refresh()
		end,
	})
end

function ns.DeleteFromStorage(stored)
	if #stored == 0 then return ns.Print("Tick the macros to delete first.") end
	ns.ConfirmYesNo(("Delete %d stored macro%s for good? They're not in your macro list, so this is the last copy (unless a backup has them)."):format(
		#stored, ns.S(#stored)), function()
		Remove(ns.db.storage, stored)
		Refresh()
	end)
end

-- Sets ------------------------------------------------------------------------

-- Saves macros as a set (replacing a set of that name, when `replace`)
function ns.SaveSet(name, macros, replace)
	local existing, index = Logic.FindNamed(ns.db.sets, name)
	if existing and not replace then
		return ns.ConfirmYesNo(("You already have a set called %s. Replace it?"):format(Logic.Plain(existing.name)),
			function() ns.SaveSet(name, macros, true) end)
	end
	local set = { name = name, time = time(), macros = {} }
	for _, m in ipairs(macros) do table.insert(set.macros, Logic.Keep(m)) end
	if existing then ns.db.sets[index] = set else table.insert(ns.db.sets, set) end
	table.sort(ns.db.sets, function(a, b) return a.name:lower() < b.name:lower() end)
	ns.Print("Saved %d macro%s as the set %s.", #macros, ns.S(#macros), Logic.Plain(name))
	Refresh()
	return set
end

-- Asks for a name, then saves the macros as a set
function ns.AskSaveSet(macros)
	if #macros == 0 then return ns.Print("Tick the macros for the set first.") end
	ns.AskText(("Save these %d macro%s as a set. Name it:"):format(#macros, ns.S(#macros)), "", "Save",
		function(name) ns.SaveSet(name, macros) end)
end

-- Loads a set into your macros, through the review window. Macros of the
-- same name are replaced by default.
function ns.LoadSet(set)
	ns.Review(set.macros, { title = ("Load the set %s"):format(Logic.Plain(set.name)), conflict = "replace" })
end

function ns.DeleteSet(set)
	ns.ConfirmYesNo(("Delete the set %s? Your macros don't change."):format(Logic.Plain(set.name)), function()
		Remove(ns.db.sets, { set })
		Refresh()
	end)
end
