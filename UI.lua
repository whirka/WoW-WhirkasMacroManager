-- Whirka's Macro Manager: the main window (/mm) with its tabs: Macros (tick macros to
-- export or send), Backups, Inbox and Settings. Also the send dialog, and an
-- entry under Options > AddOns that opens the window.

local _, ns = ...
local Logic, W = ns.Logic, ns.W

local win, current
local tabs, pages, refreshers = {}, {}, {}

local TABS = {
	{ key = "macros", label = "Macros" },
	{ key = "backups", label = "Backups" },
	{ key = "inbox", label = "Inbox" },
	{ key = "settings", label = "Settings" },
}

-- Ticked macros, by scope, name and text (indexes change as macros do)
local ticked = {}
local function Key(m) return m.scope .. "\1" .. m.name .. "\1" .. m.body end

function ns.TickedMacros()
	local out = {}
	for _, m in ipairs(ns.AllMacros()) do
		if ticked[Key(m)] then table.insert(out, m) end
	end
	return out
end

local function Footer(page, buttons)
	local prev
	for _, spec in ipairs(buttons) do
		local b = W.Button(page, spec[1], spec[2], spec[3])
		if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("BOTTOMLEFT", 4, 4) end
		if spec[4] then W.Tooltip(b, spec[1], spec[4]) end
		prev = b
	end
end

-- Macros tab ------------------------------------------------------------------

