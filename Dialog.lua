-- Whirka's Macro Manager: its own confirmation dialog (taken from Bag Bouncer).
--
-- Not the game's StaticPopup: with the Gamepad UI on, the game's dialogs run
-- gamepad code that hits protected functions, and a dialog an addon showed
-- taints it (ADDON_ACTION_FORBIDDEN on SetPreferredGamepadInteractTarget,
-- seen in Bag Bouncer 2026-12-03). It isn't added to UISpecialFrames either
-- (the game's Escape handling would then run through addon data): it closes
-- with its buttons.
--
-- One dialog at a time; later ones wait their turn.

local _, ns = ...

local WIDTH, BUTTON_W, BUTTON_H = 400, 110, 24

local frame = CreateFrame("Frame", "WhirkasMacroManagerDialog", UIParent)
frame:SetSize(WIDTH, 120)
frame:SetPoint("TOP", UIParent, "TOP", 0, -160)
frame:SetFrameStrata("FULLSCREEN_DIALOG")
frame:SetToplevel(true)
frame:EnableMouse(true)
frame:SetMovable(true)
frame:SetClampedToScreen(true)
frame:RegisterForDrag("LeftButton")
frame:SetScript("OnDragStart", frame.StartMoving)
frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
frame:Hide()

local bg = frame:CreateTexture(nil, "BACKGROUND")
bg:SetAllPoints()
bg:SetColorTexture(0.05, 0.05, 0.07, 0.95)

-- A thin border, in Whirka's Macro Manager's gold
for _, side in ipairs({ { "TOPLEFT", "TOPRIGHT", nil, 1 }, { "BOTTOMLEFT", "BOTTOMRIGHT", nil, 1 },
	{ "TOPLEFT", "BOTTOMLEFT", 1, nil }, { "TOPRIGHT", "BOTTOMRIGHT", 1, nil } }) do
	local t = frame:CreateTexture(nil, "BORDER")
	t:SetColorTexture(1, 0.8, 0.4, 0.8)
	t:SetPoint(side[1])
	t:SetPoint(side[2])
	if side[3] then t:SetWidth(side[3]) end
	if side[4] then t:SetHeight(side[4]) end
end

local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
title:SetPoint("TOP", 0, -12)
title:SetText(ns.COLOR .. "Whirka's Macro Manager|r")

local text = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
text:SetPoint("TOP", title, "BOTTOM", 0, -10)
text:SetWidth(WIDTH - 32)
text:SetJustifyH("CENTER")
text:SetSpacing(2)

local buttons = {}
for i = 1, 3 do
	local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
	b:SetSize(BUTTON_W, BUTTON_H)
	b:Hide()
	buttons[i] = b
end

local queue = {}
local current

local Next

-- Closes the dialog and runs the chosen button's function (fn may be nil)
local function Close(fn)
	local d = current
	current = nil
	frame:Hide()
	if fn then fn(d.data) end
	C_Timer.After(0, Next)
end

local function Present(d)
	current = d
	text:SetText(d.text)
	local total = 0
	for i, b in ipairs(buttons) do
		local spec = d.buttons[i]
		if spec then
			b:SetText(spec.label)
			local fs = b:GetFontString()
			local w = math.max(BUTTON_W, (fs and fs:GetStringWidth() or 0) + 28)
			b:SetWidth(w)
			total = total + w + (total > 0 and 10 or 0)
			b:SetScript("OnClick", function() Close(spec.fn) end)
			b:Show()
		else
			b:Hide()
		end
	end
	frame:SetWidth(math.max(WIDTH, total + 32))
	local x = -total / 2
	for i, b in ipairs(buttons) do
		if d.buttons[i] then
			b:ClearAllPoints()
			b:SetPoint("BOTTOMLEFT", frame, "BOTTOM", x, 14)
			x = x + b:GetWidth() + 10
		end
	end
	frame:SetHeight(12 + 20 + 10 + text:GetStringHeight() + 16 + BUTTON_H + 14)
	frame:Show()
end

Next = function()
	if current then return end
	local d = table.remove(queue, 1)
	if d then Present(d) end
end

-- Asks the player something.
-- d: text, buttons = { { label = "Yes", fn = function(data) end }, ... } (up
-- to 3; the last is the "no" choice), data (passed to the chosen fn)
function ns.Confirm(d)
	table.insert(queue, d)
	Next()
end

-- Yes / No, the usual case
function ns.ConfirmYesNo(message, onYes, onNo, data)
	ns.Confirm({
		text = message,
		data = data,
		buttons = { { label = YES or "Yes", fn = onYes }, { label = NO or "No", fn = onNo } },
	})
end
