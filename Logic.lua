-- Whirka's Macro Manager: the decisions, with no game API (unit-tested in spec/): what
-- an import does to your macros, which backups are dropped, the addon message
-- format and the send throttle. Put new testable logic here.

local _, ns = ...
local Codec = ns.Codec
local Logic = {}
ns.Logic = Logic

Logic.SCOPES = { "account", "character" }

-- Settings --------------------------------------------------------------------

function Logic.Copy(t)
	if type(t) ~= "table" then return t end
	local out = {}
	for k, v in pairs(t) do out[k] = Logic.Copy(v) end
	return out
end

-- Fills in missing settings from the defaults. Tables named in listKeys are
-- lists: filled only when missing, never merged with the defaults.
function Logic.FillDefaults(t, defaults, listKeys)
	for k, v in pairs(defaults) do
		if type(v) == "table" then
			if type(t[k]) ~= "table" then t[k] = Logic.Copy(v)
			elseif not (listKeys and listKeys[k]) then Logic.FillDefaults(t[k], v, listKeys) end
		elseif t[k] == nil then
			t[k] = v
		end
	end
	return t
end

-- The next value after `current` in `values` (wrapping round)
function Logic.NextIn(values, current)
	for i, v in ipairs(values) do
		if v == current then return values[i % #values + 1] end
	end
	return values[1]
end

-- Text ------------------------------------------------------------------------

-- Text from outside shown as it is: "|" would start the game's colour codes,
-- links and textures
function Logic.Plain(s)
	return (tostring(s or ""):gsub("|", "||"))
end

-- A macro's first line worth showing in a list (skipping #showtooltip and
-- the like when there's more)
function Logic.FirstLine(body)
	local first
	for line in ((body or "") .. "\n"):gmatch("(.-)\n") do
		line = line:match("^%s*(.-)%s*$")
		if line ~= "" then
			first = first or line
			if not line:find("^#") then return line end
		end
	end
	return first or ""
end

-- Slash commands that run Lua or press buttons for you: imported macros using
-- them get a warning, as they can do anything an addon can
local RISKY = { run = true, script = true, console = true, dump = true, tinspect = true, click = true }

function Logic.RunsScripts(body)
	for line in ((body or "") .. "\n"):gmatch("(.-)\n") do
		local cmd = line:match("^%s*/(%a+)")
		if cmd and RISKY[cmd:lower()] then return true end
	end
	return false
end

-- A few names for an offer ("Heal, Taunt, and 3 more"), at most maxBytes long
function Logic.OfferNames(macros, maxBytes)
	local names, used = {}, 0
	for i, m in ipairs(macros) do
		local name = m.name or "?"
		local extra = #name + (i > 1 and 2 or 0)
		if used + extra > maxBytes - 16 then
			if #names == 0 then return ("%d macros"):format(#macros) end
			return table.concat(names, ", ") .. (", and %d more"):format(#macros - i + 1)
		end
		names[#names + 1] = name
		used = used + extra
	end
	return table.concat(names, ", ")
end

-- `name`, or "name 2", "name 3"... when `taken[name]`, shortened to fit a
-- macro name
function Logic.UniqueName(name, taken)
	if not taken[name] then return name end
	for n = 2, 999 do
		local suffix = " " .. n
		local candidate = Codec.TruncateChars(name, Codec.MAX_NAME - #suffix) .. suffix
		if not taken[candidate] then return candidate end
	end
	return name
end

-- Importing -------------------------------------------------------------------

local function SameIcon(a, b)
	return tostring(a or "") == tostring(b or "")
end

-- What importing `incoming` would do, without doing it.
--   incoming: macros { name, icon, body, scope, problem }; unticked ones have skip = true
--   existing: { account = { macros }, character = { macros } }: the player's now
--   opts.scope: "keep" (where each macro says), "account" or "character"
--   opts.conflict: for a macro with the same name as one of the player's:
--     "replace" it, "rename" the new one, or "skip" the new one
--   opts.exact: restoring a backup exactly: the player's macros that nothing
--     here matches are deleted (in the target scope only, when opts.scope
--     names one). Implies "replace".
--   limits: { account = 120, character = 18 }: how many macros fit
-- Returns a plan: creates { scope, name, macro }, edits { scope, old, macro },
-- deletes { scope, old }, outcomes (one per incoming macro: what = "create",
-- "edit", "same", "skip" or "unticked", name, scope, why, and old: the
-- player's macro it matched), unmatched (the player's macros in the target
-- scopes that nothing here matches: { scope, old }, deleted when exact) and
-- counts.
function Logic.PlanImport(incoming, existing, opts, limits)
	local conflict = opts.exact and "replace" or opts.conflict or "rename"
	local plan = { creates = {}, edits = {}, deletes = {}, outcomes = {}, unmatched = {},
		counts = { create = 0, edit = 0, same = 0, skip = 0, unticked = 0, delete = 0, unmatched = 0 } }

	local pool, taken, free = {}, {}, {}
	for _, scope in ipairs(Logic.SCOPES) do
		pool[scope], taken[scope] = {}, {}
		for _, m in ipairs(existing[scope] or {}) do
			table.insert(pool[scope], { m = m })
			taken[scope][m.name] = true
		end
		free[scope] = (limits[scope] or 0) - #pool[scope]
	end

	-- The player's macro an incoming one clashes with: the same name and
	-- text if there is one, else the same name. Each is matched once.
	local function Match(scope, m)
		local byName
		for _, e in ipairs(pool[scope]) do
			if not e.used and e.m.name == m.name then
				if e.m.body == m.body then return e, true end
				byName = byName or e
			end
		end
		return byName, false
	end

	for i, m in ipairs(incoming) do
		local scope = (opts.scope == "account" or opts.scope == "character") and opts.scope or m.scope or "account"
		local out = { scope = scope, name = m.name }
		plan.outcomes[i] = out
		if m.skip then
			out.what = "unticked"
		elseif m.problem then
			out.what, out.why = "skip", m.problem
		else
			local e, sameText = Match(scope, m)
			out.old = e and e.m
			if e and sameText and SameIcon(e.m.icon, m.icon) then
				e.used = true
				out.what = "same"
			elseif e and conflict == "replace" then
				e.used = true
				out.what = "edit"
				table.insert(plan.edits, { scope = scope, old = e.m, macro = m })
			elseif e and conflict == "skip" then
				e.used = true
				out.what, out.why = "skip", "you have one with this name"
			else
				if e then out.name = Logic.UniqueName(m.name, taken[scope]) end
				taken[scope][out.name] = true
				out.what = "create"
				table.insert(plan.creates, { scope = scope, name = out.name, macro = m, outcome = out })
			end
		end
	end

	for _, scope in ipairs(Logic.SCOPES) do
		if opts.scope == "keep" or opts.scope == nil or opts.scope == scope then
			for _, e in ipairs(pool[scope]) do
				if not e.used then
					table.insert(plan.unmatched, { scope = scope, old = e.m })
					if opts.exact then
						table.insert(plan.deletes, { scope = scope, old = e.m })
						free[scope] = free[scope] + 1
					end
				end
			end
		end
	end

	-- No room: the last new macros in a full scope are skipped
	local creates = {}
	for _, c in ipairs(plan.creates) do
		if free[c.scope] > 0 then
			free[c.scope] = free[c.scope] - 1
			table.insert(creates, c)
		else
			c.outcome.what = "skip"
			c.outcome.why = ("no room: your %s macros are full (%d)"):format(c.scope, limits[c.scope] or 0)
		end
	end
	plan.creates = creates

	for _, out in ipairs(plan.outcomes) do
		plan.counts[out.what] = plan.counts[out.what] + 1
	end
	plan.counts.delete = #plan.deletes
	plan.counts.unmatched = #plan.unmatched
	return plan
end

-- Macros whose name or text contains `query` (any case; plain text, not a
-- pattern). All of them for an empty query.
function Logic.Filter(macros, query)
	query = (query or ""):match("^%s*(.-)%s*$"):lower()
	if query == "" then return macros end
	local out = {}
	for _, m in ipairs(macros) do
		if (m.name or ""):lower():find(query, 1, true) or (m.body or ""):lower():find(query, 1, true) then
			table.insert(out, m)
		end
	end
	return out
end

-- A macro as it's kept in the saved data (backups, sets, storage): only
-- what's needed to put it back
function Logic.Keep(m)
	return { name = m.name, icon = m.icon, body = m.body, scope = m.scope }
end

-- The entry in `list` (sets) named `name`, any case
function Logic.FindNamed(list, name)
	name = name:lower()
	for i, x in ipairs(list) do
		if (x.name or ""):lower() == name then return x, i end
	end
end

-- Backups ---------------------------------------------------------------------

-- Drops the oldest automatic backups of `char` past `keep` (backups are
-- newest first; those made by hand or marked "keep" stay). Returns how many
-- went.
function Logic.PruneBackups(backups, char, keep)
	local kept, seen, removed = {}, 0, 0
	for _, b in ipairs(backups) do
		if b.kind ~= "manual" and b.char == char then
			seen = seen + 1
			if seen > keep then removed = removed + 1 else table.insert(kept, b) end
		else
			table.insert(kept, b)
		end
	end
	for i = #backups, 1, -1 do backups[i] = nil end
	for i, b in ipairs(kept) do backups[i] = b end
	return removed
end

-- Addon messages --------------------------------------------------------------
-- "<kind>~<field>~<field>...". The last field may contain "~".
--   O~id~chunks~count~names   an offer
--   A~id / N~id / B~id        accepted / declined / busy with another
--   D~id~n~text               part n of the export string
--   K~id / F~id~reason        received / couldn't read it

local FIELDS = { O = 4, A = 1, N = 1, B = 1, D = 3, K = 1, F = 2 }

function Logic.Build(kind, ...)
	local parts = { kind, ... }
	for i = 2, #parts do parts[i] = tostring(parts[i]) end
	return table.concat(parts, "~")
end

-- kind and fields, or nil for anything that isn't a well-formed message
function Logic.Parse(msg)
	if type(msg) ~= "string" then return nil end
	local kind = msg:sub(1, 1)
	local n = FIELDS[kind]
	if not n or msg:sub(2, 2) ~= "~" then return nil end
	local fields, pos = {}, 3
	for i = 1, n do
		if i == n then
			fields[i] = msg:sub(pos)
		else
			local stop = msg:find("~", pos, true)
			if not stop then return nil end
			fields[i] = msg:sub(pos, stop - 1)
			pos = stop + 1
		end
	end
	if not fields[1]:match("^%w+$") or #fields[1] > 16 then return nil end
	return kind, fields
end

-- Splits text into pieces of at most `size` characters
function Logic.Split(text, size)
	local parts = {}
	for i = 1, #text, size do parts[#parts + 1] = text:sub(i, i + size - 1) end
	return parts
end

-- A token bucket: `burst` messages at once, then `perSecond`
function Logic.NewBucket(burst, perSecond)
	return { tokens = burst, burst = burst, rate = perSecond }
end

-- Takes a token: 0 when a message may go now, else the seconds to wait
function Logic.TakeToken(b, now)
	if b.at then b.tokens = math.min(b.burst, b.tokens + (now - b.at) * b.rate) end
	b.at = now
	if b.tokens >= 1 then
		b.tokens = b.tokens - 1
		return 0
	end
	return (1 - b.tokens) / b.rate
end

-- Whether an offer from someone is shown (else it's declined without asking).
-- known: they're a friend, in the guild or in the group.
function Logic.ShouldAsk(policy, known)
	if policy == "nobody" then return false end
	if policy == "known" then return known and true or false end
	return true
end
