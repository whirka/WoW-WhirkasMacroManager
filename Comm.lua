-- Whirka's Macro Manager: sending macros to other players who have it, by addon
-- messages (they don't show in chat).
--
-- 1. The sender offers (O). Whispered to one player, or sent to the party,
--    raid or guild.
-- 2. The receiver is asked (unless their settings decline it) and answers
--    A (accept), N (no) or B (busy with another transfer from that sender).
-- 3. To each player who accepted, the sender whispers the export string (the
--    same text as Export, see Codec.lua) in parts (D), throttled to stay
--    under the game's limit on addon messages.
-- 4. The receiver checks it exactly as a pasted import, puts it in the inbox
--    and answers K (got it) or F (couldn't read it).
-- Nothing received changes the player's macros: they review it from the inbox
-- and choose what to import (Review.lua). Message format: Logic.Build/Parse.

local _, ns = ...
local Codec, Logic = ns.Codec, ns.Logic

local PREFIX = "WhirkasMacroMgr"
local CHUNK = 220 -- characters of export text per message (255 at most, with the header)
local MAX_CHUNKS = math.ceil(Codec.MAX_TEXT / CHUNK) + 1
local OFFER_TIMEOUT = 90 -- seconds the receiver has to accept
local STALL_TIMEOUT = 45 -- a transfer with nothing new for this long has stopped
local MAX_INBOX = 30
-- The game throttles addon messages per prefix (about 10 at once, then 1 a
-- second): stay under it
local BURST, RATE = 8, 1

local GROUP_TEXT = { PARTY = "your party", RAID = "your raid", GUILD = "your guild" }

-- Players ---------------------------------------------------------------------

-- A player's name without the realm, for messages
local function Short(name)
	if Ambiguate then return Ambiguate(name, "none") end
	return (name:match("^[^%-]+"))
end

local function Split(name)
	name = name:lower():gsub("%s", "")
	local n, r = name:match("^([^%-]+)%-?(.*)$")
	return n or name, r or ""
end

-- Whether two names ("Name" or "Name-Realm") are the same player
local function SamePlayer(a, b)
	local an, ar = Split(a)
	local bn, br = Split(b)
	return an == bn and (ar == "" or br == "" or ar == br)
end

local function IsMe(sender)
	local name = UnitName("player")
	if not name then return false end
	local realm = GetNormalizedRealmName and GetNormalizedRealmName() or ""
	return SamePlayer(sender, realm ~= "" and (name .. "-" .. realm) or name)
end

-- A friend, guild member or group member
local function IsKnown(sender)
	local name = Short(sender)
	local function Try(fn, ...)
		if not fn then return false end
		local ok, result = pcall(fn, ...)
		return ok and result and true or false
	end
	return Try(UnitInParty, name) or Try(UnitInRaid, name)
		or Try(C_GuildInfo and C_GuildInfo.MemberExistsByName, name)
		or Try(C_FriendList and C_FriendList.GetFriendInfo, name)
end

-- Sending, one message at a time ----------------------------------------------

if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
	C_ChatInfo.RegisterAddonMessagePrefix(PREFIX)
elseif RegisterAddonMessagePrefix then
	RegisterAddonMessagePrefix(PREFIX)
end

-- What SendAddonMessage returns: nothing or true (older clients), or a result
-- code (newer ones), where some codes mean "throttled, try again"
local RESULT = Enum and Enum.SendAddonMessageResult or {}
local SUCCESS = RESULT.Success or 0
local THROTTLED = {}
if RESULT.AddonMessageThrottle then THROTTLED[RESULT.AddonMessageThrottle] = true end
if RESULT.ChannelThrottle then THROTTLED[RESULT.ChannelThrottle] = true end

local function RawSend(text, chatType, target)
	if C_ChatInfo and C_ChatInfo.SendAddonMessage then
		return C_ChatInfo.SendAddonMessage(PREFIX, text, chatType, target)
	end
	return SendAddonMessage(PREFIX, text, chatType, target)
end

local queue, bucket = {}, Logic.NewBucket(BURST, RATE)
local waiting, pumping = false, false

local Pump
local function PumpLater(delay)
	if waiting then return end
	waiting = true
	C_Timer.After(delay, function()
		waiting = false
		Pump()
	end)
end

Pump = function()
	if pumping or waiting then return end
	pumping = true
	while queue[1] do
		local wait = Logic.TakeToken(bucket, GetTime())
		if wait > 0 then
			PumpLater(wait)
			break
		end
		local m = queue[1]
		local ok, result = pcall(RawSend, m.text, m.chatType, m.target)
		local retry = ok and (THROTTLED[result] or result == false)
		if retry and (m.tries or 0) < 5 then
			m.tries = (m.tries or 0) + 1
			bucket.tokens = 0
			PumpLater(2)
			break
		end
		table.remove(queue, 1)
		local sent = ok and not retry and (result == nil or result == true or result == SUCCESS)
		if not sent then ns.Log("Addon message to %s failed (%s)", tostring(m.target or m.chatType), tostring(result)) end
		if m.done then m.done(sent) end
	end
	pumping = false
end

-- Sends an addon message when the throttle allows; done(sent) after
local function Queue(text, chatType, target, done)
	table.insert(queue, { text = text, chatType = chatType, target = target, done = done })
	Pump()
end

-- Seconds until `n` more messages have gone, roughly
local function Eta(n)
	return math.max(0, math.ceil((#queue + n - BURST) / RATE))
end

local function Reply(kind, id, sender, extra)
	Queue(Logic.Build(kind, id, extra), "WHISPER", sender)
end

-- The sender's side -------------------------------------------------------------

local outgoing = {} -- [id] = { chunks, count, chatType, target, to, open, peers = { [sender] = true } }

local function NewID()
	local id
	repeat id = ("%06x%02x"):format(math.random(0, 0xffffff), math.random(0, 0xff)) until not outgoing[id]
	return id
end

local function Cleanup(t)
	if not t.open and not next(t.peers) then outgoing[t.id] = nil end
end

-- Offers macros. chatType: "WHISPER" (to `target`), "PARTY", "RAID" or "GUILD"
function ns.SendMacros(macros, chatType, target)
	if #macros == 0 then return ns.Print("Tick the macros to send first.") end
	if chatType == "WHISPER" then
		target = target and strtrim(target) or ""
		if target == "" then return ns.Print("Who to? Type a player's name.") end
		if IsMe(target) then return ns.Print("That's you!") end
	elseif chatType == "PARTY" and not (IsInGroup and IsInGroup()) then
		return ns.Print("You're not in a party.")
	elseif chatType == "RAID" and not (IsInRaid and IsInRaid()) then
		return ns.Print("You're not in a raid.")
	elseif chatType == "GUILD" and not (IsInGuild and IsInGuild()) then
		return ns.Print("You're not in a guild.")
	end
	local chunks = Logic.Split(Codec.Encode(macros), CHUNK)
	if #chunks > MAX_CHUNKS then
		return ns.Print("That's too much to send at once. Send fewer macros, or use Export.")
	end
	local id = NewID()
	local t = {
		id = id, chunks = chunks, count = #macros, chatType = chatType, open = true, peers = {},
		target = chatType == "WHISPER" and target or nil,
		to = chatType == "WHISPER" and Short(target) or GROUP_TEXT[chatType],
	}
	outgoing[id] = t
	Queue(Logic.Build("O", id, #chunks, #macros, Logic.OfferNames(macros, 160)), chatType, t.target, function(sent)
		if not sent and outgoing[id] == t then
			outgoing[id] = nil
			ns.Print("Couldn't send the offer to %s.", t.to)
		end
	end)
	ns.Print("Offered %d macro%s to %s. Waiting for an answer...", #macros, ns.S(#macros), t.to)
	C_Timer.After(OFFER_TIMEOUT, function()
		if outgoing[id] ~= t or not t.open then return end
		t.open = false
		if not next(t.peers) and not t.answered then
			if chatType == "WHISPER" then
				ns.Print("No answer from %s. They may not have Whirka's Macro Manager, or didn't accept in time.", t.to)
			else
				ns.Print("Nobody in %s accepted the macros.", t.to)
			end
		end
		Cleanup(t)
	end)
end

-- The offer `id`, if `sender` may answer it
local function OfferFor(id, sender)
	local t = outgoing[id]
	if not t then return nil end
	if t.chatType == "WHISPER" and not SamePlayer(sender, t.target) then return nil end
	return t
end

local handlers = {}

handlers.A = function(sender, f)
	local t = OfferFor(f[1], sender)
	if not (t and t.open) or t.peers[sender] then return end
	t.peers[sender] = true
	t.answered = true
	if t.chatType == "WHISPER" then t.open = false end
	local who = Short(sender)
	local eta = Eta(#t.chunks)
	ns.Print("%s accepted. Sending %d macro%s%s...", who, t.count, ns.S(t.count),
		eta > 2 and (" (about %d seconds)"):format(eta) or "")
	for i, chunk in ipairs(t.chunks) do
		Queue(Logic.Build("D", t.id, i, chunk), "WHISPER", sender)
	end
	-- If they never say they got it
	C_Timer.After(eta + STALL_TIMEOUT, function()
		if t.peers[sender] then
			t.peers[sender] = nil
			ns.Print("%s didn't confirm getting the macros. They may have gone offline.", who)
			Cleanup(t)
		end
	end)
end

handlers.K = function(sender, f)
	local t = OfferFor(f[1], sender)
	if not (t and t.peers[sender]) then return end
	t.peers[sender] = nil
	ns.Print("%s got your macros. They'll find them in their Whirka's Macro Manager inbox.", Short(sender))
	Cleanup(t)
end

handlers.F = function(sender, f)
	local t = OfferFor(f[1], sender)
	if not (t and t.peers[sender]) then return end
	t.peers[sender] = nil
	ns.Print("%s couldn't read the macros (%s). Try again, or use Export.", Short(sender), Logic.Plain(f[2]))
	Cleanup(t)
end

local function Refused(sender, f, text)
	local t = OfferFor(f[1], sender)
	if not t then return end
	t.answered = true
	ns.Print(text, Short(sender))
	if t.chatType == "WHISPER" then
		t.open = false
		Cleanup(t)
	end
end

handlers.N = function(sender, f) Refused(sender, f, "%s declined the macros.") end
handlers.B = function(sender, f) Refused(sender, f, "%s is still receiving other macros from you. Try again in a minute.") end

-- The receiver's side ---------------------------------------------------------

local incoming = {} -- [sender] = { id, total, count, parts, got, from, accepted, asked, last }

-- Drops transfers that stopped arriving
local watching = false
local function Watch()
	if watching then return end
	watching = true
	C_Timer.After(5, function()
		watching = false
		local any = false
		for sender, t in pairs(incoming) do
			if t.accepted then
				if GetTime() - t.last > STALL_TIMEOUT then
					incoming[sender] = nil
					ns.Print("The macros from %s stopped arriving (%d of %d parts). Ask them to send again.", t.from, t.got, t.total)
				else
					any = true
				end
			end
		end
		if any then Watch() end
	end)
end

handlers.O = function(sender, f)
	local id, total, count = f[1], tonumber(f[2]), tonumber(f[3])
	if not (total and count and total >= 1 and count >= 1) then return end
	local who = Logic.Plain(Short(sender))
	if not Logic.ShouldAsk(ns.db.acceptFrom, IsKnown(sender)) then
		ns.Log("Declined %d macros from %s (your settings)", count, who)
		return Reply("N", id, sender)
	end
	if incoming[sender] then return Reply("B", id, sender) end
	if total > MAX_CHUNKS or count > Codec.MAX_MACROS then return Reply("F", id, sender, "too big") end

	local t = { id = id, total = total, count = count, parts = {}, got = 0, from = who, asked = GetTime() }
	incoming[sender] = t
	ns.Confirm({
		text = ("%s wants to send you %d macro%s:\n%s\n\nThey go to your Whirka's Macro Manager inbox. Nothing is added to your macros until you look them over and import them."):format(
			who, count, ns.S(count), Logic.Plain(f[4])),
		buttons = {
			{ label = ACCEPT or "Accept", fn = function()
				if incoming[sender] ~= t then return ns.Print("That offer from %s ran out. Ask them to send it again.", who) end
				if GetTime() - t.asked > OFFER_TIMEOUT then
					incoming[sender] = nil
					return ns.Print("That offer from %s ran out. Ask them to send it again.", who)
				end
				t.accepted, t.last = true, GetTime()
				Reply("A", id, sender)
				ns.Print("Receiving %d macro%s from %s...", count, ns.S(count), who)
				Watch()
			end },
			{ label = DECLINE or "Decline", fn = function()
				if incoming[sender] == t then incoming[sender] = nil end
				Reply("N", id, sender)
			end },
		},
	})
	-- An offer nobody answered goes (its dialog may still be up)
	C_Timer.After(OFFER_TIMEOUT + 5, function()
		if incoming[sender] == t and not t.accepted then incoming[sender] = nil end
	end)
end

handlers.D = function(sender, f)
	local t = incoming[sender]
	local n = tonumber(f[2])
	if not (t and t.accepted and t.id == f[1] and n and n >= 1 and n <= t.total and n % 1 == 0) then return end
	if not t.parts[n] then
		t.parts[n] = f[3]
		t.got = t.got + 1
	end
	t.last = GetTime()
	if t.got < t.total then return end

	incoming[sender] = nil
	local text = table.concat(t.parts)
	local macros, err = Codec.Decode(text)
	if not macros then
		Reply("F", t.id, sender, err)
		return ns.Print("The macros from %s arrived damaged (%s). Ask them to send again.", t.from, err)
	end
	ns.AddToInbox({ from = t.from, time = time(), text = text, count = #macros, names = Logic.OfferNames(macros, 200) })
	Reply("K", t.id, sender)
	ns.Print("Got %d macro%s from %s. Look them over in your inbox: /mm inbox", #macros, ns.S(#macros), t.from)
end

local events = CreateFrame("Frame")
events:RegisterEvent("CHAT_MSG_ADDON")
events:SetScript("OnEvent", function(_, event, prefix, text, _, sender)
	if event ~= "CHAT_MSG_ADDON" or prefix ~= PREFIX or type(sender) ~= "string" or not ns.db then return end
	if IsMe(sender) then return end -- (group and guild messages come back to us)
	local kind, fields = Logic.Parse(text)
	if kind and handlers[kind] then handlers[kind](sender, fields) end
end)

-- The inbox -------------------------------------------------------------------

function ns.AddToInbox(item)
	table.insert(ns.db.inbox, 1, item)
	while #ns.db.inbox > MAX_INBOX do table.remove(ns.db.inbox) end
	if ns.RefreshWindow then ns.RefreshWindow() end
end

function ns.RemoveFromInbox(item)
	for i, x in ipairs(ns.db.inbox) do
		if x == item then
			table.remove(ns.db.inbox, i)
			break
		end
	end
	if ns.RefreshWindow then ns.RefreshWindow() end
end
