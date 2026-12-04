-- Whirka's Macro Manager: the text window (copy an export out, paste one in) and the
-- review window, where macros from a paste, the inbox or a backup are looked
-- over before anything changes. Every import and restore goes through the
-- review window, and a backup is taken just before it changes anything.

local _, ns = ...
local Codec, Logic, W = ns.Codec, ns.Logic, ns.W

-- Text window -----------------------------------------------------------------

local textWin, textMsg, textBox, textNext
local exportText -- the export shown, or nil while pasting

local function MakeTextWindow()
	textWin = W.Window("WhirkasMacroManagerTextWindow", "Whirka's Macro Manager", 560, 400)
	textMsg = W.Label(textWin)
	textMsg:SetPoint("TOPLEFT", 18, -32)
	textMsg:SetPoint("RIGHT", -18, 0)
	textMsg:SetJustifyV("TOP")
	local scroll
	scroll, textBox = W.TextBox(textWin, "WhirkasMacroManagerTextScroll")
	scroll:SetPoint("TOPLEFT", 18, -84)
	scroll:SetPoint("BOTTOMRIGHT", -38, 48)
	-- An export can't be typed over: any change puts it back
	textBox:SetScript("OnTextChanged", function(self, userInput)
		if exportText and userInput then
			self:SetText(exportText)
			self:HighlightText()
		end
	end)
	textNext = W.Button(textWin, "Next", 120)
	textNext:SetPoint("BOTTOMRIGHT", -16, 14)
	local close = W.Button(textWin, CLOSE or "Close", 100, function() textWin:Hide() end)
	close:SetPoint("RIGHT", textNext, "LEFT", -8, 0)
end

