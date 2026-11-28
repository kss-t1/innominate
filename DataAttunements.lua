--[=[---------------------------------------------------------------------
  DataAttunements — the attunements and keys the addon ships
  (design/2.0.1.md §3), researched 2026-10-24 (design/2.0.1-research/
  attunements.md has each id's source and how sure it is).

  APPEND ONLY

  An attunement's place in ns.AttunementData.list is its bit in every
  character's shared attunement set (Config's T items): never reorder or
  remove an entry, only add at the end (at most Config.limits.
  attunementBits, 64). An addon update with more entries reads an older
  client's set as "unknown" past its end (the set's known bits). Each
  entry's n is its place (checked by the tests); the next one is n + 1,
  and `catalogue` goes up with it.

  Each entry:
    { n, id = "mc", short = "MC", name = "Molten Core", kind = "raid" | "key",
      quests = { questID, ... }           either faction's: any completed is done
      questsAlliance / questsHorde        the same, for that faction's characters
      items = { itemID, ... }             in the bags, the keyring or the bank: done
      how = "Attunement to the Core"      the quest or item, for the tooltip
      live = true | false }               advice for the views, not a check: false
                                          is content not announced for Forever yet,
                                          so a missing attunement is no failing

  How an entry is checked is Attunements.lua's: done when any quest of the
  character's faction is flagged completed or any item is held. An entry
  with no ids at all cannot be checked, and stays unknown.

  The tenth entry, the Dalaran Sewer Key, is Forever's own and not one
  the spec named: the owner said every attunement known today ships
  (2026-10-24), and this one is.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local AttunementData = { catalogue = 1 }

AttunementData.list = {
    -- ------------------------------------------------------------ raids
    {
        n = 1, id = "mc", short = "MC", name = ns.Lkey("Molten Core"), kind = "raid",
        quests = { 7848 },                  -- Attunement to the Core
        how = "Attunement to the Core",
        live = false,                       -- not on Blizzard's roadmap by name yet
    },
    {
        n = 2, id = "ony", short = "Ony", name = ns.Lkey("Onyxia's Lair"), kind = "raid",
        questsAlliance = { 6502 },          -- Drakefire Amulet (the Alliance chain's last)
        questsHorde = { 6602 },             -- Blood of the Black Dragon Champion (the Horde's)
        items = { 16309 },                  -- Drakefire Amulet
        how = "Drakefire Amulet",
        live = true,                        -- opens 2026-12-09
    },
    {
        n = 3, id = "bwl", short = "BWL", name = ns.Lkey("Blackwing Lair"), kind = "raid",
        quests = { 7761 },                  -- Blackhand's Command
        how = "Blackhand's Command",
        live = false,
    },
    {
        n = 4, id = "naxx", short = "Naxx", name = "Naxxramas", kind = "raid",
        quests = { 9121, 9122, 9123 },      -- The Dread Citadel - Naxxramas (Honored, Revered, Exalted): any one
        how = "The Dread Citadel - Naxxramas",
        live = false,
    },
    -- ------------------------------------------------------------- keys
    {
        n = 5, id = "ubrs", short = "UBRS", name = ns.Lkey("Upper Blackrock Spire"), kind = "key",
        quests = { 4743 },                  -- Seal of Ascension
        items = { 12344 },                  -- Seal of Ascension
        how = "Seal of Ascension",
        live = false,                       -- in the client's data, not on the beta's dungeon list
    },
    {
        n = 6, id = "scholo", short = "Scholo", name = "Scholomance", kind = "key",
        questsAlliance = { 5505 },          -- The Key to Scholomance
        questsHorde = { 5511 },
        items = { 13704 },                  -- Skeleton Key
        how = "Skeleton Key",
        live = true,
    },
    {
        n = 7, id = "brd", short = "BRD", name = ns.Lkey("Blackrock Depths"), kind = "key",
        quests = { 3802 },                  -- Dark Iron Legacy: its reward is the Shadowforge Key
        items = { 11000 },                  -- Shadowforge Key
        how = "Shadowforge Key",
        live = true,
    },
    {
        n = 8, id = "dm", short = "DM", name = ns.Lkey("Dire Maul"), kind = "key",
        items = { 18249 },                  -- Crescent Key
        how = "Crescent Key",
        live = true,
    },
    {
        n = 9, id = "strat", short = "Strat", name = "Stratholme", kind = "key",
        items = { 12382 },                  -- Key to the City
        how = "Key to the City",
        live = true,
    },
    -- ------------------------------------------- Forever's own (new content)
    {
        n = 10, id = "dalaran", short = "Dal", name = "City of Dalaran", kind = "key",
        questsAlliance = { 92458 },         -- Heart of Disruption: gives the Dalaran Sewer Key
        questsHorde = { 96984 },
        items = { 277507 },                 -- Dalaran Sewer Key
        how = "Dalaran Sewer Key",
        live = true,
    },
}
ns.AttunementData = AttunementData
