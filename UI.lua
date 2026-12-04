-- Whirka's Macro Manager: the main window (/mm) with its tabs: Macros (tick
-- macros to export, send, save as a set or move to storage), Storage, Sets,
-- Backups, Inbox and Settings. Also the send dialog, and an entry under
-- Options > AddOns that opens the window.

local _, ns = ...
local Logic, W = ns.Logic, ns.W

local win, current
local tabs, pages, refreshers = {}, {}, {}

local TABS = {
	{ key = "macros", label = "Macros" },
	{ key = "storage", label = "Storage" },
	{ key = "sets", label = "Sets" },
	{ key = "backups", label = "Backups" },
	{ key = "inbox", label = "Inbox" },
	{ key = "settings", label = "Settings" },
}

local function Footer(page, buttons)
	local prev
	for _, spec in ipairs(buttons) do
		local b = W.Button(page, spec[1], spec[2], spec[3])
		if prev then b:SetPoint("LEFT", prev, "RIGHT", 6, 0) else b:SetPoint("BOTTOMLEFT", 4, 4) end
		if spec[4] then W.Tooltip(b, spec[1], spec[4]) end
		prev = b
	end
end

local function Tag(m)
	return m.scope == "character" and "Character" or "Account"
end

-- A list of macros with checkboxes and a search box.
--   items(): the macros to show; keyOf(m): what a tick is remembered by
--   describe(row, m): fills in the row's tag and detail
-- Returns Ticked() (the ticked macros, in list order) and Refresh(note).
local function TickList(page, name, items, keyOf, describe)
	local ticked = {}
	local count = W.Label(page, nil, "GameFontHighlightSmall")
	local list = W.List(page, name, 26, true)
	list.scroll:SetPoint("TOPLEFT", 4, -30)
	list.scroll:SetPoint("BOTTOMRIGHT", -26, 34)

	local search = CreateFrame("EditBox", name .. "Search", page, "InputBoxTemplate")
	search:SetSize(160, 20)
	search:SetPoint("TOPRIGHT", -10, -3)
	search:SetAutoFocus(false)
	search:SetScript("OnTextChanged", function() ns.RefreshWindow() end)
	search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	search:SetScript("OnEscapePressed", function(self)
		self:SetText("")
		self:ClearFocus()
	end)
	W.Tooltip(search, "Search", "Shows only macros whose name or text contains what you type. Escape clears it.")
	local searchLabel = W.Label(page, "Search:", "GameFontNormalSmall")
	searchLabel:SetPoint("RIGHT", search, "LEFT", -8, 0)

	local function Shown()
		return Logic.Filter(items(), search:GetText())
	end
	local all = W.Button(page, "Tick all", 80, function()
		for _, m in ipairs(Shown()) do ticked[keyOf(m)] = true end
		ns.RefreshWindow()
	end)
	all:SetPoint("TOPLEFT", 4, -2)
	W.Tooltip(all, "Tick all", "Ticks every macro shown (with a search, only the ones found).")
	local none = W.Button(page, "Untick all", 80, function()
		ticked = {}
		ns.RefreshWindow()
	end)
	none:SetPoint("LEFT", all, "RIGHT", 6, 0)
	count:SetPoint("LEFT", none, "RIGHT", 10, 0)
	count:SetPoint("RIGHT", searchLabel, "LEFT", -8, 0)

	local handle = {}
	function handle.Ticked()
		local out = {}
		for _, m in ipairs(items()) do
			if ticked[keyOf(m)] then table.insert(out, m) end
		end
		return out
	end
	function handle.Refresh(note)
		local everything, shown = items(), Shown()
		local n = 0
		for _, m in ipairs(everything) do
			if ticked[keyOf(m)] then n = n + 1 end
		end
		list:SetData(shown, function(row, m)
			local key = keyOf(m)
			row.check:Show()
			row.check:SetChecked(ticked[key] and true or false)
			local function Toggle()
				ticked[key] = not ticked[key] or nil
				ns.RefreshWindow()
			end
			row.check:SetScript("OnClick", Toggle)
			row:SetScript("OnClick", Toggle)
			row.icon:SetTexture(W.IconPath(m.icon))
			row.name:SetText(Logic.Plain(m.name))
			describe(row, m)
			row:SetScript("OnEnter", function(self) W.MacroTooltip(self, m) end)
			row:SetScript("OnLeave", GameTooltip_Hide)
		end)
		local text = ("%d ticked"):format(n)
		if #shown < #everything then text = text .. (", %d of %d shown"):format(#shown, #everything) end
		count:SetText(text .. (note or ""))
	end
	return handle
end

-- Macros tab ------------------------------------------------------------------

local macroList

-- Ticked by scope, name and text: indexes change as macros do
local function MacroKey(m) return m.scope .. "\1" .. m.name .. "\1" .. m.body end

function ns.TickedMacros()
	return macroList and macroList.Ticked() or {}
end

