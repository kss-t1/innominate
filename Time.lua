--[=[---------------------------------------------------------------------
  Time — raid times on the realm's clock: offsets, what a time looks like,
  a day or a week later on the same clock.

  A raid event starts at a server time (E.at, a count of seconds from
  GetServerTime), the same number on every client. What a raid leader
  means, and what every raider reads, is the realm's clock: "Fri Oct 23,
  8:00 PM". The client knows no realm time zone. It has this computer's
  own clock (date and time, which follow the computer's zone and its
  daylight saving), and the calendar's current time on the realm
  (C_DateAndTime.GetCurrentCalendarTime, to the minute). From those:

    Time.offsetNow()    the realm's clock less this computer's, now: the
                        calendar's time read as a local time by time{},
                        less the server time, to the nearest quarter of an
                        hour (the calendar has whole minutes only, and its
                        clock may be a little off). The calendar is asked
                        each time, under pcall; when it can't be read the
                        offset is 0 and everything is this computer's own
                        time: Time.isRealm() is false, and the tabs say
                        "your local time" (Time.LOCAL_NOTE).
    Time.localOffset(t) this computer's offset from UTC at server time t:
                        date("*t", t) against date("!*t", t)
    Time.realmOffset(t) the realm's offset from UTC at t: localOffset(t)
                        + offsetNow(). This is design/2.0.md §7's per-date
                        formula, realmOffset(at) = localOffset(at) +
                        (offsetNow - localOffsetNow), with its offsetNow
                        read as the realm's own offset from UTC today: time{}
                        reads a table as local time, so what it measures is
                        the realm's clock less ours, and the realm's offset
                        from UTC is that plus localOffsetNow.

  THE ASSUMPTION
  The realm and this computer follow the same daylight saving rules (US
  ones: the guild's realms and raiders are in the US). So the difference
  measured today holds on every date, and each date takes its daylight
  saving from this computer's clock. Time.NOTE says so where times are
  shown. A computer on other rules (Europe's) is an hour out between the
  two changes, from 25 Oct to 1 Nov 2026, and right again after.

  REPEAT WEEKLY, A DAY LATER
  Seven days on the realm's clock, never 7 x 86400 seconds: the same hour
  and minute on the same weekday, whatever daylight saving does in
  between, so 8:00 PM stays 8:00 PM across 1 Nov 2026. A day stepper and
  "this and later events" move by days on the same clock.

  SHOWN AS
  "Fri Oct 23, 8:00 PM", or "Fri Oct 23, 20:00" when the game's clock is
  set to 24 hours (the timeMgrUseMilitaryTime CVar). Time.localText(t) is
  the same on this computer's clock, for the tooltip where it differs.

  Calendar dates are plain arithmetic (H. Hinnant's days from civil): the
  clock is read only for offsets, never for a date's fields, so nothing
  here depends on time{} beyond the one reading offsetNow takes.
-----------------------------------------------------------------------]=]

local _, ns = ...
local L = ns.L

local Time = {}
ns.Time = Time

local DAY     = 24 * 60 * 60
local QUARTER = 15 * 60

-- Keys, translated where a date is written (dayText). A whole date per
-- month ("%s Oct %d": the weekday, then the day of the month), so a
-- translation can put the month after the day.
local DAY_NAMES   = {
    ns.Lkey("Sun"), ns.Lkey("Mon"), ns.Lkey("Tue"), ns.Lkey("Wed"), ns.Lkey("Thu"), ns.Lkey("Fri"), ns.Lkey("Sat"),
}
local DATE_FORMATS = {
    ns.Lkey("%s Jan %d"), ns.Lkey("%s Feb %d"), ns.Lkey("%s Mar %d"), ns.Lkey("%s Apr %d"),
    ns.Lkey("%s May %d"), ns.Lkey("%s Jun %d"), ns.Lkey("%s Jul %d"), ns.Lkey("%s Aug %d"),
    ns.Lkey("%s Sep %d"), ns.Lkey("%s Oct %d"), ns.Lkey("%s Nov %d"), ns.Lkey("%s Dec %d"),
}

-- What the tabs say under a time, so nobody takes it for more than it is.
-- Keys (the English): show them as L[Time.NOTE], L[Time.LOCAL_NOTE].
Time.NOTE       = ns.Lkey("Times are the realm's, assuming your computer follows the same daylight saving rules (US).")
Time.LOCAL_NOTE = ns.Lkey("Times are your local time: the game's calendar can't be read.")

-- ---------------------------------------------------------------------
-- Calendar arithmetic
-- ---------------------------------------------------------------------

--- Days since 1970-01-01 of a calendar date. The month may run past 12
--- and the day past the month's end (or below 1): they carry over, as
--- time{} would carry them.
local function daysFrom(year, month, day)
    year = year + math.floor((month - 1) / 12)
    month = (month - 1) % 12 + 1

    -- From March: the leap day is the year's last.
    local y = month <= 2 and year - 1 or year
    local era = math.floor(y / 400)
    local yoe = y - era * 400
    local mp = month > 2 and month - 3 or month + 9
    local doy = math.floor((153 * mp + 2) / 5) + day - 1
    local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy

    return era * 146097 + doe - 719468
end

--- The calendar date of a day number (days since 1970-01-01).
local function civil(days)
    local z = days + 719468
    local era = math.floor(z / 146097)
    local doe = z - era * 146097
    local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
    local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
    local mp = math.floor((5 * doy + 2) / 153)
    local day = doy - math.floor((153 * mp + 2) / 5) + 1
    local month = mp < 10 and mp + 3 or mp - 9

    return yoe + era * 400 + (month <= 2 and 1 or 0), month, day
end

--- A clock reading as seconds, as if it were UTC: the number to subtract
--- another reading from. Fields as date("*t") gives them.
local function secondsOf(w)
    return daysFrom(w.year, w.month, w.day) * DAY + (w.hour or 0) * 3600 + (w.min or 0) * 60 + (w.sec or 0)
end

--- The reading of a clock whose seconds (as secondsOf counts them) are s:
--- { year, month, day, hour, min, sec, wday }, wday 1 for Sunday as
--- date's.
local function readingOf(s)
    s = math.floor(s)
    local secs = s % DAY
    local days = math.floor((s - secs) / DAY)
    local year, month, day = civil(days)

    return {
        year = year, month = month, day = day,
        hour = math.floor(secs / 3600), min = math.floor(secs / 60) % 60, sec = secs % 60,
        -- 1970-01-01 was a Thursday.
        wday = (days + 4) % 7 + 1,
    }
end

local function usableNumber(v)
    return ns.usable(v) and tonumber(v) or nil
end

-- ---------------------------------------------------------------------
-- Offsets
-- ---------------------------------------------------------------------

--- This computer's offset from UTC at server time t, in seconds.
function Time.localOffset(t)
    t = math.floor(tonumber(t) or ns.now())

    local okL, here = pcall(date, "*t", t)
    local okU, utc  = pcall(date, "!*t", t)
    if not (okL and okU and type(here) == "table" and type(utc) == "table") then
        return 0
    end

    return secondsOf(here) - secondsOf(utc)
end

--- The realm's clock less this computer's, now, to the quarter hour; and
--- whether the calendar could be read at all (see the header).
function Time.offsetNow()
    local api = C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime
    if type(api) ~= "function" or type(time) ~= "function" then
        return 0, false
    end

    local ok, c = pcall(api)
    if not ok or not ns.usable(c) or type(c) ~= "table" then
        return 0, false
    end

    local year, month, day = usableNumber(c.year), usableNumber(c.month), usableNumber(c.monthDay)
    local hour, minute = usableNumber(c.hour), usableNumber(c.minute)
    if not (year and month and day and hour and minute) then
        return 0, false
    end

    local okT, at = pcall(time, { year = year, month = month, day = day, hour = hour, min = minute, sec = 0 })
    if not okT or type(at) ~= "number" then
        return 0, false
    end

    return math.floor((at - ns.now()) / QUARTER + 0.5) * QUARTER, true
end

--- Can the realm's clock be read (else times are this computer's own)?
function Time.isRealm()
    local _, known = Time.offsetNow()

    return known
end

--- The realm's offset from UTC at server time t (see the header).
function Time.realmOffset(t)
    t = math.floor(tonumber(t) or ns.now())

    return Time.localOffset(t) + (Time.offsetNow())
end

-- ---------------------------------------------------------------------
-- Readings on the realm's clock
-- ---------------------------------------------------------------------

--- The realm's clock at server time t: { year, month, day, hour, min,
--- sec, wday }, a fresh table the caller may change.
function Time.realm(t)
    t = math.floor(tonumber(t) or ns.now())

    return readingOf(t + Time.realmOffset(t))
end

--- The server time at which the realm's clock reads w (year, month, day,
--- hour, min, sec; a month or day past its end carries over). Close to a
--- daylight saving change, a reading the clock skips or shows twice
--- takes one of the two.
function Time.fromRealm(w)
    local s = secondsOf(w)
    local t = s - Time.realmOffset(s - (Time.offsetNow()))

    for _ = 1, 3 do
        local again = s - Time.realmOffset(t)
        if again == t then
            break
        end
        t = again
    end

    return t
