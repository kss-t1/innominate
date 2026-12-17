-- INNOMINATE: the Leveling section of the Group Finder (TabGroupFinder draws it).
local _, ns = ...

ns.GroupFinderTab.sections.l = {
    size = 5, slots = { T = 0, H = 0, D = 0 },
    levels = function(z) return z.min and ("%d-%d"):format(z.min, z.max) or "" end,
}
