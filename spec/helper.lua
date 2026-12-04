-- Loads addon files the way the game does: each gets (addon name, shared ns).
local helper = {}

function helper.load(file, ns)
	ns = ns or {}
	local chunk = assert(loadfile(file))
	chunk("WhirkasMacroManager", ns)
	return ns
end

-- Codec and Logic, which need no game API (only the bundled LibDeflate)
function helper.pure()
	dofile("Libs/LibStub/LibStub.lua")
	dofile("Libs/LibDeflate/LibDeflate.lua")
	local ns = helper.load("Codec.lua")
	helper.load("Logic.lua", ns)
	return ns
end

return helper
