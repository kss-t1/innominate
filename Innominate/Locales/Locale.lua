--[=[---------------------------------------------------------------------
  Locale — the addon's words in the player's language (docs/localization.md).
  Loaded first, before ForeverGuild.lua, so every file can take ns.L.

  THE TABLE

    local L = ns.L
    label:SetText(L["Raid Signups"])
    ns.print(L["%d players on the list"]:format(n))

  Keys ARE the English strings. A key with no translation reads as
  itself, so an untranslated string shows English, never nil. ns.L is
  read-only: translations go in Locales/es/<Area>.lua, one file per area
  (listed in the TOC between this file and the code), each adding to
  ns.Locale.es:

    local _, ns = ...
    local ES = ns.Locale.es
    ES["Raid Signups"] = "Inscripciones de banda"

  WHICH LANGUAGE

  ns.settings.language (the Settings tab, Language): "auto" or nil, the
  client's (GetLocale(): esES or esMX is Spanish, anything else English);
  "en"; or "es". SavedVariables are not there while the addon's files
  load, so the choice is made on every lookup, not once: anything built
  after ADDON_LOADED follows the setting. A string looked up while the
  files load (at file scope) gets the client's language and keeps it, so
  look strings up where they are shown, and write a file-scope label as
  ns.Lkey("English") (the key itself, marked for the coverage check),
  translating it where it is drawn: L[def.label]. Text already on screen
  when the setting changes is redrawn as each tab refreshes; a /reload
  applies it everywhere.

  WHAT NEVER GOES THROUGH L

  Anything another client, another addon, the site or saved data reads:
  addon message prefixes and payloads, SavedVariables keys and stored
  values, slash commands, export and import keys and format markers,
  strings compared with game or chat text, event, frame and texture
  names, colour codes. See docs/localization.md.
-----------------------------------------------------------------------]=]

local _, ns = ...

local Locale = {}
ns.Locale = Locale

-- Spanish: English key -> Spanish text. One table for esES and esMX:
-- the translation is neutral Spanish (docs/localization-glossary.md).
Locale.es = {}
Locale.pl = {}

-- The languages there is a table for, by the setting's value.
local TABLES = { es = Locale.es, pl = Locale.pl }

-- The clients that read Spanish when the setting is Automatic.
local SPANISH_CLIENTS = { esES = true, esMX = true }

--- The setting: "auto", "en" or "es". ns.settings is ForeverGuildDB's
--- settings from ADDON_LOADED; before then (and for any value this
--- client does not know) it is Automatic.
function Locale.setting()
    local settings = ns.settings
    local v = type(settings) == "table" and settings.language

    if v == "en" or v == "es" or v == "pl" then
        return v
    end

    return "auto"
end

--- Is the game client Spanish (esES or esMX)?
function Locale.clientSpanish()
    local code = GetLocale and GetLocale()

    return SPANISH_CLIENTS[code] == true
end

--- The language strings are shown in now: "en" or "es".
function Locale.active()
    -- INNOMINATE edition always displays Polish without Polish diacritics.
    return "pl"
end

--- The text for an English key in the active language (the key itself
--- when there is no translation). L[key] is the same.
function Locale.text(key)
    local t = TABLES.pl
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
        error("ns.L is read-only: translations go in Locales/es/<Area>.lua (ES[\"English\"] = \"Español\")", 2)
    end,
})

--- A key written where it cannot be looked up yet (a file-scope label):
--- returns it unchanged, and marks it for tests/guild/check_locale.js.
--- Translate it where it is shown: L[label].
function ns.Lkey(key)
    return key
end