local function MakeMacrosPage(page)
	macroList = TickList(page, "WhirkasMacroManagerMacroList", function() return ns.AllMacros() end, MacroKey,
		function(row, m)
			row.tag:SetText(Tag(m))
			row.detail:SetText(Logic.Plain(Logic.FirstLine(m.body)))
		end)

	Footer(page, {
		{ "Export", 80, function() ns.ShowExportText(ns.TickedMacros(), "Your ticked macros") end,
			"The ticked macros as text, to copy and keep or share." },
		{ "Send...", 80, function() ns.OpenSend() end,
			"Send the ticked macros to a player, your party, raid or guild. They need Whirka's Macro Manager, and are asked first." },
		{ "Import...", 86, function() ns.ShowImportText() end,
			"Paste macros someone exported. You review them before anything changes." },
		{ "Back up now", 106, function() ns.BackupNow() end,
			"Save a copy of all your macros now. Backups made this way are kept until you delete them." },
		{ "Save as set...", 112, function() ns.AskSaveSet(ns.TickedMacros()) end,
			"Save the ticked macros under a name, to load them again any time (Sets tab). Your macros don't change." },
		{ "Move to storage", 128, function() ns.MoveToStorage(ns.TickedMacros()) end,
			"Take the ticked macros out of your macro list to free their slots. Whirka's Macro Manager keeps them in the Storage tab until you put them back." },
	})

	table.insert(refreshers.macros, function()
		local now, limits = ns.ReadMacros(), ns.MacroLimits()
		macroList.Refresh(("   Account %d/%d, character %d/%d"):format(
			#now.account, limits.account, #now.character, limits.character))
	end)
end

-- Storage tab -----------------------------------------------------------------

local function MakeStoragePage(page)
	local stored = TickList(page, "WhirkasMacroManagerStorageList", function() return ns.db.storage end,
		function(m) return m end,
		function(row, m)
			row.tag:SetText(Tag(m))
			row.detail:SetText(("%s, from %s"):format(date("%b %d", m.time or 0), m.char or "?"))
		end)

	Footer(page, {
		{ "Put back...", 110, function() ns.PutBack(stored.Ticked()) end,
			"Put the ticked macros back in your macro list. You review them first; those put back leave storage." },
		{ "Export", 90, function() ns.ShowExportText(stored.Ticked(), "Stored macros") end,
			"The ticked macros as text, to copy and keep or share." },
		{ "Delete", 90, function() ns.DeleteFromStorage(stored.Ticked()) end,
			"Delete the ticked macros from storage for good." },
	})

	table.insert(refreshers.storage, function()
		stored.Refresh(#ns.db.storage == 0 and "   Storage is empty: tick macros in the Macros tab, then Move to storage." or nil)
	end)
end

-- Sets tab --------------------------------------------------------------------

local function MakeSetsPage(page)
	local chosen
	local note = W.Label(page, nil, "GameFontHighlightSmall")
	note:SetPoint("TOPLEFT", 6, -6)
	note:SetPoint("RIGHT", page, "RIGHT", -8, 0)
	local list = W.List(page, "WhirkasMacroManagerSetList", 26, false)
	list.scroll:SetPoint("TOPLEFT", 4, -30)
	list.scroll:SetPoint("BOTTOMRIGHT", -26, 34)

	local function Need()
		if not chosen then ns.Print("Click a set in the list first.") end
		return chosen
	end
	Footer(page, {
		{ "Load...", 100, function() if Need() then ns.LoadSet(chosen) end end,
			"Bring the set's macros into your macro list. You review them first; macros with the same name are replaced unless you choose otherwise." },
		{ "Export", 90, function()
			if Need() then ns.ShowExportText(chosen.macros, "The set " .. Logic.Plain(chosen.name)) end
		end, "The set as text, to copy and keep or share." },
		{ "Delete", 90, function() if Need() then ns.DeleteSet(chosen) end end },
	})

	table.insert(refreshers.sets, function()
		local sets = ns.db.sets
		note:SetText(#sets == 0 and "No sets yet. Tick macros in the Macros tab, then Save as set: for example your raid macros, or your PvP ones." or
			"Click a set, then Load to bring its macros into your macro list. Hover over a set to see what's in it.")
		local still = false
		list:SetData(sets, function(row, set)
			if set == chosen then
				still = true
				row.selected:Show()
			end
			row.icon:SetTexture("Interface\\Icons\\INV_Misc_Bag_10")
			row.name:SetText(Logic.Plain(set.name))
			row.tag:SetText(("%d macro%s"):format(#set.macros, ns.S(#set.macros)))
			local names = {}
			for i, m in ipairs(set.macros) do
				if i > 8 then
					table.insert(names, "...")
					break
				end
				table.insert(names, m.name)
			end
			row.detail:SetText(Logic.Plain(table.concat(names, ", ")))
			row:SetScript("OnClick", function()
				chosen = set
				ns.RefreshWindow()
			end)
			row:SetScript("OnEnter", function(self)
				GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
				GameTooltip:SetText(Logic.Plain(set.name), 1, 0.82, 0)
				for _, m in ipairs(set.macros) do GameTooltip:AddLine(Logic.Plain(m.name), 1, 1, 1) end
				GameTooltip:Show()
			end)
			row:SetScript("OnLeave", GameTooltip_Hide)
		end)
		if not still then chosen = nil end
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
		{ "Compare / restore...", 150, function()
			if not Need() then return end
			local b = chosen
			local title = "The backup from " .. ns.BackupTitle(b) .. ", compared with your macros now"
			if b.char ~= ns.CharKey() then
				title = title .. "\n|cffff8000Made on another character: its character macros go to this one.|r"
			end
			ns.Review(b.macros, { title = title, restore = true })
		end, "See what's different between the backup and your macros now (hover over a macro for its text), then put back what you choose. Yours are backed up first." },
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
	help:SetText("Commands: /mm (this window), /mm backup, /mm export, /mm import, /mm send <player>, /mm storage, /mm sets, /mm inbox, /mm log. /wmm works too, if another addon uses /mm.\n\n" ..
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
	local makers = { macros = MakeMacrosPage, storage = MakeStoragePage, sets = MakeSetsPage,
		backups = MakeBackupsPage, inbox = MakeInboxPage, settings = MakeSettingsPage }
	for i, t in ipairs(TABS) do
		local b = W.Button(win, t.label, 106, function() ShowTab(t.key) end)
		b:SetPoint("TOPLEFT", 14 + (i - 1) * 111, -30)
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
