-- luacheck settings: https://luacheck.readthedocs.io
-- Run with .\scripts\check.ps1 (or just `luacheck .` in this folder).
std = "lua51"
max_line_length = false
codes = true

exclude_files = { ".release/", ".luacheckrc", "Libs/" } -- (Libs: bundled libraries, not ours)

ignore = {
	"212/self", -- unused self in methods
	"212/_.*", -- arguments named _ or _x are unused on purpose
	"211/_.*",
}

-- The unit tests run under busted, outside the game
files["spec/"] = { std = "+busted" }

-- Globals this addon defines
globals = {
	"WhirkasMacroManagerDB", -- saved variables
	"SLASH_WHIRKASMACROMANAGER1",
	"SLASH_WHIRKASMACROMANAGER2",
	"SlashCmdList",
}

-- The game's API the addon reads (add new ones here as they're used)
read_globals = {
	-- Lua extras the game adds
	"date", "time", "strtrim",

	-- Namespaces and tables
	"LibStub", "C_Timer", "C_ChatInfo", "C_GuildInfo", "C_FriendList", "Enum", "Settings",

	-- Frames and UI
	"CreateFrame", "UIParent", "GameTooltip", "GameTooltip_Hide", "ChatFontNormal",
	"InterfaceOptions_AddCategory",
	"YES", "NO", "OKAY", "ACCEPT", "DECLINE", "CLOSE", "CANCEL",

	-- Macros
	"GetNumMacros", "GetMacroInfo", "CreateMacro", "EditMacro", "DeleteMacro",
	"MAX_ACCOUNT_MACROS", "MAX_CHARACTER_MACROS", "InCombatLockdown",

	-- Players, groups, addon messages
	"UnitName", "UnitIsPlayer", "GetRealmName", "GetNormalizedRealmName", "Ambiguate",
	"UnitInParty", "UnitInRaid", "IsInGroup", "IsInRaid", "IsInGuild",
	"SendAddonMessage", "RegisterAddonMessagePrefix", "GetTime",
}
