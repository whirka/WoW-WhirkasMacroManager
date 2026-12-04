local helper = require("spec.helper")
local Codec = helper.pure().Codec

describe("base64", function()
	it("matches the standard test vectors", function()
		local vectors = { [""] = "", f = "Zg==", fo = "Zm8=", foo = "Zm9v", foob = "Zm9vYg==", fooba = "Zm9vYmE=", foobar = "Zm9vYmFy" }
		for plain, encoded in pairs(vectors) do
			assert.equals(encoded, Codec.ToBase64(plain))
			assert.equals(plain, Codec.FromBase64(encoded))
		end
	end)

	it("round-trips every byte", function()
		local bytes = {}
		for i = 0, 255 do bytes[#bytes + 1] = string.char(i) end
		local s = table.concat(bytes)
		assert.equals(s, Codec.FromBase64(Codec.ToBase64(s)))
	end)

	it("refuses text that isn't base64", function()
		assert.is_nil(Codec.FromBase64("Zm9")) -- wrong length
		assert.is_nil(Codec.FromBase64("Zm9|")) -- bad character
		assert.is_nil(Codec.FromBase64("Z===")) -- too much padding
		assert.is_nil(Codec.FromBase64("Zg==Zm9v")) -- padding in the middle
		assert.is_nil(Codec.FromBase64("Zm=v")) -- data after padding
	end)
end)

describe("checksum", function()
	it("is Adler-32", function()
		assert.equals("11e60398", Codec.Checksum("Wikipedia"))
		assert.equals("00000001", Codec.Checksum(""))
	end)
end)

describe("pack", function()
	it("round-trips any fields", function()
		local fields = { "", "a:b", "12:34", "line\nbreak", ("x"):rep(300) }
		assert.same(fields, Codec.Unpack(Codec.Pack(fields)))
	end)

	it("refuses broken packs", function()
		assert.is_nil(Codec.Unpack("5:abc")) -- cut short
		assert.is_nil(Codec.Unpack("abc")) -- no length
		assert.is_nil(Codec.Unpack("1:a1:b1:c", 2)) -- too many fields
	end)
end)

describe("text", function()
	it("counts and cuts letters, not bytes", function()
		assert.equals(5, Codec.Length("héllo"))
		assert.equals("hé", Codec.TruncateChars("héllo", 2))
		assert.equals("Привет", Codec.TruncateChars("Приветствую", 6))
		assert.equals("abc", Codec.TruncateChars("abc", 16))
	end)
end)

describe("macros", function()
	local macros = {
		{ name = "Heal", icon = 135907, body = "#showtooltip\n/cast [@mouseover,help] Heal", scope = "account" },
		{ name = "Pipes | and ~", icon = "INV_Misc_QuestionMark", body = "/say a || b ~ c\n/run print(1)", scope = "character" },
		{ name = "Héros", body = "/dance", scope = "account" },
	}

	it("round-trip through an export string", function()
		local text = Codec.Encode(macros)
		assert.truthy(text:find("^!MM1![%w%+/=]+!$"))
		local back = assert(Codec.Decode(text))
		assert.equals(3, #back)
		for i, m in ipairs(macros) do
			assert.equals(m.name, back[i].name)
			assert.equals(m.body, back[i].body)
			assert.equals(m.scope, back[i].scope)
			assert.equals(m.icon, back[i].icon)
		end
	end)

	it("survive line breaks, spaces and text around the export", function()
		local text = Codec.Encode(macros)
		local wrapped = "Here you go:\n" .. text:sub(1, 40) .. "\n  " .. text:sub(41, 90) .. " \r\n" .. text:sub(91) .. "\nenjoy"
		assert.equals(3, #assert(Codec.Decode(wrapped)))
		assert.equals(3, #assert(Codec.Decode(text:sub(1, -2)))) -- the closing "!" lost
	end)

	it("are refused when the text was changed or cut short", function()
		local text = Codec.Encode(macros)
		local pos = 30
		local changed = text:sub(1, pos - 1) .. (text:sub(pos, pos) == "A" and "B" or "A") .. text:sub(pos + 1)
		local ok, err = Codec.Decode(changed)
		assert.is_nil(ok)
		assert.truthy(err:find("damaged"))
		assert.is_nil((Codec.Decode(text:sub(1, #text - 12))))
	end)

	it("explain what's wrong with text that isn't an export", function()
		local _, err = Codec.Decode("hello")
		assert.truthy(err:find("isn't a Whirka's Macro Manager export"))
		_, err = Codec.Decode("!MM2!abcd")
		assert.truthy(err:find("newer version"))
		_, err = Codec.Decode(nil)
		assert.truthy(err)
		_, err = Codec.Decode(Codec.Encode({}))
		assert.truthy(err:find("no macros"))
	end)

	it("are cleaned on the way in", function()
		local m = Codec.CleanMacro({ name = "  A very long macro name here ", icon = "bad|icon", body = "/say hi\r\n/wave\0", scope = "elsewhere" })
		assert.equals("A very long macr", m.name)
		assert.is_nil(m.icon)
		assert.equals("/say hi\n/wave", m.body)
		assert.equals("account", m.scope)
		assert.is_nil(m.problem)
		assert.equals("Imported", Codec.CleanMacro({ name = "\n" }).name)
		assert.equals(135907, Codec.CleanMacro({ icon = "135907" }).icon)
		assert.equals("Interface\\Icons\\Spell_Holy_Heal", Codec.CleanMacro({ icon = "Interface\\Icons\\Spell_Holy_Heal" }).icon)
	end)

	it("too long for the game are marked, not cut", function()
		local m = Codec.CleanMacro({ name = "Long", body = ("x"):rep(256) })
		assert.equals(256, #m.body)
		assert.truthy(m.problem:find("256"))
	end)

	it("have a fingerprint that changes with any macro", function()
		local a = Codec.Fingerprint(macros)
		assert.equals(a, Codec.Fingerprint(macros))
		local changed = { macros[1], macros[2], { name = "Héros", body = "/dance\n/cheer", scope = "account" } }
		assert.are_not.equals(a, Codec.Fingerprint(changed))
	end)
end)
