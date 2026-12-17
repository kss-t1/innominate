-- INNOMINATE: the PvP / BG section of the Group Finder (TabGroupFinder draws it).
local _, ns = ...

ns.GroupFinderTab.sections.b = {
    size = 10, slots = { T = 0, H = 0, D = 0 },
    levels = function(bg) return ("%d+"):format(bg.min) end,
}
