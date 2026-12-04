-- Smoke tests: every file in the TOC loads, in order, against stand-ins for
-- the game's API, and the main paths run: backups, opening every window, and
-- sending macros between two players over a fake addon-message channel.
-- Catches typos and runtime errors before the game does; it doesn't test how
-- the game itself behaves.

local function readToc()
	local files = {}
	for line in io.lines("WhirkasMacroManager.toc") do
		line = line:gsub("%s+$", "")
		-- (the TOC uses Windows paths; the tests may run on Linux)
		if line ~= "" and not line:find("^#") then table.insert(files, (line:gsub("\\", "/"))) end
	end
	return files
end

-- A frame (or texture, font string...) that accepts any method call
local function Stub()
	local handlers = {}
	return setmetatable({}, {
		__index = function(_, name)
			if name:find("^Create") then return function() return Stub() end end
			if name:find("Height$") or name:find("Width$") then return function() return 10 end end
			if name == "SetScript" then return function(_, event, fn) handlers[event] = fn end end
			if name == "GetScript" then return function(_, event) return handlers[event] end end
			if name == "IsShown" or name == "IsVisible" then return function(self) return rawget(self, "shown") end end
			if name == "Show" then return function(self)
				rawset(self, "shown", true)
				if handlers.OnShow then handlers.OnShow(self) end
			end end
			if name == "Hide" then return function(self) rawset(self, "shown", false) end end
			return function() return nil end
		end,
	})
end

-- The game's macros, kept sorted by name like the game does
local function MacroStore()
	local store = { account = {}, character = {} }
	local function Sort(t) table.sort(t, function(a, b) return a.name < b.name end) end
	local function At(i)
		if i <= 120 then return store.account, i end
		return store.character, i - 120
	end
	local api = {
		MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 18,
		GetNumMacros = function() return #store.account, #store.character end,
		GetMacroInfo = function(i)
			local t, j = At(i)
			local m = t[j]
			if m then return m.name, m.icon, m.body end
		end,
		CreateMacro = function(name, icon, body, perCharacter)
			local t = perCharacter and store.character or store.account
			table.insert(t, { name = name, icon = icon, body = body })
			Sort(t)
		end,
		EditMacro = function(i, name, icon, body)
			local t, j = At(i)
			t[j] = { name = name, icon = icon, body = body }
			Sort(t)
		end,
		DeleteMacro = function(i)
			local t, j = At(i)
			table.remove(t, j)
		end,
	}
	return store, api
end

