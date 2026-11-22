--[=[---------------------------------------------------------------------
  DataDungeons — the dungeons and battlegrounds the Group Finder and the
  Battleground Finder list (design/2.0.1.md §5-§6): every current one and
  every one announced for Forever, with level ranges and team sizes.
  Researched 2026-10-24 (design/2.0.1-research/dungeons.md: the sources,
  how sure each range is, what is estimated). Forever's own ranges, not
  Classic Era's. Nothing here has been checked in game: compare it with
  the Adventure Guide on the first day.

  Nothing here is shared through Config's copy: the finders announce
  over a Comms tag of their own (GroupFinder.lua), by each entry's n.
  APPEND-ONLY, because n is what travels: never renumber, reorder or
  delete an entry (a client one release behind would read it as another
  dungeon); later content goes at the END of its list with the next n,
  and catalogue goes up by one.

  Names are English keys, shown through L where they are drawn
  (docs/localization.md); n, not the name, is what travels. ns.Lkey
  marks those with an official Spanish name (Locales/es/Data.lua); the
  others (Forever's new ones, and names that read the same) show as
  they are.

  dungeons      n, name (the checklist label), short, min / max (the
                character levels it is run at), size (players), new (new in
                Forever), side ("Alliance" or "Horde" when the entrance is
                that faction's), live (false: estimated or not on the beta
                list; the checklist marks it).
  battlegrounds n, name, short, team (players a side), min (the lowest
                level that may queue), brackets, maxGroup (the largest group
                the queue takes), new.
  raids         n, name, size, live (announced with a date), opens, new.
                Not the finders': the raid title suggestions use them.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local DungeonData = {
  catalogue = 1,

  dungeons = {
    { n = 1,  name = ns.Lkey("Ragefire Chasm"),                       short = "RFC",    min = 13, max = 19, size = 5, new = false },
    { n = 2,  name = "Hall of Thanes",                       short = "HoT",    min = 13, max = 18, size = 5, new = true,  side = "Alliance" },
    { n = 3,  name = "Ruins of Lordaeron",                   short = "RoL",    min = 15, max = 22, size = 5, new = true,  side = "Horde" },
    { n = 4,  name = ns.Lkey("Deadmines"),                            short = "VC",     min = 18, max = 24, size = 5, new = false },
    { n = 5,  name = ns.Lkey("Wailing Caverns"),                      short = "WC",     min = 19, max = 25, size = 5, new = false },
    { n = 6,  name = ns.Lkey("Shadowfang Keep"),                      short = "SFK",    min = 23, max = 29, size = 5, new = false },
    { n = 7,  name = "Excavation Site: Wetlands",            short = "ESW",    min = 24, max = 29, size = 5, new = true  },
    { n = 8,  name = ns.Lkey("Blackfathom Deeps"),                    short = "BFD",    min = 25, max = 31, size = 5, new = false },
    { n = 9,  name = ns.Lkey("Stormwind Stockade"),                   short = "Stock",  min = 26, max = 32, size = 5, new = false },
    { n = 10, name = "City of Dalaran",                      short = "Dal",    min = 28, max = 33, size = 5, new = true  },
    { n = 11, name = ns.Lkey("Razorfen Kraul"),                       short = "RFK",    min = 30, max = 36, size = 5, new = false },
    { n = 12, name = "Gnomeregan",                           short = "Gnomer", min = 31, max = 37, size = 5, new = false },
    { n = 13, name = ns.Lkey("Scarlet Monastery: Graveyard"),         short = "SM GY",  min = 31, max = 37, size = 5, new = false },
    { n = 14, name = ns.Lkey("Scarlet Monastery: Library"),           short = "SM Lib", min = 34, max = 40, size = 5, new = false },
    { n = 15, name = "The Drowned City",                     short = "DC",     min = 35, max = 40, size = 5, new = true  },
    { n = 16, name = ns.Lkey("Scarlet Monastery: Armory"),            short = "SM Arm", min = 37, max = 43, size = 5, new = false },
    { n = 17, name = ns.Lkey("Razorfen Downs"),                       short = "RFD",    min = 38, max = 44, size = 5, new = false },
    { n = 18, name = ns.Lkey("Scarlet Monastery: Cathedral"),         short = "SM Cath", min = 39, max = 45, size = 5, new = false },
    { n = 19, name = "Krol'dok Stronghold",                  short = "KS",     min = 40, max = 45, size = 5, new = true  },
    { n = 20, name = "Uldaman",                              short = "Uld",    min = 44, max = 50, size = 5, new = false },
    { n = 21, name = "Zul'Farrak",                           short = "ZF",     min = 45, max = 51, size = 5, new = false },
    { n = 22, name = "Alcaz Prison",                         short = "AP",     min = 48, max = 53, size = 5, new = true  },
    { n = 23, name = "Maraudon",                             short = "Mara",   min = 48, max = 54, size = 5, new = false },
    { n = 24, name = ns.Lkey("Sunken Temple"),                        short = "ST",     min = 52, max = 58, size = 5, new = false },
    { n = 25, name = ns.Lkey("Blackrock Depths"),                     short = "BRD",    min = 52, max = 60, size = 5, new = false },
    { n = 26, name = ns.Lkey("Dire Maul: Warpwood Quarter (East)"),   short = "DME",    min = 55, max = 60, size = 5, new = false },
    { n = 27, name = "Blackmaw Hold",                        short = "BMH",    min = 55, max = 60, size = 5, new = true  },
    { n = 28, name = ns.Lkey("Lower Blackrock Spire"),                short = "LBRS",   min = 55, max = 60, size = 5, new = false },
    { n = 29, name = ns.Lkey("Dire Maul: Capital Gardens (West)"),    short = "DMW",    min = 58, max = 60, size = 5, new = false },
    { n = 30, name = "Scholomance",                          short = "Scholo", min = 58, max = 60, size = 5, new = false },
    { n = 31, name = "Shaper's Terrace",                     short = "ShT",    min = 58, max = 60, size = 5, new = true  },
    { n = 32, name = ns.Lkey("Stratholme: Live (Main Gate)"),         short = "Strat",  min = 58, max = 60, size = 5, new = false },
    { n = 33, name = ns.Lkey("Stratholme: Undead (Service Gate)"),    short = "Strat UD", min = 58, max = 60, size = 5, new = false },
    { n = 34, name = ns.Lkey("Dire Maul: Gordok Commons (North)"),    short = "DMN",    min = 58, max = 60, size = 5, new = false },
    -- In the client data (LFGDungeons) but not on the beta dungeon list. The level range is an estimate.
    { n = 35, name = ns.Lkey("Upper Blackrock Spire"),                short = "UBRS",   min = 58, max = 60, size = 10, new = false, live = false },
  },

  battlegrounds = {
    -- brackets: the usual ten-level queue brackets; the true list is not published (see dungeons.md).
    { n = 1, name = ns.Lkey("Warsong Gulch"),     short = "WSG", team = 10, min = 10, brackets = { 10, 20, 30, 40, 50, 60 }, maxGroup = 10, new = false },
    { n = 2, name = ns.Lkey("Arathi Basin"),      short = "AB",  team = 15, min = 20, brackets = { 20, 30, 40, 50, 60 },     maxGroup = 15, new = false },
    { n = 3, name = ns.Lkey("Alterac Valley"),    short = "AV",  team = 40, min = 51, brackets = { 51 },                     maxGroup = 5,  new = false },
    { n = 4, name = "Darkspear Islands", short = "DI",  team = 15, min = 30, brackets = { 30, 40, 50, 60 },         maxGroup = 15, new = true },
  },

  raids = {
    { n = 1, name = "Barrow Deeps",        size = 10, live = true,  opens = "2026-12-09", new = true },
    { n = 2, name = "Hyjal Summit",        size = 20, live = true,  opens = "2026-12-09", new = true },
    { n = 3, name = ns.Lkey("Onyxia's Lair"),       size = 40, live = true,  opens = "2026-12-09", new = false },
    -- In the client data, not on Blizzard's roadmap by name yet (spring and summer 2027 bring "two new raids" and a
    -- "revamped iconic raid").
    { n = 4, name = ns.Lkey("Molten Core"),         size = 40, live = false, new = false },
    { n = 5, name = ns.Lkey("Blackwing Lair"),      size = 40, live = false, new = false },
    { n = 6, name = "Zul'Gurub",           size = 20, live = false, new = false },
    { n = 7, name = ns.Lkey("Ruins of Ahn'Qiraj"),  size = 20, live = false, new = false },
    { n = 8, name = ns.Lkey("Temple of Ahn'Qiraj"), size = 40, live = false, new = false },
    { n = 9, name = "Naxxramas",           size = 40, live = false, new = false },
  },
}

ns.DungeonData = DungeonData
