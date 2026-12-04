-- Whirka's Macro Manager: building blocks for its windows (window, buttons, lists,
-- text box). Windows aren't in UISpecialFrames, so Escape doesn't close them:
-- the game's Escape handling would then run through an addon's table, the
-- kind of taint that breaks the Gamepad UI (see Dialog.lua).

local _, ns = ...
local Logic = ns.Logic
local W = {}
ns.W = W

W.QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"

-- A movable window with a close button and a title
function W.Window(name, title, width, height)
	local ok, f = pcall(CreateFrame, "Frame", name, UIParent, "BasicFrameTemplateWithInset")
	if not (ok and f) then
		-- No template on this client: a plain dark frame
		f = CreateFrame("Frame", name, UIParent)
		local bg = f:CreateTexture(nil, "BACKGROUND")
		bg:SetAllPoints()
		bg:SetColorTexture(0.05, 0.05, 0.07, 0.95)
		local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
		close:SetPoint("TOPRIGHT", 2, 2)
	end
	f:SetSize(width, height)
	f:SetPoint("CENTER")
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	f:EnableMouse(true)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	fs:SetPoint("TOP", 0, -5)
	fs:SetText(title)
	f.titleText = fs
	f:Hide()
	return f
end

function W.Tooltip(frame, title, text)
	frame:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(title, 1, 1, 1)
		if text then GameTooltip:AddLine(text, nil, nil, nil, true) end
		GameTooltip:Show()
	end)
	frame:SetScript("OnLeave", GameTooltip_Hide)
end

function W.Button(parent, text, width, onClick)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(width or 120, 22)
	b:SetText(text)
	if onClick then b:SetScript("OnClick", onClick) end
	return b
end

function W.Label(parent, text, font)
	local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlight")
	fs:SetJustifyH("LEFT")
	if text then fs:SetText(text) end
	return fs
end

-- A checkbox with a label; onClick(checked)
function W.Check(parent, label, onClick)
	local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
	cb:SetSize(26, 26)
	local fs = W.Label(parent, label)
	fs:SetPoint("LEFT", cb, "RIGHT", 4, 1)
	cb.label = fs
	cb:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end)
	return cb
end

-- A button showing the current choice; clicking moves to the next one
function W.Cycle(parent, width, values, textFor, get, set)
	local b = W.Button(parent, "", width)
	b:SetScript("OnClick", function()
		set(Logic.NextIn(values, get()))
	end)
	function b.Refresh() b:SetText(textFor[get()] or tostring(get())) end
	return b
end

-- A texture for a macro icon: a file ID, a path, or a bare icon name
function W.IconPath(icon)
	if type(icon) == "number" then return icon end
	if type(icon) == "string" and icon ~= "" then
		if icon:find("[\\/]") then return icon end
		return "Interface\\Icons\\" .. icon
	end
	return W.QUESTION_MARK
end

-- The full text of a macro, in the game's tooltip
function W.MacroTooltip(owner, m)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetText(Logic.Plain(m.name), 1, 0.82, 0)
	GameTooltip:AddLine(Logic.Plain(m.body), 1, 1, 1, true)
	if Logic.RunsScripts(m.body) then
		GameTooltip:AddLine("Runs scripts or clicks buttons for you (/run, /script, /click...): only use it if you trust where it came from.", 1, 0.5, 0, true)
	end
	GameTooltip:Show()
end

-- A list row: [checkbox] icon, name, tag, detail. A Button, so it highlights
-- under the mouse and can be clicked; row.selected marks a chosen row.
function W.Row(parent, withCheck)
	local row = CreateFrame("Button", nil, parent)
	local hl = row:CreateTexture(nil, "HIGHLIGHT")
	hl:SetAllPoints()
	hl:SetColorTexture(1, 1, 1, 0.08)
	local sel = row:CreateTexture(nil, "BACKGROUND")
	sel:SetAllPoints()
	sel:SetColorTexture(1, 0.8, 0.4, 0.18)
	sel:Hide()
	row.selected = sel

	local x = 4
	if withCheck then
		local cb = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
		cb:SetSize(22, 22)
		cb:SetPoint("LEFT", x, 0)
		row.check = cb
		x = x + 24
	end
	local icon = row:CreateTexture(nil, "ARTWORK")
	icon:SetSize(20, 20)
	icon:SetPoint("LEFT", x, 0)
	row.icon = icon
	x = x + 26

	local function Column(font, left, width)
		local fs = W.Label(row, nil, font)
		fs:SetPoint("LEFT", left, 0)
		if width then fs:SetWidth(width) else fs:SetPoint("RIGHT", -6, 0) end
		fs:SetWordWrap(false)
		return fs
	end
	row.name = Column("GameFontHighlight", x, 140)
	row.tag = Column("GameFontNormalSmall", x + 146, 90)
	row.detail = Column("GameFontDisableSmall", x + 242)
	return row
end

-- A scrolling list of rows. list:SetData(items, fill) shows one row per item;
-- fill(row, item, i) fills it in.
function W.List(parent, name, rowHeight, withCheck)
	local scroll = CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(1, 1)
	scroll:SetScrollChild(content)
	scroll:SetScript("OnSizeChanged", function(_, w) content:SetWidth(w) end)

	local list = { scroll = scroll, content = content, rows = {} }
	function list.SetData(_, items, fill)
		content:SetWidth(scroll:GetWidth())
		for i, item in ipairs(items) do
			local row = list.rows[i]
			if not row then
				row = W.Row(content, withCheck)
				row:SetHeight(rowHeight)
				row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
				row:SetPoint("RIGHT", content, "RIGHT")
				list.rows[i] = row
			end
			row.selected:Hide()
			fill(row, item, i)
			row:Show()
		end
		for i = #items + 1, #list.rows do list.rows[i]:Hide() end
		content:SetHeight(math.max(1, #items * rowHeight))
	end
	return list
end

-- A scrolling, multi-line text box. Returns the scroll frame and the box.
function W.TextBox(parent, name)
	local scroll = CreateFrame("ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
	local bg = scroll:CreateTexture(nil, "BACKGROUND")
	bg:SetPoint("TOPLEFT", -4, 4)
	bg:SetPoint("BOTTOMRIGHT", 4, -4)
	bg:SetColorTexture(0, 0, 0, 0.5)

	local edit = CreateFrame("EditBox", name .. "Edit", scroll)
	edit:SetMultiLine(true)
	edit:SetAutoFocus(false)
	edit:SetMaxLetters(0)
	edit:SetFontObject(ChatFontNormal)
	edit:SetWidth(400)
	edit:SetTextInsets(2, 2, 2, 2)
	edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	scroll:SetScrollChild(edit)
	scroll:SetScript("OnSizeChanged", function(_, w) edit:SetWidth(w) end)
	-- Clicking anywhere in the box puts the cursor in it
	scroll:EnableMouse(true)
	scroll:SetScript("OnMouseDown", function() edit:SetFocus() end)
	return scroll, edit
end
