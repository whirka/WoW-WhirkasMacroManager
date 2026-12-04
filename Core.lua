-- Whirka's Macro Manager: saved data, messages, the /mm command and start-up. Reading
-- and changing macros is in Macros.lua, backups in Backup.lua, sending in
-- Comm.lua, the windows in Review.lua and UI.lua.

local ADDON, ns = ...
local Logic = ns.Logic
ns.TITLE = "Whirka's Macro Manager"
ns.COLOR = "|cffffcc66"

-- Messages --------------------------------------------------------------------

local MAX_LOG = 200

local function AddLog(line)
	local db = WhirkasMacroManagerDB
	if not db then return end
	db.log = db.log or {}
	table.insert(db.log, date("%H:%M:%S ") .. line)
	while #db.log > MAX_LOG do table.remove(db.log, 1) end
end

-- Printed in chat and saved (readable after a /reload)
function ns.Print(msg, ...)
	if select("#", ...) > 0 then msg = msg:format(...) end
	print(ns.COLOR .. "Whirka's Macro Manager:|r " .. msg)
	AddLog(msg)
end

-- Saved only, not printed
function ns.Log(msg, ...)
	if select("#", ...) > 0 then msg = msg:format(...) end
	AddLog("(log) " .. msg)
end

-- "s" when n isn't 1
function ns.S(n)
	return n == 1 and "" or "s"
end

-- Settings --------------------------------------------------------------------

local function InitDB()
	WhirkasMacroManagerDB = WhirkasMacroManagerDB or {}
	Logic.FillDefaults(WhirkasMacroManagerDB, ns.DEFAULTS, ns.LIST_KEYS)
	ns.db = WhirkasMacroManagerDB
end

-- The character, as backups name it: "Name - Realm"
function ns.CharKey()
	local name = UnitName("player") or "?"
	local realm = GetRealmName and GetRealmName() or ""
	return realm ~= "" and (name .. " - " .. realm) or name
end

-- /mm -------------------------------------------------------------------------

local HELP = {
	"|cffffff00/mm|r - open Whirka's Macro Manager",
	"|cffffff00/mm backup [name]|r - back up your macros now",
	"|cffffff00/mm backups|r - your backups (restore, export, delete)",
	"|cffffff00/mm export|r - all your macros as text to copy",
	"|cffffff00/mm import|r - paste macros someone exported",
	"|cffffff00/mm send [player]|r - send the macros ticked in /mm to a player",
	"|cffffff00/mm storage|r - macros you moved out of your macro list",
	"|cffffff00/mm sets|r - your saved sets of macros",
	"|cffffff00/mm inbox|r - macros other players sent you",
	"|cffffff00/mm log [number]|r - what Whirka's Macro Manager did recently (default: last 20)",
}

local function PrintLog(count)
	local log = ns.db.log or {}
	if #log == 0 then return ns.Print("The log is empty.") end
	print(ns.COLOR .. "Whirka's Macro Manager:|r recent activity (oldest first):")
	for i = math.max(1, #log - count + 1), #log do print("  " .. log[i]) end
end

SLASH_WHIRKASMACROMANAGER1 = "/mm"
SLASH_WHIRKASMACROMANAGER2 = "/wmm"
SlashCmdList.WHIRKASMACROMANAGER = function(msg)
	local cmd, rest = strtrim(msg or ""):match("^(%S*)%s*(.-)$")
	cmd = (cmd or ""):lower()
	if cmd == "" or cmd == "show" or cmd == "macros" then
		ns.ToggleWindow()
	elseif cmd == "backup" then
		ns.BackupNow(rest ~= "" and rest or nil)
	elseif cmd == "backups" or cmd == "restore" then
		ns.ShowWindow("backups")
	elseif cmd == "inbox" then
		ns.ShowWindow("inbox")
	elseif cmd == "storage" then
		ns.ShowWindow("storage")
	elseif cmd == "sets" or cmd == "set" then
		ns.ShowWindow("sets")
	elseif cmd == "export" then
		ns.ShowExportText(ns.AllMacros(), "All your macros")
	elseif cmd == "import" then
		ns.ShowImportText()
	elseif cmd == "send" then
		ns.ShowWindow("macros")
		ns.OpenSend(rest)
	elseif cmd == "log" then
		PrintLog(tonumber(rest) or 20)
	else
		for _, line in ipairs(HELP) do print(line) end
	end
end

-- Start -----------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("ADDON_LOADED")
events:SetScript("OnEvent", function(self, event, name)
	if event == "ADDON_LOADED" and name == ADDON then
		self:UnregisterEvent("ADDON_LOADED")
		InitDB()
		for _, fn in ipairs(ns.onLoad or {}) do fn() end
	end
end)

-- Other files register code to run once the saved data is loaded
function ns.OnLoad(fn)
	ns.onLoad = ns.onLoad or {}
	table.insert(ns.onLoad, fn)
end
