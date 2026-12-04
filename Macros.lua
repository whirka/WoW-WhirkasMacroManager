-- Whirka's Macro Manager: reading and changing the game's macros.
--
-- Account macros are indexes 1..MAX_ACCOUNT_MACROS, character macros come
-- after. The game keeps each kind sorted by name, so indexes shift whenever a
-- macro is created, renamed or deleted: never keep an index, find the macro
-- again by name (and text) before each change.

local _, ns = ...

-- Shows the macro's spell icon, as the game's "?" icon does
local DEFAULT_ICON = "INV_Misc_QuestionMark"

function ns.MacroLimits()
	return { account = MAX_ACCOUNT_MACROS or 120, character = MAX_CHARACTER_MACROS or 18 }
end

-- { account = { macros }, character = { macros } }, each { name, icon, body,
-- scope, index }
function ns.ReadMacros()
	local limits = ns.MacroLimits()
	local numAccount, numCharacter = GetNumMacros()
	local out = { account = {}, character = {} }
	local function Add(scope, index)
		local name, icon, body = GetMacroInfo(index)
		if name then table.insert(out[scope], { name = name, icon = icon, body = body or "", scope = scope, index = index }) end
	end
	for i = 1, numAccount or 0 do Add("account", i) end
	for i = limits.account + 1, limits.account + (numCharacter or 0) do Add("character", i) end
	return out
end

-- Every macro in one list: account macros, then character macros
function ns.AllMacros(current)
	current = current or ns.ReadMacros()
	local all = {}
	for _, scope in ipairs(ns.Logic.SCOPES) do
		for _, m in ipairs(current[scope]) do table.insert(all, m) end
	end
	return all
end

-- The index of a macro by name. With `body`, one with that text is preferred;
-- with `strict` too, only one with that text will do.
local function FindMacro(scope, name, body, strict)
	local byName
	for _, m in ipairs(ns.ReadMacros()[scope]) do
		if m.name == name then
			if body == nil or m.body == body then return m.index end
			byName = byName or m.index
		end
	end
	if not strict then return byName end
end

-- Carries out a plan from Logic.PlanImport: deletes, then replacements, then
-- new macros. Returns { create, edit, delete, failed = { "name: why" } }, or
-- nil when macros can't be changed now (in combat).
function ns.ApplyPlan(plan)
	if InCombatLockdown() then
		ns.Print("Macros can't be changed in combat. Try again after the fight.")
		return nil
	end
	local done = { create = 0, edit = 0, delete = 0, failed = {} }
	local function Try(what, name, fn, ...)
		local ok, err = pcall(fn, ...)
		if ok then
			done[what] = done[what] + 1
		else
			table.insert(done.failed, ("%s: %s"):format(name, tostring(err)))
		end
	end
	for _, d in ipairs(plan.deletes) do
		-- Only the very macro planned for: if it changed since, it stays
		local index = FindMacro(d.scope, d.old.name, d.old.body, true)
		if index then Try("delete", d.old.name, DeleteMacro, index) end
	end
	for _, e in ipairs(plan.edits) do
		local index = FindMacro(e.scope, e.old.name, e.old.body)
		if index then
			Try("edit", e.macro.name, EditMacro, index, e.macro.name, e.macro.icon or e.old.icon or DEFAULT_ICON, e.macro.body)
		else
			table.insert(done.failed, ("%s: it's no longer there"):format(e.old.name))
		end
	end
	for _, c in ipairs(plan.creates) do
		Try("create", c.name, CreateMacro, c.name, c.macro.icon or DEFAULT_ICON, c.macro.body, c.scope == "character")
	end
	for _, f in ipairs(done.failed) do ns.Log("Couldn't change a macro: %s", f) end
	return done
end
