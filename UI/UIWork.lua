local _, ns = ...
local W = {}
ns.UIWork = W
local job, deadline, queued
local function clock() return ns.Performance.begin() end
function W.checkpoint()
    if clock() >= deadline then coroutine.yield() end
end
function W.pending(tab, key)
    return job and job.tab == tab and job.key == key
end
local schedule
local function run()
    queued = false
    local j = job
    if not j or not ns.UI.isWindowVisible() or ns.UI.currentTab() ~= j.tab or not j.valid() then job = nil; return end
    deadline = clock() + ((j.tab == "characters" or j.tab == "roster") and 3 or 8)
    local started = ns.Performance.isWatching() and ns.Performance.begin()
    local ok, result = coroutine.resume(j.co)
    ns.Performance.finish("UI "..j.tab.." prepare slice", started)
    if not ok then
        if job == j then job = nil end
        if geterrorhandler then geterrorhandler()(result) end
    elseif coroutine.status(j.co) == "dead" then
        if job == j then
            job = nil
            if j.valid() and ns.UI.isWindowVisible() and ns.UI.currentTab() == j.tab then j.done(result) end
        end
    end
    if job then schedule() end
end
schedule = function()
    if queued then return end
    queued = true
    -- Its own timer, one slice a frame: through the sync queue a view
    -- waited for sync work and got 0.65 ms a frame (seconds per view).
    C_Timer.After(0, run)
end
function W.start(tab, key, valid, work, done)
    job = {tab=tab,key=key,valid=valid,co=coroutine.create(work),done=done}
    schedule()
end
