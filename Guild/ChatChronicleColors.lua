-- INNOMINATE: local chat presentation only. Never sends coloured payloads.
local _, ns = ...
local function paint(text, colour)
    return "|cff"..colour..text.."|r"
end
local function highlight(_, event, message, sender, ...)
    if not ns.usable(message) or type(message) ~= "string" then return false end
    if message:find("[ZAKON PVP]",1,true) then
        -- Ensure only our own tagged guild notices are formatted.
        message = message:gsub("%[ZAKON PVP%]", paint("[ZAKON PVP]","ffd369"))
        message = message:gsub("Healer", paint("Healer","50f59a"))
        message = message:gsub("DPS", paint("DPS","ff5555"))
        message = message:gsub("Tank", paint("Tank","74bdff"))
        message = message:gsub("(Grupa %d+/%d+)", paint("%1","f9d87c"))
        return false, message, sender, ...
    end
    if message:find("[KRONIKI",1,true) then
        message = message:gsub("%[KRONIKI ZAKONU%]",paint("[KRONIKI ZAKONU]","ffd369"))
        message = message:gsub("%[KRONIKI%]",paint("[KRONIKI]","ffd369"))
        message = message:gsub("(Total score: %d+[%.%d]* PD)",paint("%1","80f5b3"))
        message = message:gsub("(PvP:[%d%.]+)",paint("%1","ff9292"))
        message = message:gsub("(Cr:[%d%.]+)",paint("%1","ffcc80"))
        message = message:gsub("(Dz:[%d%.]+)",paint("%1","8bd5ff"))
        message = message:gsub("(GS:[%d%.]+)",paint("%1","d7a7ff"))
        return false, message, sender, ...
    end
    return false
end
ns.onReady(function()
    if ChatFrame_AddMessageEventFilter then
        ChatFrame_AddMessageEventFilter("CHAT_MSG_GUILD",highlight)
    end
end)
