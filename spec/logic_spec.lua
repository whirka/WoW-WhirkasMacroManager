local helper = require("spec.helper")
local Logic = helper.pure().Logic

local function M(name, body, scope, icon)
	return { name = name, body = body or ("/say " .. name), scope = scope or "account", icon = icon }
end

local LIMITS = { account = 120, character = 18 }

describe("planning an import", function()
	local mine = { account = { M("Heal"), M("Taunt", "/cast Taunt") }, character = { M("Mount", "/cast Horse", "character") } }

	it("adds new macros", function()
		local plan = Logic.PlanImport({ M("Fear") }, mine, { scope = "keep", conflict = "rename" }, LIMITS)
		assert.equals(1, #plan.creates)
		assert.equals("Fear", plan.creates[1].name)
		assert.equals("account", plan.creates[1].scope)
		assert.equals("create", plan.outcomes[1].what)
	end)

	it("skips macros the player already has", function()
		local plan = Logic.PlanImport({ M("Heal") }, mine, { scope = "keep", conflict = "replace" }, LIMITS)
		assert.equals("same", plan.outcomes[1].what)
		assert.equals(0, #plan.creates + #plan.edits)
	end)

	it("renames, replaces or skips a clash, as chosen", function()
		local incoming = { M("Taunt", "/cast Growl") }
		local plan = Logic.PlanImport(incoming, mine, { scope = "keep", conflict = "rename" }, LIMITS)
		assert.equals("Taunt 2", plan.creates[1].name)
		assert.equals("Taunt 2", plan.outcomes[1].name)

		plan = Logic.PlanImport(incoming, mine, { scope = "keep", conflict = "replace" }, LIMITS)
		assert.equals(1, #plan.edits)
		assert.equals("/cast Taunt", plan.edits[1].old.body)
		assert.equals("/cast Growl", plan.edits[1].macro.body)

		plan = Logic.PlanImport(incoming, mine, { scope = "keep", conflict = "skip" }, LIMITS)
		assert.equals("skip", plan.outcomes[1].what)
		assert.equals(0, #plan.creates + #plan.edits)
	end)

	it("puts macros where chosen", function()
		local plan = Logic.PlanImport({ M("Mount", "/cast Horse", "account") }, mine, { scope = "keep", conflict = "rename" }, LIMITS)
		assert.equals("create", plan.outcomes[1].what) -- an account macro: no clash with the character one
		plan = Logic.PlanImport({ M("Mount", "/cast Horse", "account") }, mine, { scope = "character", conflict = "rename" }, LIMITS)
		assert.equals("same", plan.outcomes[1].what)
	end)

	it("leaves out unticked macros and ones with problems", function()
		local unticked = M("Fear")
		unticked.skip = true
		local broken = M("Long")
		broken.problem = "too long"
		local plan = Logic.PlanImport({ unticked, broken }, mine, { scope = "keep", conflict = "rename" }, LIMITS)
		assert.equals("unticked", plan.outcomes[1].what)
		assert.equals("skip", plan.outcomes[2].what)
		assert.equals("too long", plan.outcomes[2].why)
		assert.equals(0, #plan.creates)
	end)

	it("skips what doesn't fit", function()
		local plan = Logic.PlanImport({ M("A", nil, "character"), M("B", nil, "character") }, mine,
			{ scope = "keep", conflict = "rename" }, { account = 120, character = 2 })
		assert.equals(1, #plan.creates)
		assert.equals("skip", plan.outcomes[2].what)
		assert.truthy(plan.outcomes[2].why:find("full"))
	end)

	it("restores exactly: deletes what the backup doesn't have, making room", function()
		local backup = { M("Heal"), M("Taunt", "/cast Growl"), M("New", nil, "character") }
		local plan = Logic.PlanImport(backup, mine, { scope = "keep", conflict = "rename", exact = true }, { account = 120, character = 1 })
		assert.equals("same", plan.outcomes[1].what)
		assert.equals("edit", plan.outcomes[2].what) -- exact always replaces
		assert.equals(1, #plan.deletes)
		assert.equals("Mount", plan.deletes[1].old.name)
		assert.equals(1, #plan.creates) -- the deleted one made room
		assert.equals(1, plan.counts.delete)
	end)

	it("only deletes in the scope being restored to", function()
		local plan = Logic.PlanImport({ M("Heal") }, mine, { scope = "account", conflict = "replace", exact = true }, LIMITS)
		assert.equals(1, #plan.deletes)
		assert.equals("Taunt", plan.deletes[1].old.name)
	end)

	it("counts what happens", function()
		local plan = Logic.PlanImport({ M("Heal"), M("Fear"), M("Taunt", "x") }, mine, { scope = "keep", conflict = "replace" }, LIMITS)
		assert.same({ create = 1, edit = 1, same = 1, skip = 0, unticked = 0, delete = 0, unmatched = 1 }, plan.counts)
	end)

	it("compares: says which of the player's macros each one matched, and which nothing matched", function()
		local plan = Logic.PlanImport({ M("Taunt", "/cast Growl"), M("Heal") }, mine, { scope = "keep", conflict = "replace" }, LIMITS)
		assert.equals("/cast Taunt", plan.outcomes[1].old.body)
		assert.equals("Heal", plan.outcomes[2].old.name)
		assert.equals(1, #plan.unmatched)
		assert.equals("Mount", plan.unmatched[1].old.name)
		assert.equals(0, #plan.deletes) -- not exact: they stay
	end)
end)

describe("searching", function()
	local macros = { M("Heal", "/cast Flash Heal"), M("Taunt", "/cast Growl"), M("Mount", "/run x()") }

	it("matches names and text, any case", function()
		assert.equals(3, #Logic.Filter(macros, ""))
		assert.equals(3, #Logic.Filter(macros, nil))
		assert.equals(1, #Logic.Filter(macros, "  heal "))
		assert.equals("Taunt", Logic.Filter(macros, "GROWL")[1].name)
		assert.equals(0, #Logic.Filter(macros, "nothing"))
	end)

	it("takes the text as it is, not as a pattern", function()
		assert.equals("Mount", Logic.Filter(macros, "x()")[1].name)
		assert.equals(0, #Logic.Filter(macros, "%a"))
	end)
end)

describe("saved macros", function()
	it("keep only what's needed", function()
		assert.same({ name = "A", icon = 1, body = "b", scope = "account" },
			Logic.Keep({ name = "A", icon = 1, body = "b", scope = "account", index = 7, skip = true }))
	end)

	it("are found by name, any case", function()
		local sets = { { name = "Raid" }, { name = "PvP" } }
		local set, i = Logic.FindNamed(sets, "pvp")
		assert.equals(sets[2], set)
		assert.equals(2, i)
		assert.is_nil(Logic.FindNamed(sets, "Dungeon"))
	end)
end)

describe("names", function()
	it("get a number when taken, still fitting 16 letters", function()
		assert.equals("Heal", Logic.UniqueName("Heal", {}))
		assert.equals("Heal 3", Logic.UniqueName("Heal", { Heal = true, ["Heal 2"] = true }))
		assert.equals("Sixteen letter 2", Logic.UniqueName("Sixteen letters!", { ["Sixteen letters!"] = true }))
	end)

	it("list a few for an offer", function()
		local macros = {}
		for i = 1, 40 do macros[i] = M("Macro" .. i) end
		local text = Logic.OfferNames(macros, 100)
		assert.truthy(#text <= 100)
		assert.truthy(text:find("^Macro1, Macro2"))
		assert.truthy(text:find("and %d+ more$"))
		assert.equals("A, B", Logic.OfferNames({ M("A"), M("B") }, 100))
	end)
end)

describe("text", function()
	it("shows pipes as they are", function()
		assert.equals("a || b", Logic.Plain("a | b"))
	end)

	it("finds the line worth showing", function()
		assert.equals("/cast Heal", Logic.FirstLine("#showtooltip\n\n  /cast Heal\n/say hi"))
		assert.equals("#showtooltip", Logic.FirstLine("#showtooltip"))
		assert.equals("", Logic.FirstLine(""))
	end)

	it("spots macros that run scripts", function()
		assert.is_true(Logic.RunsScripts("/cast Heal\n/run print(1)"))
		assert.is_true(Logic.RunsScripts("  /SCRIPT x()"))
		assert.is_true(Logic.RunsScripts("/click StaticPopup1Button1"))
		assert.is_false(Logic.RunsScripts("#showtooltip\n/cast Heal\n/say /run"))
	end)
end)

describe("backups", function()
	it("drop the oldest automatic ones of a character", function()
		local backups = {
			{ kind = "auto", char = "A", n = 1 }, { kind = "auto", char = "B", n = 2 },
			{ kind = "before", char = "A", n = 3 }, { kind = "manual", char = "A", n = 4 },
			{ kind = "auto", char = "A", n = 5 },
		}
		assert.equals(1, Logic.PruneBackups(backups, "A", 2))
		local left = {}
		for _, b in ipairs(backups) do left[#left + 1] = b.n end
		assert.same({ 1, 2, 3, 4 }, left)
	end)
end)

describe("messages", function()
	it("round-trip, the last field keeping any ~", function()
		local msg = Logic.Build("O", "ab12", 3, 2, "Heal, Taunt~x")
		local kind, f = Logic.Parse(msg)
		assert.equals("O", kind)
		assert.same({ "ab12", "3", "2", "Heal, Taunt~x" }, f)
		kind, f = Logic.Parse(Logic.Build("A", "ab12"))
		assert.equals("A", kind)
		assert.same({ "ab12" }, f)
	end)

	it("ignore anything malformed", function()
		assert.is_nil(Logic.Parse("Z~ab12"))
		assert.is_nil(Logic.Parse("O~ab12~3"))
		assert.is_nil(Logic.Parse("A~bad id"))
		assert.is_nil(Logic.Parse("Aab12"))
		assert.is_nil(Logic.Parse(nil))
	end)

	it("split text into parts", function()
		assert.same({ "abc", "def", "g" }, Logic.Split("abcdefg", 3))
		assert.same({}, Logic.Split("", 3))
	end)

	it("are throttled: a burst, then a steady rate", function()
		local b = Logic.NewBucket(3, 1)
		assert.equals(0, Logic.TakeToken(b, 0))
		assert.equals(0, Logic.TakeToken(b, 0))
		assert.equals(0, Logic.TakeToken(b, 0))
		assert.equals(1, Logic.TakeToken(b, 0))
		assert.equals(0, Logic.TakeToken(b, 1))
		assert.equals(0, Logic.TakeToken(b, 10))
	end)
end)

describe("offers", function()
	it("are asked about according to the setting", function()
		assert.is_true(Logic.ShouldAsk("anyone", false))
		assert.is_true(Logic.ShouldAsk("known", true))
		assert.is_false(Logic.ShouldAsk("known", false))
		assert.is_false(Logic.ShouldAsk("nobody", true))
	end)
end)

describe("settings", function()
	it("fill in what's missing, and don't merge lists", function()
		local defaults = { a = 1, nested = { b = 2 }, list = { 1, 2 } }
		local s = Logic.FillDefaults({ a = 5, nested = {}, list = { 9 } }, defaults, { list = true })
		assert.equals(5, s.a)
		assert.equals(2, s.nested.b)
		assert.same({ 9 }, s.list)
	end)

	it("cycle through choices", function()
		assert.equals("b", Logic.NextIn({ "a", "b" }, "a"))
		assert.equals("a", Logic.NextIn({ "a", "b" }, "b"))
		assert.equals("a", Logic.NextIn({ "a", "b" }, "zzz"))
	end)
end)