local function MakeMacrosPage(page)
	local count = W.Label(page, nil, "GameFontHighlightSmall")
	local list = W.List(page, "WhirkasMacroManagerMacroList", 26, true)
	list.scroll:SetPoint("TOPLEFT", 4, -30)
	list.scroll:SetPoint("BOTTOMRIGHT", -26, 34)

	local all = W.Button(page, "Tick all", 90, function()
		for _, m in ipairs(ns.AllMacros()) do ticked[Key(m)] = true end
		ns.RefreshWindow()
	end)
	all:SetPoint("TOPLEFT", 4, -2)
	local none = W.Button(page, "Untick all", 90, function()
		ticked = {}
		ns.RefreshWindow()
	end)
	none:SetPoint("LEFT", all, "RIGHT", 6, 0)
	count:SetPoint("LEFT", none, "RIGHT", 12, 0)
	count:SetPoint("RIGHT", page, "RIGHT", -8, 0)

	Footer(page, {
		{ "Export", 110, function() ns.ShowExportText(ns.TickedMacros(), "Your ticked macros") end,
			"The ticked macros as text, to copy and keep or share." },
		{ "Send...", 110, function() ns.OpenSend() end,
			"Send the ticked macros to a player, your party, raid or guild. They need Whirka's Macro Manager, and are asked first." },
		{ "Import...", 110, function() ns.ShowImportText() end,
			"Paste macros someone exported. You review them before anything changes." },
		{ "Back up now", 120, function() ns.BackupNow() end,
			"Save a copy of all your macros now. Backups made this way are kept until you delete them." },
	})

	table.insert(refreshers.macros, function()
		local now = ns.ReadMacros()
		local n = 0
		list:SetData(ns.AllMacros(now), function(row, m)
			local key = Key(m)
			if ticked[key] then n = n + 1 end
			row.check:SetChecked(ticked[key] and true or false)
			local function Toggle()
				ticked[key] = not ticked[key] or nil
				ns.RefreshWindow()
			end
			row.check:SetScript("OnClick", Toggle)
			row:SetScript("OnClick", Toggle)
			row.icon:SetTexture(W.IconPath(m.icon))
			row.name:SetText(Logic.Plain(m.name))
			row.tag:SetText(m.scope == "character" and "Character" or "Account")
			row.detail:SetText(Logic.Plain(Logic.FirstLine(m.body)))
			row:SetScript("OnEnter", function(self) W.MacroTooltip(self, m) end)
			row:SetScript("OnLeave", GameTooltip_Hide)
		end)
		local limits = ns.MacroLimits()
		count:SetText(("%d ticked.   Account: %d / %d   Character: %d / %d"):format(
			n, #now.account, limits.account, #now.character, limits.character))
	end)
end

-- Backups tab -----------------------------------------------------------------

local function MakeBackupsPage(page)
	local chosen
	local note = W.Label(page, nil, "GameFontHighlightSmall")
	note:SetPoint("TOPLEFT", 6, -6)
	note:SetPoint("RIGHT", page, "RIGHT", -8, 0)
	local list = W.List(page, "WhirkasMacroManagerBackupList", 26, false)
	list.scroll:SetPoint("TOPLEFT", 4, -30)
	list.scroll:SetPoint("BOTTOMRIGHT", -26, 34)

	local function Need()
		if not chosen then ns.Print("Click a backup in the list first.") end
		return chosen
	end
	Footer(page, {
		{ "Back up now", 120, function() ns.BackupNow() end },
		{ "Restore...", 110, function()
			if not Need() then return end
			local b = chosen
			local title = "Restore the backup from " .. ns.BackupTitle(b)
			if b.char ~= ns.CharKey() then
				title = title .. "\n|cffff8000Made on another character: its character macros go to this one.|r"
			end
			ns.Review(b.macros, { title = title, restore = true })
		end, "Look over the backup's macros and put them back. Yours are backed up first." },
		{ "Export", 90, function()
			if Need() then ns.ShowExportText(chosen.macros, "Backup from " .. ns.BackupTitle(chosen)) end
		end, "The backup as text, to copy and keep somewhere else." },
		{ "Keep", 80, function()
			if not Need() then return end
			chosen.kind = "manual"
			ns.RefreshWindow()
		end, "Keep this backup until you delete it (automatic backups are dropped as new ones are made)." },
		{ "Delete", 90, function()
			if not Need() then return end
			local b = chosen
			ns.ConfirmYesNo("Delete the backup from " .. ns.BackupTitle(b) .. "?", function()
				if chosen == b then chosen = nil end
				ns.DeleteBackup(b)
			end)
		end },
	})

	table.insert(refreshers.backups, function()
		local backups = ns.db.backups
		note:SetText(#backups == 0 and "No backups yet. Whirka's Macro Manager backs up your macros at login and logout when they've changed, and before every import." or
			("Click a backup, then choose what to do with it. Automatic backups: the last %d per character are kept."):format(ns.db.keepAutoBackups))
		local still = false
		list:SetData(backups, function(row, b)
			if b == chosen then
				still = true
				row.selected:Show()
			end
			row.icon:SetTexture("Interface\\Icons\\INV_Misc_Book_09")
			row.name:SetText(date("%b %d %H:%M", b.time))
			row.tag:SetText(ns.BACKUP_KIND_TEXT[b.kind] or b.kind)
			row.detail:SetText(("%s: %d account, %d character%s"):format(b.char or "?", b.account or 0, b.character or 0,
				b.label and (" (" .. Logic.Plain(b.label) .. ")") or ""))
			row:SetScript("OnClick", function()
				chosen = b
				ns.RefreshWindow()
			end)
			row:SetScript("OnEnter", nil)
		end)
		if not still then chosen = nil end
	end)
end

-- Inbox tab -------------------------------------------------------------------

local function MakeInboxPage(page)
	local chosen
	local note = W.Label(page, nil, "GameFontHighlightSmall")
	note:SetPoint("TOPLEFT", 6, -6)
	note:SetPoint("RIGHT", page, "RIGHT", -8, 0)
	local list = W.List(page, "WhirkasMacroManagerInboxList", 26, false)
	list.scroll:SetPoint("TOPLEFT", 4, -30)
	list.scroll:SetPoint("BOTTOMRIGHT", -26, 34)

	local function Need()
		if not chosen then ns.Print("Click an entry in the inbox first.") end
		return chosen
	end
	Footer(page, {
		{ "Review and import...", 160, function()
			if not Need() then return end
			local item = chosen
			local macros, err = ns.Codec.Decode(item.text)
			if not macros then return ns.Print("Those macros can't be read (%s).", err) end
			ns.Review(macros, {
				title = ("From %s, %s"):format(item.from, date("%b %d %H:%M", item.time)),
				onDone = function() ns.RemoveFromInbox(item) end,
			})
		end, "Look the macros over and choose which to import. Once imported they leave the inbox." },
		{ "Export", 90, function()
			if not Need() then return end
			local macros = ns.Codec.Decode(chosen.text)
			if macros then ns.ShowExportText(macros, "From " .. chosen.from) end
		end },
		{ "Delete", 90, function()
			if Need() then ns.RemoveFromInbox(chosen) end
		end },
	})

	table.insert(refreshers.inbox, function()
		local inbox = ns.db.inbox
		note:SetText(#inbox == 0 and "Macros other players send you arrive here. Nothing is added to your macros until you review and import them." or
			"Click an entry, then Review and import.")
		local still = false
		list:SetData(inbox, function(row, item)
			if item == chosen then
				still = true
				row.selected:Show()
			end
			row.icon:SetTexture("Interface\\Icons\\INV_Letter_15")
			row.name:SetText(item.from)
			row.tag:SetText(date("%b %d %H:%M", item.time))
			row.detail:SetText(("%d macro%s: %s"):format(item.count, ns.S(item.count), Logic.Plain(item.names)))
			row:SetScript("OnClick", function()
				chosen = item
				ns.RefreshWindow()
			end)
			row:SetScript("OnEnter", nil)
		end)
		if not still then chosen = nil end
	end)
end

-- Settings tab ----------------------------------------------------------------

local KEEP_VALUES = { 3, 5, 10, 20, 50 }
local KEEP_TEXT = {}
for _, n in ipairs(KEEP_VALUES) do KEEP_TEXT[n] = tostring(n) end
local ACCEPT_VALUES = { "anyone", "known", "nobody" }
local ACCEPT_TEXT = { anyone = "Anyone (you're asked)", known = "Friends, guild, group", nobody = "Nobody" }

local function MakeSettingsPage(page)
	local y = -10
	local auto = W.Check(page, "Back up my macros at login and logout, when they've changed", function(on)
		ns.db.autoBackup = on
	end)
	auto:SetPoint("TOPLEFT", 8, y)
	y = y - 36

	local function Row(label, tip, values, texts, key)
		local fs = W.Label(page, label)
		fs:SetPoint("TOPLEFT", 14, y - 4)
		local b = W.Cycle(page, 200, values, texts,
			function() return ns.db[key] end,
			function(v) ns.db[key] = v; ns.RefreshWindow() end)
		b:SetPoint("TOPLEFT", 300, y)
		W.Tooltip(b, label, tip .. "\n\nClick to change.")
		y = y - 32
		return b
	end
	local keep = Row("Automatic backups to keep, per character:",
		"The oldest automatic backups go as new ones are made. Backups you made by hand, or marked Keep, stay until you delete them.",
		KEEP_VALUES, KEEP_TEXT, "keepAutoBackups")
	local accept = Row("Offers to send me macros, from:",
		"Who can offer you macros. You're always asked before anything is received, and received macros wait in your inbox until you import them. Offers from anyone else are declined without asking.",
		ACCEPT_VALUES, ACCEPT_TEXT, "acceptFrom")

	local help = W.Label(page, nil, "GameFontHighlightSmall")
	help:SetPoint("TOPLEFT", 14, y - 10)
	help:SetPoint("RIGHT", page, "RIGHT", -14, 0)
	help:SetSpacing(3)
	help:SetText("Commands: /mm (this window), /mm backup, /mm export, /mm import, /mm send <player>, /mm inbox, /mm log.\n\n" ..
		"Sending needs the other player to have Whirka's Macro Manager too. Anyone can import an export string, wherever you share it.\n\n" ..
		"Backups and settings are shared by all your characters.")

	table.insert(refreshers.settings, function()
		auto:SetChecked(ns.db.autoBackup and true or false)
		keep.Refresh()
		accept.Refresh()
	end)
end

-- Window ----------------------------------------------------------------------

local function ShowTab(key)
	current = key
	for k, page in pairs(pages) do
		if k == key then page:Show() else page:Hide() end
	end
	for k, b in pairs(tabs) do
		if k == key then b:LockHighlight() else b:UnlockHighlight() end
	end
	for _, fn in ipairs(refreshers[key]) do fn() end
end

local function MakeWindow()
	win = W.Window("WhirkasMacroManagerWindow", "Whirka's Macro Manager", 720, 520)
	local makers = { macros = MakeMacrosPage, backups = MakeBackupsPage, inbox = MakeInboxPage, settings = MakeSettingsPage }
	for i, t in ipairs(TABS) do
		local b = W.Button(win, t.label, 110, function() ShowTab(t.key) end)
		b:SetPoint("TOPLEFT", 14 + (i - 1) * 114, -30)
		tabs[t.key] = b
		local page = CreateFrame("Frame", nil, win)
		page:SetPoint("TOPLEFT", 12, -58)
		page:SetPoint("BOTTOMRIGHT", -12, 10)
		page:Hide()
		pages[t.key] = page
		refreshers[t.key] = {}
		makers[t.key](page)
	end
	win:SetScript("OnShow", function() ShowTab(current or "macros") end)
end

function ns.RefreshWindow()
	if win and win:IsShown() and current then
		for _, fn in ipairs(refreshers[current]) do fn() end
	end
	local n = ns.db and #ns.db.inbox or 0
	if tabs.inbox then tabs.inbox:SetText(n > 0 and ("Inbox (%d)"):format(n) or "Inbox") end
end

function ns.ShowWindow(tab)
	if not win then MakeWindow() end
	current = tab or current or "macros"
	if win:IsShown() then ShowTab(current) else win:Show() end
	ns.RefreshWindow()
end

function ns.ToggleWindow()
	if win and win:IsShown() then win:Hide() else ns.ShowWindow() end
end

-- Send dialog -----------------------------------------------------------------

local WHERE = { "WHISPER", "PARTY", "RAID", "GUILD" }
local WHERE_TEXT = { WHISPER = "A player", PARTY = "My party", RAID = "My raid", GUILD = "My guild" }
local sendWin, sendLabel, sendWhere, sendName, sendTarget
local sendTo = "WHISPER"

local function SendNow()
	local macros = ns.TickedMacros()
	ns.SendMacros(macros, sendTo, sendTo == "WHISPER" and sendName:GetText() or nil)
	sendWin:Hide()
end

local function RefreshSend()
	sendWhere.Refresh()
	local n = #ns.TickedMacros()
	sendLabel:SetText(("Send %d macro%s to:"):format(n, ns.S(n)))
	if sendTo == "WHISPER" then
		sendName:Show()
		sendTarget:Show()
	else
		sendName:Hide()
		sendTarget:Hide()
	end
end

local function MakeSend()
	sendWin = W.Window("WhirkasMacroManagerSend", "Send macros", 380, 170)
	sendLabel = W.Label(sendWin)
	sendLabel:SetPoint("TOPLEFT", 18, -36)
	sendWhere = W.Cycle(sendWin, 140, WHERE, WHERE_TEXT,
		function() return sendTo end,
		function(v) sendTo = v; RefreshSend() end)
	sendWhere:SetPoint("TOPLEFT", 18, -60)

	sendName = CreateFrame("EditBox", "WhirkasMacroManagerSendName", sendWin, "InputBoxTemplate")
	sendName:SetSize(190, 22)
	sendName:SetPoint("TOPLEFT", 22, -94)
	sendName:SetAutoFocus(false)
	sendName:SetScript("OnEnterPressed", SendNow)
	sendName:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	sendTarget = W.Button(sendWin, "My target", 100, function()
		if not UnitIsPlayer("target") then return ns.Print("Target a player first.") end
		local name, realm = UnitName("target")
		sendName:SetText(realm and realm ~= "" and (name .. "-" .. realm) or name)
	end)
	sendTarget:SetPoint("LEFT", sendName, "RIGHT", 10, 0)

	local send = W.Button(sendWin, "Send", 100, SendNow)
	send:SetPoint("BOTTOMRIGHT", -16, 14)
	local cancel = W.Button(sendWin, CANCEL or "Cancel", 100, function() sendWin:Hide() end)
	cancel:SetPoint("RIGHT", send, "LEFT", -8, 0)
end

-- Opens the send dialog for the ticked macros (optionally with a name in it)
function ns.OpenSend(name)
	if #ns.TickedMacros() == 0 then
		return ns.Print("Tick the macros to send first, in the Macros tab (/mm).")
	end
	if not sendWin then MakeSend() end
	if name and name ~= "" then
		sendTo = "WHISPER"
		sendName:SetText(name)
	end
	sendWin:Show()
	RefreshSend()
	if sendTo == "WHISPER" and sendName:GetText() == "" then sendName:SetFocus() end
end

-- Keep the lists up to date -----------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("UPDATE_MACROS")
events:SetScript("OnEvent", function()
	ns.RefreshWindow()
	if ns.RefreshReview then ns.RefreshReview() end
end)

-- Options > AddOns ------------------------------------------------------------
-- Only a pointer to the window: opening the game's settings window from addon
-- code taints it (see Bag Bouncer), so /mm never does.

local panel = CreateFrame("Frame", "WhirkasMacroManagerOptionsPanel")
panel.name = "Whirka's Macro Manager"
local panelTitle = W.Label(panel, "Whirka's Macro Manager", "GameFontNormalLarge")
panelTitle:SetPoint("TOPLEFT", 16, -16)
local panelText = W.Label(panel, "Back up, export, import and share your macros. Everything is in Whirka's Macro Manager's own window: type /mm, or click below.")
panelText:SetPoint("TOPLEFT", panelTitle, "BOTTOMLEFT", 0, -10)
panelText:SetWidth(520)
local open = W.Button(panel, "Open Whirka's Macro Manager", 180, function() ns.ShowWindow() end)
open:SetPoint("TOPLEFT", panelText, "BOTTOMLEFT", 0, -14)

if Settings and Settings.RegisterCanvasLayoutCategory then
	local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
	Settings.RegisterAddOnCategory(category)
elseif InterfaceOptions_AddCategory then
	InterfaceOptions_AddCategory(panel)
end