-- Shows macros as an export string, ready to copy
function ns.ShowExportText(macros, what)
	if #macros == 0 then return ns.Print("There are no macros to export.") end
	if not textWin then MakeTextWindow() end
	exportText = Codec.Encode(macros)
	textMsg:SetText(("%s: %d macro%s. Press Ctrl+C to copy the text, then paste it anywhere: a file, a website, a message to a friend. Anyone with Whirka's Macro Manager can import it with /mm import."):format(
		what, #macros, ns.S(#macros)))
	textBox:SetText(exportText)
	textNext:Hide()
	textWin:Show()
	textBox:SetFocus()
	textBox:HighlightText()
end

-- An empty box to paste an export into
function ns.ShowImportText()
	if not textWin then MakeTextWindow() end
	exportText = nil
	local intro = "Paste a Whirka's Macro Manager export here (Ctrl+V), then press Next. You choose what to import on the next page: nothing changes yet."
	textMsg:SetText(intro)
	textBox:SetText("")
	textNext:SetText("Next")
	textNext:SetScript("OnClick", function()
		local macros, err = Codec.Decode(textBox:GetText())
		if not macros then
			textMsg:SetText(intro .. "\n|cffff6060That didn't work: " .. err .. ".|r")
			return
		end
		textWin:Hide()
		ns.Review(macros, { title = ("Pasted text: %d macro%s"):format(#macros, ns.S(#macros)) })
	end)
	textNext:Show()
	textWin:Show()
	textBox:SetFocus()
end

-- Review window ---------------------------------------------------------------

local SCOPES = { "keep", "account", "character" }
local SCOPE_TEXT = { keep = "Where each one was", account = "Account macros", character = "This character's macros" }
local CONFLICTS = { "rename", "replace", "skip" }
local CONFLICT_TEXT = { rename = "Keep both (rename)", replace = "Replace mine", skip = "Skip it" }
local OUTCOME_TEXT = {
	create = "|cff40c040new|r",
	edit = "|cffffcc00replaces yours|r",
	same = "|cff909090you have it already|r",
	skip = "|cffff6060skipped|r",
	unticked = "|cff909090not imported|r",
}

local win, header, list, summary, warning, scopeBtn, conflictBtn, exactCheck, importBtn
local review = {} -- macros (copies: ticking boxes changes nothing else), opts, restore, onDone

local Refresh

local function Plan()
	return Logic.PlanImport(review.macros, ns.ReadMacros(), review.opts, ns.MacroLimits())
end

local function Import()
	local plan = Plan()
	local c = plan.counts
	local function Go()
		if InCombatLockdown() then return ns.Print("Macros can't be changed in combat. Try again after the fight.") end
		ns.TakeBackup("before", review.restore and "Before a restore" or "Before an import")
		local done = ns.ApplyPlan(plan)
		if not done then return end
		local parts = {}
		if done.create > 0 then table.insert(parts, ("%d added"):format(done.create)) end
		if done.edit > 0 then table.insert(parts, ("%d replaced"):format(done.edit)) end
		if done.delete > 0 then table.insert(parts, ("%d deleted"):format(done.delete)) end
		ns.Print("Macros %s: %s.%s", review.restore and "restored" or "imported",
			#parts > 0 and table.concat(parts, ", ") or "nothing changed",
			#done.failed > 0 and (" |cffff6060%d didn't work|r (see /mm log)."):format(#done.failed) or "")
		if #done.failed == 0 and review.onDone then
			-- The macros now in the game: added, replaced, or there already
			local imported = {}
			for i, out in ipairs(plan.outcomes) do
				if out.what == "create" or out.what == "edit" or out.what == "same" then
					table.insert(imported, review.macros[i].origin)
				end
			end
			review.onDone(imported)
		end
		win:Hide()
		if ns.RefreshWindow then ns.RefreshWindow() end
	end
	if c.edit + c.delete > 0 then
		local what = {}
		if c.edit > 0 then table.insert(what, ("replaces %d"):format(c.edit)) end
		if c.delete > 0 then table.insert(what, ("deletes %d"):format(c.delete)) end
		ns.ConfirmYesNo(("This %s of your macros. Whirka's Macro Manager backs up your macros first, so you can undo it from the Backups tab.\n\nGo ahead?"):format(
			table.concat(what, " and ")), Go)
	else
		Go()
	end
end

-- (the Import button; also for the tests)
ns.ReviewImport = Import

local function MakeReview()
	win = W.Window("WhirkasMacroManagerReview", "Whirka's Macro Manager: review before importing", 680, 520)

	header = W.Label(win, nil, "GameFontNormal")
	header:SetPoint("TOPLEFT", 18, -32)
	header:SetPoint("RIGHT", -18, 0)

	local all = W.Button(win, "Tick all", 90, function()
		for _, m in ipairs(review.macros) do m.skip = nil end
		Refresh()
	end)
	all:SetPoint("TOPLEFT", 16, -52)
	local none = W.Button(win, "Untick all", 90, function()
		for _, m in ipairs(review.macros) do m.skip = true end
		Refresh()
	end)
	none:SetPoint("LEFT", all, "RIGHT", 6, 0)

	list = W.List(win, "WhirkasMacroManagerReviewList", 26, true)
	list.scroll:SetPoint("TOPLEFT", 16, -80)
	list.scroll:SetPoint("BOTTOMRIGHT", -38, 160)

	warning = W.Label(win, nil, "GameFontNormalSmall")
	warning:SetPoint("TOPLEFT", list.scroll, "BOTTOMLEFT", 2, -8)
	warning:SetPoint("RIGHT", -18, 0)

	local function Option(label, y)
		local fs = W.Label(win, label)
		fs:SetPoint("BOTTOMLEFT", 20, y + 4)
		return fs
	end
	Option("Put them in:", 98)
	scopeBtn = W.Cycle(win, 220, SCOPES, SCOPE_TEXT,
		function() return review.opts.scope end,
		function(v) review.opts.scope = v; Refresh() end)
	scopeBtn:SetPoint("BOTTOMLEFT", 290, 98)
	W.Tooltip(scopeBtn, "Put them in", "Account macros are shared by all your characters; character macros belong to the character you're on. Click to change.")

	Option("If you have one with the same name:", 72)
	conflictBtn = W.Cycle(win, 220, CONFLICTS, CONFLICT_TEXT,
		function() return review.opts.conflict end,
		function(v) review.opts.conflict = v; Refresh() end)
	conflictBtn:SetPoint("BOTTOMLEFT", 290, 72)
	W.Tooltip(conflictBtn, "Same name", "Keep both: the new one gets a number after its name.\nReplace mine: yours is overwritten (it stays on your action bars).\nSkip it: yours stays as it is.\n\nClick to change.")

	exactCheck = W.Check(win, "Also delete my macros that aren't in this backup", function(on)
		review.opts.exact = on
		Refresh()
	end)
	exactCheck:SetPoint("BOTTOMLEFT", 16, 42)

	summary = W.Label(win, nil, "GameFontHighlightSmall")
	summary:SetPoint("BOTTOMLEFT", 20, 20)
	summary:SetPoint("RIGHT", -250, 0)

	importBtn = W.Button(win, "Import", 120, Import)
	importBtn:SetPoint("BOTTOMRIGHT", -16, 14)
	local cancel = W.Button(win, CANCEL or "Cancel", 100, function() win:Hide() end)
	cancel:SetPoint("RIGHT", importBtn, "LEFT", -8, 0)
end

-- Rows for the player's macros that nothing here matches (restoring a
-- backup: the comparison shows them too)
local function FillExtra(row, x, exact)
	local m = x.old
	row.check:Hide()
	row:SetScript("OnClick", nil)
	row.icon:SetTexture(W.IconPath(m.icon))
	row.name:SetText("|cff909090" .. Logic.Plain(m.name) .. "|r")
	row.tag:SetText(x.scope == "character" and "Character" or "Account")
	row.detail:SetText(exact and "|cffff6060only in yours: deleted|r" or "|cff909090only in yours: stays|r")
	row:SetScript("OnEnter", function(self) W.MacroTooltip(self, m) end)
	row:SetScript("OnLeave", GameTooltip_Hide)
end

-- The tooltip for a macro replacing one of the player's: both texts
local function ChangeTooltip(owner, m, old)
	W.MacroTooltip(owner, m)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Yours now:", 1, 0.82, 0)
	GameTooltip:AddLine(Logic.Plain(old.body), 0.7, 0.7, 0.7, true)
	if tostring(old.icon or "") ~= tostring(m.icon or "") then
		GameTooltip:AddLine("(the icon changes too)", 0.7, 0.7, 0.7)
	end
	GameTooltip:Show()
end

Refresh = function()
	if not (win and win:IsShown()) then return end
	local plan = Plan()
	local risky = 0
	local rows = {}
	for i, m in ipairs(review.macros) do rows[i] = { m = m, i = i } end
	if review.restore then
		for _, x in ipairs(plan.unmatched) do table.insert(rows, { extra = x }) end
	end
	list:SetData(rows, function(row, r)
		if r.extra then return FillExtra(row, r.extra, review.opts.exact) end
		local m, out = r.m, plan.outcomes[r.i]
		row.check:Show()
		row.check:SetChecked(not m.skip)
		row.check:SetScript("OnClick", function(self)
			m.skip = not self:GetChecked() or nil
			Refresh()
		end)
		row:SetScript("OnClick", function()
			m.skip = not m.skip or nil
			Refresh()
		end)
		row.icon:SetTexture(W.IconPath(m.icon))
		row.name:SetText(Logic.Plain(out.name))
		row.tag:SetText(out.scope == "character" and "Character" or "Account")
		local detail = OUTCOME_TEXT[out.what]
		if out.name ~= m.name then detail = detail .. (", renamed from %s"):format(Logic.Plain(m.name)) end
		if out.why then detail = detail .. ": " .. out.why end
		if Logic.RunsScripts(m.body) then
			detail = "|cffff8000runs scripts|r, " .. detail
			if not m.skip then risky = risky + 1 end
		end
		row.detail:SetText(detail)
		row:SetScript("OnEnter", function(self)
			if out.what == "edit" and out.old then ChangeTooltip(self, m, out.old) else W.MacroTooltip(self, m) end
		end)
		row:SetScript("OnLeave", GameTooltip_Hide)
	end)

	warning:SetText(risky > 0 and ("|cffff8000%d of the ticked macros run scripts or click buttons for you (/run, /script, /click...). They can do anything an addon can: only import them if you trust where they came from. Hover over a macro to read it.|r"):format(risky) or "")

	local c = plan.counts
	local parts = {}
	if c.create > 0 then table.insert(parts, ("%d new"):format(c.create)) end
	if c.edit > 0 then table.insert(parts, ("%d replacing yours"):format(c.edit)) end
	if c.delete > 0 then table.insert(parts, ("|cffff6060%d of yours deleted|r"):format(c.delete)) end
	if c.same > 0 then table.insert(parts, ("%d you have already"):format(c.same)) end
	if c.skip > 0 then table.insert(parts, ("%d skipped"):format(c.skip)) end
	if review.restore and c.unmatched > c.delete then table.insert(parts, ("%d only in yours, staying"):format(c.unmatched - c.delete)) end
	summary:SetText(#parts > 0 and table.concat(parts, ", ") or "Nothing ticked.")

	local changes = c.create + c.edit + c.delete
	importBtn:SetText(review.restore and "Restore" or "Import")
	importBtn:SetEnabled(changes > 0)
	scopeBtn.Refresh()
	conflictBtn.Refresh()
	if review.opts.exact then
		conflictBtn:SetText(CONFLICT_TEXT.replace)
		conflictBtn:Disable()
	else
		conflictBtn:Enable()
	end
	if review.restore then
		exactCheck:Show()
		exactCheck.label:Show()
		exactCheck:SetChecked(review.opts.exact)
	else
		exactCheck:Hide()
		exactCheck.label:Hide()
	end
end
ns.RefreshReview = Refresh

-- Opens the review window for some macros.
-- source: title; restore (a backup: compared with the player's macros,
-- replaces by default, can delete what the backup doesn't have); conflict
-- (the starting choice for same-name macros); onDone(imported) after a
-- successful import, with the macros given here that are now in the game
function ns.Review(macros, source)
	if not win then MakeReview() end
	review.macros = {}
	for i, m in ipairs(macros) do
		review.macros[i] = { name = m.name, icon = m.icon, body = m.body, scope = m.scope, problem = m.problem, origin = m }
	end
	review.restore = source.restore
	review.onDone = source.onDone
	review.opts = { scope = "keep", conflict = source.conflict or (source.restore and "replace" or "rename"), exact = false }
	header:SetText(source.title or "")
	win:Show()
	Refresh()
end