-- A player running the addon. bus: messages sent; clock and timers: shared time.
local function NewPlayer(name, world)
	local frames, printed = {}, {}
	local store, api = MacroStore()
	local env = setmetatable({
		CreateFrame = function()
			local f = Stub()
			table.insert(frames, f)
			return f
		end,
		UIParent = Stub(), GameTooltip = Stub(), GameTooltip_Hide = function() end,
		C_Timer = { After = function(delay, fn) table.insert(world.timers, { at = world.now + delay, fn = fn }) end },
		C_ChatInfo = {
			RegisterAddonMessagePrefix = function() end,
			SendAddonMessage = function(prefix, text, chatType, target)
				assert(#text <= 255, "addon message too long: " .. #text)
				table.insert(world.bus, { from = name, prefix = prefix, text = text, chatType = chatType, target = target })
				table.insert(world.sent, { text = text, at = world.now })
			end,
		},
		SlashCmdList = {},
		GetTime = function() return world.now end,
		time = function() return 1700000000 + world.now end,
		date = function() return "00:00:00 " end,
		strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end,
		UnitName = function() return name end,
		UnitIsPlayer = function() return false end,
		GetRealmName = function() return "Realm" end,
		InCombatLockdown = function() return false end,
		IsInGroup = function() return true end,
		print = function(...) table.insert(printed, table.concat({ ... }, " ")) end,
	}, { __index = _G })
	for k, v in pairs(api) do env[k] = v end

	local ns = {}
	for _, file in ipairs(readToc()) do
		local chunk = assert(loadfile(file))
		setfenv(chunk, env)
		chunk("WhirkasMacroManager", ns)
	end
	local p = { name = name, env = env, ns = ns, store = store, printed = printed }
	function p.Fire(event, ...)
		for _, f in ipairs(frames) do
			local onEvent = f:GetScript("OnEvent")
			if onEvent then onEvent(f, event, ...) end
		end
	end
	function p.Said(pattern)
		for _, line in ipairs(printed) do
			if line:find(pattern) then return true end
		end
		return false
	end
	-- The game sends ADDON_LOADED once every file has run
	p.Fire("ADDON_LOADED", "WhirkasMacroManager")
	return p
end

local function NewWorld()
	return { now = 0, bus = {}, sent = {}, timers = {}, players = {} }
end

-- Delivers messages and runs timers until nothing's left to do
local function Run(world, untilTime)
	for _ = 1, 100000 do
		if #world.bus > 0 then
			local m = table.remove(world.bus, 1)
			for _, p in ipairs(world.players) do
				if p.name ~= m.from and (m.chatType ~= "WHISPER" or m.target == p.name) then
					p.Fire("CHAT_MSG_ADDON", m.prefix, m.text, m.chatType, m.from)
				end
			end
		elseif #world.timers > 0 then
			table.sort(world.timers, function(a, b) return a.at < b.at end)
			if untilTime and world.timers[1].at > untilTime then return end
			local t = table.remove(world.timers, 1)
			if t.at > world.now then world.now = t.at end
			t.fn()
		else
			return
		end
	end
	error("never settled")
end

local function Join(world, name)
	local p = NewPlayer(name, world)
	table.insert(world.players, p)
	return p
end

local function Add(p, name, body, perCharacter)
	p.env.CreateMacro(name, 134400, body or ("/say " .. name), perCharacter)
end

-- Text that doesn't compress, so a send of it takes many parts
local function Noise(length, seed)
	math.randomseed(seed)
	local t = {}
	for j = 1, length do t[j] = string.char(math.random(33, 126)) end
	return table.concat(t)
end

describe("Whirka's Macro Manager in a pretend game", function()
	it("loads every file in the TOC and fills in the settings", function()
		local p = Join(NewWorld(), "Alice")
		assert.is_table(p.env.WhirkasMacroManagerDB)
		assert.is_true(p.env.WhirkasMacroManagerDB.autoBackup)
		assert.same({}, p.env.WhirkasMacroManagerDB.backups)
		p.env.SlashCmdList.WHIRKASMACROMANAGER("help")
		assert.truthy(p.Said("/mm backup"))
	end)

	it("backs up by hand, and automatically only when something changed", function()
		local world = NewWorld()
		local p = Join(world, "Alice")
		Add(p, "Heal")
		Add(p, "Mount", "/cast Horse", true)
		p.env.SlashCmdList.WHIRKASMACROMANAGER("backup Before raid")
		local db = p.env.WhirkasMacroManagerDB
		assert.equals(1, #db.backups)
		assert.equals("manual", db.backups[1].kind)
		assert.equals("Before raid", db.backups[1].label)
		assert.equals(1, db.backups[1].account)
		assert.equals(1, db.backups[1].character)
		assert.equals("Alice - Realm", db.backups[1].char)

		p.Fire("PLAYER_ENTERING_WORLD", true, false)
		Run(world)
		assert.equals(1, #db.backups) -- nothing changed since

		Add(p, "Taunt")
		p.Fire("PLAYER_LOGOUT")
		assert.equals(2, #db.backups)
		assert.equals("auto", db.backups[1].kind)
		assert.equals(3, #db.backups[1].macros)
	end)

	it("restores a backup exactly, backing up first", function()
		local p = Join(NewWorld(), "Alice")
		Add(p, "Heal")
		local backup = p.ns.TakeBackup("manual", "test")
		Add(p, "Extra")
		p.env.EditMacro(2, "Heal", 134400, "/cast Big Heal") -- (sorted: Extra, Heal)
		local plan = p.ns.Logic.PlanImport(backup.macros, p.ns.ReadMacros(), { scope = "keep", exact = true }, p.ns.MacroLimits())
		p.ns.TakeBackup("before", "Before a restore")
		local done = p.ns.ApplyPlan(plan)
		assert.same({ create = 0, edit = 1, delete = 1, failed = {} }, done)
		assert.equals(1, #p.store.account)
		assert.equals("/say Heal", p.store.account[1].body)
		assert.equals(2, #p.env.WhirkasMacroManagerDB.backups)
	end)

	it("opens every window without errors", function()
		local p = Join(NewWorld(), "Alice")
		Add(p, "Heal")
		Add(p, "Mount", "/cast Horse", true)
		p.ns.TakeBackup("manual")
		p.ns.AddToInbox({ from = "Bob", time = 0, text = p.ns.Codec.Encode(p.ns.AllMacros()), count = 2, names = "Heal, Mount" })
		p.ns.SaveSet("Raid", p.ns.AllMacros())
		p.ns.DoMoveToStorage({ p.ns.AllMacros()[1] })
		for _, tab in ipairs({ "macros", "storage", "sets", "backups", "inbox", "settings" }) do p.ns.ShowWindow(tab) end
		p.env.SlashCmdList.WHIRKASMACROMANAGER("storage")
		p.env.SlashCmdList.WHIRKASMACROMANAGER("sets")
		p.ns.AskText("Name it:", "x", "Save", function() end)
		p.env.SlashCmdList.WHIRKASMACROMANAGER("export")
		p.env.SlashCmdList.WHIRKASMACROMANAGER("import")
		p.ns.Review(p.ns.AllMacros(), { title = "Test", restore = true })
		p.ns.OpenSend("Bob")
		assert.truthy(p.Said("Tick the macros"))
		p.Fire("UPDATE_MACROS")
		p.env.SlashCmdList.WHIRKASMACROMANAGER("log")
		p.env.SlashCmdList.WHIRKASMACROMANAGER("") -- closes it
	end)

	it("moves macros to storage, and puts them back through the review", function()
		local p = Join(NewWorld(), "Alice")
		Add(p, "Heal")
		Add(p, "Taunt")
		Add(p, "Mount", "/cast Horse", true)
		local db = p.env.WhirkasMacroManagerDB
		p.ns.ConfirmYesNo = function(_, onYes) onYes() end
		local all = p.ns.AllMacros() -- Heal, Taunt, then the character's Mount
		p.ns.MoveToStorage({ all[1], all[3] })
		assert.equals(2, #db.storage)
		assert.equals(1, #p.store.account)
		assert.equals("Taunt", p.store.account[1].name)
		assert.equals(0, #p.store.character)
		assert.equals("before", db.backups[1].kind) -- backed up first

		p.ns.PutBack({ db.storage[2] }) -- Mount
		p.ns.ReviewImport()
		assert.equals("Mount", p.store.character[1].name)
		assert.equals(1, #db.storage) -- what went back left storage
		assert.equals("Heal", db.storage[1].name)

		p.ns.DeleteFromStorage({ db.storage[1] })
		assert.equals(0, #db.storage)
	end)

	it("saves sets, and loads them replacing same-name macros", function()
		local p = Join(NewWorld(), "Alice")
		Add(p, "Heal", "/cast Heal")
		Add(p, "Taunt")
		local db = p.env.WhirkasMacroManagerDB
		p.ns.AskText = function(_, _, _, onOk) onOk("Raid") end
		p.ns.AskSaveSet(p.ns.AllMacros())
		assert.equals(1, #db.sets)
		assert.equals("Raid", db.sets[1].name)
		assert.equals(2, #db.sets[1].macros)

		local asked
		p.ns.ConfirmYesNo = function(text, onYes)
			asked = text
			onYes()
		end
		p.ns.SaveSet("raid", { p.ns.AllMacros()[1] }) -- the same name, any case
		assert.truthy(asked:find("already have a set"))
		assert.equals(1, #db.sets)
		assert.equals(1, #db.sets[1].macros)

		p.env.EditMacro(1, "Heal", 134400, "/cast Big Heal")
		p.ns.LoadSet(db.sets[1])
		p.ns.ReviewImport()
		assert.truthy(asked:find("replaces 1"))
		assert.equals("/cast Heal", p.store.account[1].body)
		assert.equals(2, #p.store.account)

		p.ns.DeleteSet(db.sets[1])
		assert.equals(0, #db.sets)
	end)

	it("compares a backup with the macros now, including ones only in yours", function()
		local p = Join(NewWorld(), "Alice")
		Add(p, "Heal")
		local backup = p.ns.TakeBackup("manual")
		Add(p, "Extra")
		p.ns.Review(backup.macros, { title = "Test", restore = true })
		local plan = p.ns.Logic.PlanImport(backup.macros, p.ns.ReadMacros(), { scope = "keep" }, p.ns.MacroLimits())
		assert.equals("same", plan.outcomes[1].what)
		assert.equals("Extra", plan.unmatched[1].old.name)
	end)

	it("sends macros to another player, who reviews them from the inbox", function()
		local world = NewWorld()
		local alice, bob = Join(world, "Alice"), Join(world, "Bob")
		for i = 1, 30 do Add(alice, ("Macro %02d"):format(i), "/say " .. Noise(200, i)) end
		local asked
		bob.ns.Confirm = function(d)
			asked = d.text
			d.buttons[1].fn(d.data) -- Accept
		end

		alice.ns.SendMacros(alice.ns.AllMacros(), "WHISPER", "Bob")
		Run(world)

		assert.truthy(asked:find("Alice wants to send you 30 macros"))
		local inbox = bob.env.WhirkasMacroManagerDB.inbox
		assert.equals(1, #inbox)
		assert.equals("Alice", inbox[1].from)
		assert.equals(30, inbox[1].count)
		assert.truthy(alice.Said("Bob got your macros"))
		-- Throttled: a burst of 8 messages, then one a second
		local parts, last = 0, 0
		for _, m in ipairs(world.sent) do
			if m.text:find("^D~") then parts, last = parts + 1, m.at end
		end
		assert.truthy(parts > 20, "only " .. parts .. " parts")
		assert.truthy(last >= parts - 10, ("%d parts all sent by %ds"):format(parts, last))
		assert.equals(0, #bob.store.account) -- nothing imported yet

		local macros = assert(bob.ns.Codec.Decode(inbox[1].text))
		local plan = bob.ns.Logic.PlanImport(macros, bob.ns.ReadMacros(), { scope = "keep", conflict = "rename" }, bob.ns.MacroLimits())
		bob.ns.ApplyPlan(plan)
		assert.equals(30, #bob.store.account)
		assert.equals(alice.store.account[5].body, bob.store.account[5].body)
	end)

	it("tells the sender when an offer is declined", function()
		local world = NewWorld()
		local alice, bob = Join(world, "Alice"), Join(world, "Bob")
		Add(alice, "Heal")
		bob.env.WhirkasMacroManagerDB.acceptFrom = "nobody"
		bob.ns.Confirm = function() error("shouldn't ask") end
		alice.ns.SendMacros(alice.ns.AllMacros(), "WHISPER", "Bob")
		Run(world)
		assert.truthy(alice.Said("Bob declined"))
		assert.equals(0, #bob.env.WhirkasMacroManagerDB.inbox)
	end)

	it("offers to a group: everyone who accepts gets a copy", function()
		local world = NewWorld()
		local alice, bob, carol = Join(world, "Alice"), Join(world, "Bob"), Join(world, "Carol")
		Add(alice, "Heal")
		bob.ns.Confirm = function(d) d.buttons[1].fn(d.data) end
		carol.ns.Confirm = function(d) d.buttons[2].fn(d.data) end -- Decline
		alice.ns.SendMacros(alice.ns.AllMacros(), "PARTY")
		Run(world)
		assert.equals(1, #bob.env.WhirkasMacroManagerDB.inbox)
		assert.equals(0, #carol.env.WhirkasMacroManagerDB.inbox)
		assert.truthy(alice.Said("Bob got your macros"))
		assert.truthy(alice.Said("Carol declined"))
	end)

	it("says so when nobody answers", function()
		local world = NewWorld()
		local alice = Join(world, "Alice")
		Add(alice, "Heal")
		alice.ns.SendMacros(alice.ns.AllMacros(), "WHISPER", "Dave") -- Dave has no Whirka's Macro Manager
		Run(world)
		assert.truthy(alice.Said("No answer from Dave"))
	end)

	it("drops a transfer that stops arriving", function()
		local world = NewWorld()
		local alice, bob = Join(world, "Alice"), Join(world, "Bob")
		for i = 1, 20 do Add(alice, "M" .. i, Noise(200, i)) end
		bob.ns.Confirm = function(d) d.buttons[1].fn(d.data) end
		alice.ns.SendMacros(alice.ns.AllMacros(), "WHISPER", "Bob")
		-- Alice goes offline after a few parts
		local delivered = 0
		local realFire = bob.Fire
		bob.Fire = function(event, prefix, text, ...)
			if event == "CHAT_MSG_ADDON" and text:find("^D~") then
				delivered = delivered + 1
				if delivered > 3 then return end
			end
			return realFire(event, prefix, text, ...)
		end
		Run(world)
		assert.truthy(bob.Said("stopped arriving %(3 of"))
		assert.equals(0, #bob.env.WhirkasMacroManagerDB.inbox)
	end)
end)
