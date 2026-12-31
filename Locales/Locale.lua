--[=[---------------------------------------------------------------------
  Locale — the addon's words in the player's language.
  Loaded first, before the code files, so every file can take ns.L.

  THE TABLE

    local L = ns.L
    label:SetText(L["Raid Signups"])
    ns.print(L["%d players on the list"]:format(n))

  Keys ARE the English strings. A key with no translation reads as
  itself, so an untranslated string shows English, never nil. ns.L is
  read-only: translations go in Locales/<code>/<File>.lua (listed in the
  TOC between this file and the code), each adding to ns.Locale.<code>:

    local _, ns = ...
    local PL = ns.Locale.pl
    PL["Raid Signups"] = "Zapisy na rajdy"

  WHICH LANGUAGE

  Polish (DEFAULT) unless ns.settings.language names another language
  in LANGUAGES. Only Polish exists today. SavedVariables are not there
  while the addon's files load, so the choice is made on every lookup:
  anything built after ADDON_LOADED follows the setting. A string looked
  up at file scope gets the default and keeps it, so look strings up
  where they are shown, and write a file-scope label as
  ns.Lkey("English") (the key itself), translating it where it is drawn:
  L[def.label].

  ADDING A LANGUAGE

    1. Add Locale.<code> = {} below and put it in LANGUAGES.
    2. Add Locales/<code>/<File>.lua files and list them in the TOC.
    3. Add the language to LANGUAGES in TabSettings.lua; the Language
       section shows itself once there is more than one.

  WHAT NEVER GOES THROUGH L

  Anything another client, another addon, the site or saved data reads:
  addon message prefixes and payloads, SavedVariables keys and stored
  values, slash commands, export and import keys and format markers,
  strings compared with game or chat text, event, frame and texture
  names, colour codes.
-----------------------------------------------------------------------]=]

local _, ns = ...

local Locale = {}
ns.Locale = Locale

-- English key -> Polish text (without Polish diacritics: the Forever
-- client's fonts lack them).
Locale.pl = {}

-- The languages there is a table for, by the setting's value. English
-- needs none: its text is the keys.
local LANGUAGES = { pl = Locale.pl }
local DEFAULT = "pl"

--- The setting, when it names a language there is a table for, else
--- the default. ns.settings is ForeverGuildDB's settings from
--- ADDON_LOADED; values left by older versions ("auto", "en", "es")
--- fall back to the default.
function Locale.setting()
    local settings = ns.settings
    local v = type(settings) == "table" and settings.language

    if type(v) == "string" and LANGUAGES[v] then
        return v
    end

    return DEFAULT
end

--- The language strings are shown in now.
function Locale.active()
    return Locale.setting()
end

--- The text for an English key in the active language (the key itself
--- when there is no translation). L[key] is the same.
function Locale.text(key)
    local t = LANGUAGES[Locale.active()]
    local value = (t and t[key]) or key
    -- Replace remaining visible legacy addon branding and old help commands.
    -- The internal communication identifier stays unchanged for compatibility.
    if type(value) == "string" then
        value = value:gsub("ForeverGuild%+", "INNOMINATE")
        value = value:gsub("ForeverGuild", "INNOMINATE")
        value = value:gsub("/fg", "/innominate")
        -- Font fallback for unsupported characters on the WoW Forever client.
        -- External character, quest, item and zone names are not touched.
        value = value:gsub("…", "..."):gsub("—", "-")
        value = value:gsub("·", "*")
        value = value:gsub("„", "'"):gsub("”", "'")
    end
    return value
end

ns.L = setmetatable({}, {
    __index = function(_, key)
        return Locale.text(key)
    end,
    __newindex = function()
        error("ns.L is read-only: translations go in Locales/<code>/<File>.lua (PL[\"English\"] = \"Polski\")", 2)
    end,
})

--- A key written where it cannot be looked up yet (a file-scope label):
--- returns it unchanged.
--- Translate it where it is shown: L[label].
function ns.Lkey(key)
    return key
end

function Locale.characterCount(n)
    if n == 1 then return ns.L["1 character"] end
    local units, lastTwo = n % 10, n % 100
    if Locale.active() == "pl" and units >= 2 and units <= 4 and (lastTwo < 12 or lastTwo > 14) then
        return ("%d postacie"):format(n)
    end
    return ns.L["%d characters"]:format(n)
end
