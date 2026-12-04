-- Whirka's Macro Manager: macros as text and back, for export strings and addon
-- messages. No game API: unit-tested in spec/.
--
-- An export string is "!MM2!", base64, then "!". Inside the base64:
-- length-prefixed fields (Pack), compressed with zlib (LibDeflate), whose
-- checksum catches a string cut short or changed on the way before anything
-- is imported. Base64 because the text goes through edit boxes, chat, web
-- pages and addon messages: it has no "|" (the game's escape character), no
-- line breaks and nothing a chat window mangles. The first format, "!MM1!",
-- had the fields uncompressed with an Adler-32 checksum after them; it's
-- still read. Received text is only parsed, never run as Lua.

local _, ns = ...
local Codec = {}
ns.Codec = Codec

Codec.PREFIX = "!MM2!"
Codec.LEVEL = 9 -- zlib compression level (1 fastest .. 9 smallest)
Codec.MAX_NAME = 16 -- letters in a macro's name (the game's macro window allows 16)
Codec.MAX_BODY = 255 -- letters in a macro (the game's macro window allows 255)
Codec.MAX_MACROS = 500 -- in one export
-- Characters in an export string: a full set of 138 macros of 255 letters
-- that don't compress at all is about 50000
Codec.MAX_TEXT = 80000
-- Characters once decompressed. (A small text can decompress to something
-- huge; past this it's refused.)
Codec.MAX_RAW = 200000

-- Base64 ----------------------------------------------------------------------

local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local ENC, DEC = {}, {}
for i = 1, 64 do
	local c = ALPHABET:sub(i, i)
	ENC[i - 1] = c
	DEC[c:byte()] = i - 1
end

local floor = math.floor

function Codec.ToBase64(s)
	local out = {}
	for i = 1, #s, 3 do
		local a, b, c = s:byte(i, i + 2)
		local n = a * 65536 + (b or 0) * 256 + (c or 0)
		out[#out + 1] = ENC[floor(n / 262144)] .. ENC[floor(n / 4096) % 64]
			.. (b and ENC[floor(n / 64) % 64] or "=") .. (c and ENC[n % 64] or "=")
	end
	return table.concat(out)
end

-- The decoded text, or nil when `s` isn't valid base64
function Codec.FromBase64(s)
	if #s % 4 ~= 0 then return nil end
	local out = {}
	for i = 1, #s, 4 do
		local n, pad = 0, 0
		for j = 0, 3 do
			local ch = s:byte(i + j)
			local v
			if ch == 61 then -- "=": only at the very end, at most two
				if i + 3 ~= #s or j < 2 then return nil end
				pad, v = pad + 1, 0
			else
				if pad > 0 then return nil end
				v = DEC[ch]
				if not v then return nil end
			end
			n = n * 64 + v
		end
		local a, b, c = floor(n / 65536), floor(n / 256) % 256, n % 256
		if pad == 0 then out[#out + 1] = string.char(a, b, c)
		elseif pad == 1 then out[#out + 1] = string.char(a, b)
		else out[#out + 1] = string.char(a) end
	end
	return table.concat(out)
end

-- Checksum (Adler-32, as 8 hex digits) ----------------------------------------

function Codec.Checksum(s)
	local a, b = 1, 0
	for i = 1, #s do
		a = (a + s:byte(i)) % 65521
		b = (b + a) % 65521
	end
	-- (two halves: a 32-bit number may not fit %x on every Lua build)
	return ("%04x%04x"):format(b, a)
end

-- Fields: "<length>:<text>" one after another ----------------------------------

function Codec.Pack(fields)
	local out = {}
	for i, f in ipairs(fields) do
		f = tostring(f)
		out[i] = #f .. ":" .. f
	end
	return table.concat(out)
end

-- The fields, or nil when `s` isn't a well-formed pack (or has more than
-- maxFields fields)
function Codec.Unpack(s, maxFields)
	local fields, pos = {}, 1
	while pos <= #s do
		local len, start = s:match("^(%d+):()", pos)
		if not len or #len > 7 then return nil end
		local stop = start + tonumber(len) - 1
		if stop > #s then return nil end
		fields[#fields + 1] = s:sub(start, stop)
		if maxFields and #fields > maxFields then return nil end
		pos = stop + 1
	end
	return fields
end

-- Text ------------------------------------------------------------------------

-- Letters (UTF-8 characters) in `s`
function Codec.Length(s)
	return select(2, s:gsub("[^\128-\191]", ""))
end

-- The first `n` letters of `s`, never cutting a character in half
function Codec.TruncateChars(s, n)
	local count, i = 0, 1
	while i <= #s do
		local c = s:byte(i)
		count = count + 1
		if count > n then return s:sub(1, i - 1) end
		i = i + (c >= 240 and 4 or c >= 224 and 3 or c >= 192 and 2 or 1)
	end
	return s
end

-- Macros ----------------------------------------------------------------------

local SCOPE_CODE = { account = "a", character = "c" }
local SCOPE_NAME = { a = "account", c = "character" }

-- A macro from outside (an import, a message, a backup) made safe for the
-- game: { name, icon, body, scope }, with `problem` set when it can't be
-- imported as it is.
function Codec.CleanMacro(m)
	local name = type(m.name) == "string" and m.name or ""
	name = name:gsub("%c", " "):match("^%s*(.-)%s*$")
	if name == "" then name = "Imported" end
	name = Codec.TruncateChars(name, Codec.MAX_NAME)

	local body = type(m.body) == "string" and m.body or ""
	body = body:gsub("\r\n?", "\n"):gsub("[%z\1-\8\11\12\14-\31\127]", "")

	-- An icon is a texture file ID, or a texture name or path
	local icon = m.icon
	if type(icon) == "string" and icon:match("^%d+$") then icon = tonumber(icon) end
	if type(icon) == "number" then
		if icon < 1 or icon % 1 ~= 0 or icon > 2147483647 then icon = nil end
	elseif type(icon) == "string" then
		if #icon > 200 or not icon:match("^[%w_%-%.\\/ ]+$") then icon = nil end
	else
		icon = nil
	end

	local out = { name = name, icon = icon, body = body, scope = m.scope == "character" and "character" or "account" }
	local length = Codec.Length(body)
	if length > Codec.MAX_BODY then
		out.problem = ("it's %d letters long; a macro can have %d"):format(length, Codec.MAX_BODY)
	end
	return out
end

local function MacroFields(macros)
	local fields = { "MM", "1", #macros }
	for _, m in ipairs(macros) do
		local icon = m.icon ~= nil and tostring(m.icon) or ""
		fields[#fields + 1] = Codec.Pack({ m.name or "", icon, SCOPE_CODE[m.scope] or "a", m.body or "" })
	end
	return fields
end

-- A short code that changes whenever any of the macros does
function Codec.Fingerprint(macros)
	return Codec.Checksum(Codec.Pack(MacroFields(macros)))
end

local function Deflate()
	return LibStub and LibStub:GetLibrary("LibDeflate", true)
end

-- macros: { { name, icon, body, scope = "account" or "character" }, ... }
-- (the closing "!" marks the end, so text pasted right after it isn't read
-- as part of the export)
function Codec.Encode(macros)
	local raw = Codec.Pack(MacroFields(macros))
	local LD = Deflate()
	if not LD then return Codec.EncodeV1(macros) end
	return Codec.PREFIX .. Codec.ToBase64(LD:CompressZlib(raw, { level = Codec.LEVEL })) .. "!"
end

-- The first format: not compressed. Still read; written only if LibDeflate
-- is missing.
function Codec.EncodeV1(macros)
	local raw = Codec.Pack(MacroFields(macros))
	return "!MM1!" .. Codec.ToBase64(raw .. Codec.Checksum(raw)) .. "!"
end

local DAMAGED = "the text is damaged or cut short"
local NEWER = "it was made by a newer version of Whirka's Macro Manager: update the addon"

-- The macros in an export string (cleaned with CleanMacro), or nil and why
-- not, in words for the player. Spaces and line breaks in the text are
-- ignored, and so is anything around the export.
function Codec.Decode(text)
	if type(text) ~= "string" then return nil, "there's nothing to import" end
	text = text:gsub("%s+", "")
	local version, data = text:match("!MM(%d+)!([%w%+/=]*)")
	if not version then return nil, "this isn't a Whirka's Macro Manager export (one starts with " .. Codec.PREFIX .. ")" end
	if version ~= "1" and version ~= "2" then return nil, NEWER end
	if #data > Codec.MAX_TEXT then return nil, "it's too long" end
	local raw = Codec.FromBase64(data)
	if not raw or #raw < 9 then return nil, DAMAGED end

	local packed
	if version == "1" then
		local sum
		packed, sum = raw:sub(1, -9), raw:sub(-8)
		if Codec.Checksum(packed) ~= sum then return nil, DAMAGED end
	else
		local LD = Deflate()
		if not LD then return nil, "the compression library is missing: reinstall the addon" end
		-- (zlib carries its own checksum: a damaged text gives nil)
		local ok, out, extra = pcall(LD.DecompressZlib, LD, raw)
		if not (ok and type(out) == "string" and extra == 0) then return nil, DAMAGED end
		if #out > Codec.MAX_RAW then return nil, "it's too long" end
		packed = out
	end

	local fields = Codec.Unpack(packed, Codec.MAX_MACROS + 3)
	local n = fields and tonumber(fields[3])
	if not (n and fields[1] == "MM" and n == #fields - 3) then return nil, "the text is damaged" end
	if fields[2] ~= "1" then return nil, NEWER end
	local macros = {}
	for i = 1, n do
		-- (later versions may add fields to a macro: they're ignored here)
		local f = Codec.Unpack(fields[3 + i], 32)
		if not f or #f < 4 then return nil, "the text is damaged" end
		macros[i] = Codec.CleanMacro({ name = f[1], icon = f[2] ~= "" and f[2] or nil, scope = SCOPE_NAME[f[3]], body = f[4] })
	end
	if n == 0 then return nil, "it has no macros in it" end
	return macros
end
