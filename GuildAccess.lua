-- INNOMINATE 1.5.8: guild-only access control.
-- This is a client-side restriction, not cryptographic copy protection.
local _, ns = ...

local A = {}
ns.Access = A
A.REQUIRED_GUILD = "INNOMINATE"

local lastAccess = nil

function A.allowed()
    if not IsInGuild or not IsInGuild() or not GetGuildInfo then
        return false
    end
    local guild = GetGuildInfo("player")
    if not ns.usable(guild) or type(guild) ~= "string" then
        return false -- the guild name may not yet be available during login
    end
    return guild:match("^%s*(.-)%s*$"):upper() == A.REQUIRED_GUILD
end

function A.check(showMessage)
    if A.allowed() then
        return true
    end
    if showMessage then
        ns.print("Dostep zablokowany. Ten addon jest przeznaczony wylacznie dla czlonkow gildii INNOMINATE.", ns.C.warn)
    end
    return false
end

function A.refresh()
    local allowed = A.allowed()
    if allowed == lastAccess then
        return
    end
    lastAccess = allowed

    -- Block any previously opened window, music, minimap button and tooltip.
    if not allowed then
        if ns.UI and ns.UI.hide then ns.UI.hide() end
        if ns.Music and ns.Music.playing then ns.Music.stop() end
        -- Automatic access changes are silent; keep the membership restriction.
    end
    if ns.Minimap and ns.Minimap.refresh then ns.Minimap.refresh() end
    if allowed and ns.db then
        -- Re-enable background synchronization after joining during a session.
        ns.Performance.after("Timer GuildAccess:48", 2, function()
            if A.allowed() then
                if ns.Comms and ns.Comms.refresh then ns.Comms.refresh(true) end
                if ns.layers and ns.layers.Comms and ns.layers.Comms.refresh then
                    ns.layers.Comms.refresh(true)
                end
            end
        end)
    end
    if ns.notify then ns.notify() end
end

ns.on("PLAYER_LOGIN", A.refresh)
ns.on("PLAYER_GUILD_UPDATE", A.refresh)
ns.on("GUILD_ROSTER_UPDATE", A.refresh)
ns.on("PLAYER_ENTERING_WORLD", A.refresh)

-- Some clients learn their guild name after PLAYER_LOGIN and do not fire
-- a fresh PLAYER_GUILD_UPDATE. Also catch leaving the guild mid-session.
ns.Performance.ticker("Timer GuildAccess:67", 2, A.refresh)