end

--- t moved by n days on the realm's clock: the same hour and minute.
function Time.addDays(t, n)
    local w = Time.realm(t)
    w.day = w.day + math.floor(tonumber(n) or 0)

    return Time.fromRealm(w)
end

--- k weeks after t on the realm's clock (Repeat weekly): the same hour
--- and minute on the same weekday, across daylight saving changes.
function Time.weekly(t, k)
    return Time.addDays(t, 7 * math.floor(tonumber(k) or 0))
end

--- The realm's day of t, at hour:min on the realm's clock.
function Time.atClock(t, hour, min)
    local w = Time.realm(t)
    w.hour, w.min, w.sec = math.floor(tonumber(hour) or 0), math.floor(tonumber(min) or 0), 0

    return Time.fromRealm(w)
end

--- The day number (days since 1970-01-01) of t's date on the realm's
--- clock: two times on the same realm day have the same one.
function Time.dayNumber(t)
    local w = Time.realm(t)

    return daysFrom(w.year, w.month, w.day)
end

--- What moving one event from "from" to "to" does to another at t, on the
--- realm's clock: as many days on, and to's hour and minute ("this and
--- later events in the series").
function Time.moveLike(t, from, to)
    local target = Time.realm(to)
    local days = Time.dayNumber(to) - Time.dayNumber(from)
    local w = Time.realm(t)
    w.day = w.day + days
    w.hour, w.min, w.sec = target.hour, target.min, 0

    return Time.fromRealm(w)
end

-- ---------------------------------------------------------------------
-- Text
-- ---------------------------------------------------------------------

--- Is the game's clock set to 24 hours?
function Time.military()
    local get = GetCVar
    if type(get) ~= "function" then
        return false
    end

    local ok, v = pcall(get, "timeMgrUseMilitaryTime")
    if not ok or not ns.usable(v) then
        return false
    end

    return v == "1" or v == 1 or v == true
end

local function clockText(w, military)
    if military then
        return ("%02d:%02d"):format(w.hour, w.min)
    end

    return ("%d:%02d %s"):format((w.hour + 11) % 12 + 1, w.min, w.hour < 12 and L["AM"] or L["PM"])
end

local function dayText(w)
    return L[DATE_FORMATS[w.month]]:format(L[DAY_NAMES[w.wday]], w.day)
end

--- "8:00 PM" (or "20:00"): t on the realm's clock.
function Time.clock(t)
    return clockText(Time.realm(t), Time.military())
end

--- "Fri Oct 23": t's date on the realm's clock.
function Time.day(t)
    return dayText(Time.realm(t))
end

--- "Fri Oct 23, 8:00 PM" (or "Fri Oct 23, 20:00"): t on the realm's clock.
function Time.format(t)
    local w = Time.realm(t)

    return dayText(w) .. ", " .. clockText(w, Time.military())
end

--- The same on this computer's clock.
function Time.localText(t)
    t = math.floor(tonumber(t) or ns.now())
    local w = readingOf(t + Time.localOffset(t))

    return dayText(w) .. ", " .. clockText(w, Time.military())
end

--- The same with the year, for a date that may be a year or more away:
--- "Fri Oct 23 2026, 8:00 PM" ("vie 23 oct 2026, 8:00 p. m."). The game's
--- date() names months in English whatever the language; this does not.
function Time.localLong(t)
    t = math.floor(tonumber(t) or ns.now())
    local w = readingOf(t + Time.localOffset(t))

    return dayText(w) .. " " .. w.year .. ", " .. clockText(w, Time.military())
end

--- Does this computer's clock show t otherwise than the realm's?
function Time.differs(t)
    return Time.localText(t) ~= Time.format(t)
end

--- An hour as the form's stepper shows it: "8 PM" (or "20").
function Time.hourText(hour)
    hour = math.floor(tonumber(hour) or 0) % 24
    if Time.military() then
        return ("%02d"):format(hour)
    end

    return ("%d %s"):format((hour + 11) % 12 + 1, hour < 12 and L["AM"] or L["PM"])
end

--- A length of time in words: "1 minute", "15 minutes", "3 hours", "2
--- days". Rounded to the nearest; never "0 minutes".
function Time.span(seconds)
    seconds = math.max(0, tonumber(seconds) or 0)

    if seconds < 3600 - 30 then
        local m = math.max(1, math.floor(seconds / 60 + 0.5))

        return m == 1 and L["1 minute"] or L["%d minutes"]:format(m)
    end

    if seconds < 2 * DAY then
        local h = math.floor(seconds / 3600 + 0.5)

        return h == 1 and L["1 hour"] or L["%d hours"]:format(h)
    end

    return L["%d days"]:format(math.floor(seconds / DAY + 0.5))
end

--- t from now in words: "in 2 days", "in 15 minutes", "10 minutes ago",
--- "now" within half a minute.
function Time.fromNow(t)
    local d = (tonumber(t) or ns.now()) - ns.now()
    if d > -30 and d < 30 then
        return L["now"]
    end
    if d > 0 then
        return L["in %s"]:format(Time.span(d))
    end

    return L["%s ago"]:format(Time.span(-d))
end
