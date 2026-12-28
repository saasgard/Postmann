-- Postmann - Expiry.lua
-- Warns before mail with items or gold runs out. The game only says how long mail has left while the
-- mailbox is open, so each character's inbox is noted when it is seen, and the warnings come from that note:
-- db.mail[name] = { at = time seen, ends = { times the mails run out, soonest first }, hidden = mails not shown,
--   mails = { { from =, subject =, money =, cod =, ends =, items = { { id =, name =, count = } } }, ... } }
-- The mails are for the window with all your mailboxes, see MailboxUI.lua.

local ADDON, ns = ...

local DAY = 86400
ns.EXPIRE_DAYS = { 0, 1, 3, 7 }   -- the choices in the settings; 0 is off

local function Now() return time and time() or GetTime() end

-- The days to warn ahead. /pm mailtest sets ns.testDays until /reload, so the warnings can be seen
-- with mail that has plenty of time left (mail lasts 30 days).
ns.TEST_DAYS = 31
local function Days() return ns.testDays or ns.db.expireDays or 0 end

local function Plain(v, kind)
    if ns.IsSecret(v) or type(v) ~= kind or v == "" then return nil end
    return v
end

local function ReadMail(i, now)
    local _, _, from, subject, money, cod, daysLeft = GetInboxHeaderInfo(i)
    daysLeft = Plain(daysLeft, "number")
    local m = { from = Plain(from, "string"), subject = Plain(subject, "string"), money = Plain(money, "number"),
                cod = Plain(cod, "number"), ends = daysLeft and now + daysLeft * DAY, items = {} }
    for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
        if HasInboxItem(i, slot) then
            local name, id, _, count = GetInboxItem(i, slot)
            id = Plain(id, "number")
            if id then m.items[#m.items + 1] = { id = id, name = Plain(name, "string"), count = Plain(count, "number") or 1 } end
        end
    end
    return m
end

-- Note this character's inbox as it is now
function ns.SaveMailNote()
    if not (ns.me and ns.db) then return end
    local num, total = GetInboxNumItems()
    num, total = num or 0, total or 0
    if ns.IsSecret(num) or ns.IsSecret(total) then return end
    local now, ends, mails = Now(), {}, {}
    for i = 1, num do
        mails[i] = ReadMail(i, now)
        local _, _, _, _, money, _, daysLeft, items = GetInboxHeaderInfo(i)
        if not (ns.IsSecret(money) or ns.IsSecret(daysLeft) or ns.IsSecret(items)) and type(daysLeft) == "number"
            and ((money or 0) > 0 or (items or 0) > 0) then
            ends[#ends + 1] = now + daysLeft * DAY
        end
    end
    table.sort(ends)
    ns.db.mail[ns.me] = { at = now, ends = ends, hidden = math.max(0, total - num), mails = mails }
    ns.RefreshMailboxes()
end

local function Note(name)
    if not name then return nil end
    for n, note in pairs(ns.db.mail) do
        if ns.Same(n, name) then return note end
    end
end

ns.MailNote = Note

function ns.ForgetMailNote(name)
    for n in pairs(ns.db.mail) do
        if ns.Same(n, name) then ns.db.mail[n] = nil end
    end
    ns.RefreshMailboxes()
end

-- How many of a name's noted mails run out within the days chosen, and the time the first one does.
-- nil when there are none, or the warning is off.
function ns.MailSoon(name, now)
    local days = Days()
    local note = Note(name)
    if days <= 0 or not note or type(note.ends) ~= "table" then return nil end
    now = now or Now()
    local n, first = 0, nil
    for _, t in ipairs(note.ends) do
        -- gone already: sent back or deleted by the game
        if t > now and t <= now + days * DAY then
            n = n + 1
            first = first or t
        end
    end
    if n == 0 then return nil end
    return n, first, note
end

-- "3 days", "1 day", "5 hours"
function ns.TimeLeft(sec)
    if sec >= DAY then
        local d = math.floor(sec / DAY)
        return d == 1 and "1 day" or d .. " days"
    end
    local h = math.max(1, math.ceil(sec / 3600))
    return h == 1 and "1 hour" or h .. " hours"
end

-- "3d", "5h": for the marker in the list
function ns.ShortLeft(sec)
    if sec >= DAY then return math.floor(sec / DAY) .. "d" end
    return math.max(1, math.ceil(sec / 3600)) .. "h"
end

local function Mails(n) return n == 1 and "1 mail" or n .. " mails" end

-- Lines for the tooltip of a name in the list
function ns.MailSoonLines(name, now)
    now = now or Now()
    local n, first, note = ns.MailSoon(name, now)
    if not n then return nil end
    local lines = { ("%s with items or gold %s out within %s, the first in %s."):format(Mails(n), n == 1 and "runs" or "run",
        ns.TimeLeft(Days() * DAY), ns.TimeLeft(first - now)) }
    if note.at and now - note.at >= DAY then
        lines[#lines + 1] = ("Last seen %s ago."):format(ns.TimeLeft(now - note.at))
    end
    return lines
end

-- The chat lines at login: this character first, then the others
function ns.MailReminder(now)
    now = now or Now()
    local days = Days()
    if days <= 0 then return {} end
    local lines = {}
    local n, first, note = ns.MailSoon(ns.me, now)
    if n then
        lines[#lines + 1] = ("%s with items or gold %s out within %s, the first in %s."):format(Mails(n),
            n == 1 and "runs" or "run", ns.TimeLeft(days * DAY), ns.TimeLeft(first - now))
    end
    -- the oldest mail is past the first 50, so it was never seen and can run out first
    if n and note.hidden and note.hidden > 0 then
        lines[#lines + 1] = ("%s more %s not shown in the mailbox and can run out sooner."):format(Mails(note.hidden),
            note.hidden == 1 and "was" or "were")
    end
    local others = {}
    for name in pairs(ns.db.chars) do
        if not ns.Same(name, ns.me) then
            local m, at = ns.MailSoon(name, now)
            if m then others[#others + 1] = { name = name, n = m, at = at } end
        end
    end
    table.sort(others, function(a, b)
        if a.at ~= b.at then return a.at < b.at end
        return ns.Key(a.name) < ns.Key(b.name)
    end)
    if #others > 0 then
        local parts = {}
        for _, o in ipairs(others) do
            parts[#parts + 1] = ("%s (%s, first in %s)"):format(ns.Short(o.name), Mails(o.n), ns.TimeLeft(o.at - now))
        end
        lines[#lines + 1] = "Mail running out on " .. table.concat(parts, ", ") .. "."
    end
    return lines
end

-- A while after login, so the lines are not lost among the ones every addon prints then
ns.REMIND_AFTER = 8
function ns.RemindLater()
    C_Timer.After(ns.REMIND_AFTER, function()
        for _, line in ipairs(ns.MailReminder()) do ns.Print(line) end
    end)
end

-- The next choice in the settings
function ns.NextExpireDays()
    local list, now = ns.EXPIRE_DAYS, ns.db.expireDays or 0
    for i, d in ipairs(list) do
        if d == now then
            ns.db.expireDays = list[i % #list + 1]
            return
        end
    end
    ns.db.expireDays = list[1]
end

-- /pm mailtest: warn about all noted mail until it is used again or the UI is reloaded
function ns.MailTest()
    if ns.testDays then
        ns.testDays = nil
        ns.Print("mail test off.")
    else
        ns.testDays = ns.TEST_DAYS
        ns.Print(("mail test on: warning as if mail runs out within %d days. /pm mailtest again or /reload ends it."):format(ns.TEST_DAYS))
        local lines = ns.MailReminder()
        if #lines == 0 then ns.Print("no mail with items or gold is noted yet. Open the mailbox on each character first.") end
        for _, line in ipairs(lines) do ns.Print(line) end
    end
    ns.RefreshPanel()
end
