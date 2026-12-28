-- Postmann - Inbox.lua
-- A pull-down beside the game's Open All button: All Sold, All Bought, All Cancelled, All Expired, All Other.
-- Takes money and items one at a time, the way the game's own Open All does. COD and GM mail are left alone.
-- A box on each mail ticks it, and the pull-down opens or returns the ticked ones.
-- Above the list it shows how many mails there are and how much gold is in them.
-- The items in all the mail can be taken by item, all of it or a number of them (InboxItemsUI.lua).

local ADDON, ns = ...

local DELAY = 0.15        -- the game's own pace
local TIMEOUT = 5         -- seconds to wait for the server before giving up
local SETTLE = 2          -- seconds to wait at the end for the last of it to reach the bags

ns.CATEGORIES = {
    { key = "sold",      label = "All Sold" },
    { key = "bought",    label = "All Bought" },
    { key = "cancelled", label = "All Cancelled" },
    { key = "expired",   label = "All Expired" },
    { key = "other",     label = "All Other" },
}

---------------------------------------------------------------------------
-- What kind of mail it is
---------------------------------------------------------------------------
-- The game's own subject texts as patterns, so it works in every language
local subjects
local function Subjects()
    if subjects then return subjects end
    subjects = {}
    for _, s in ipairs({ { "AUCTION_SOLD_MAIL_SUBJECT", "sold" }, { "AUCTION_WON_MAIL_SUBJECT", "bought" },
                         { "AUCTION_REMOVED_MAIL_SUBJECT", "cancelled" }, { "AUCTION_EXPIRED_MAIL_SUBJECT", "expired" } }) do
        local text = _G[s[1]]
        if type(text) == "string" and text ~= "" then
            local p = text:gsub("%%%d*%$?s", "\1"):gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"):gsub("\1", ".+")
            subjects[#subjects + 1] = { pattern = "^" .. p .. "$", key = s[2] }
        end
    end
    return subjects
end

-- The mail's kind, money and number of items; nil when there is nothing to take or it has to be opened by hand
function ns.MailKind(index)
    local _, _, _, subject, money, cod, _, items, _, _, _, _, isGM = GetInboxHeaderInfo(index)
    if ns.IsSecret(money) or ns.IsSecret(cod) or ns.IsSecret(items) or ns.IsSecret(isGM) then return nil end
    money, items = money or 0, items or 0
    if isGM or (cod and cod > 0) or (money == 0 and items == 0) then return nil end
    local kind
    local invoice = GetInboxInvoiceInfo and GetInboxInvoiceInfo(index)
    if ns.IsSecret(invoice) then invoice = nil end
    if invoice == "seller" then
        kind = "sold"
    elseif invoice == "buyer" then
        kind = "bought"
    elseif type(subject) == "string" and not ns.IsSecret(subject) then
        for _, s in ipairs(Subjects()) do
            if subject:find(s.pattern) then
                kind = s.key
                break
            end
        end
    end
    return kind or "other", money, items
end

function ns.CountMail()
    local n = {}
    for i = 1, (GetInboxNumItems()) or 0 do
        local kind = ns.MailKind(i)
        if kind then n[kind] = (n[kind] or 0) + 1 end
    end
    return n
end

-- All the money in the mails the game has loaded, and how many more are waiting
function ns.MailGold()
    local num, total = GetInboxNumItems()
    local sum = 0
    for i = 1, num or 0 do
        local _, _, _, _, money = GetInboxHeaderInfo(i)
        if not ns.IsSecret(money) and type(money) == "number" then sum = sum + money end
    end
    return sum, math.max(0, (total or 0) - (num or 0))
end

-- The items in the mail that can be taken (no COD or GM mail), by item:
-- { { item =, name =, total =, stacks =, mails =, counts = { stack sizes } }, ... } sorted by name
function ns.MailItems()
    local by, list = {}, {}
    for i = 1, (GetInboxNumItems()) or 0 do
        if ns.MailKind(i) then
            local seen = {}
            for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                if HasInboxItem(i, slot) then
                    local name, itemID, _, count = GetInboxItem(i, slot)
                    if not (ns.IsSecret(itemID) or ns.IsSecret(count) or ns.IsSecret(name)) and itemID then
                        local e = by[itemID]
                        if not e then
                            e = { item = itemID, name = type(name) == "string" and name or ns.ItemName(itemID),
                                  total = 0, stacks = 0, mails = 0, counts = {} }
                            by[itemID] = e
                            list[#list + 1] = e
                        end
                        count = tonumber(count) or 1
                        e.total, e.stacks = e.total + count, e.stacks + 1
                        e.counts[#e.counts + 1] = count
                        if not seen[itemID] then e.mails, seen[itemID] = e.mails + 1, true end
                    end
                end
            end
        end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.item < b.item
    end)
    return list
end

-- The gold that Take gold takes: no COD or GM mail
function ns.MailGoldToTake()
    local sum = 0
    for i = 1, (GetInboxNumItems()) or 0 do
        local kind, money = ns.MailKind(i)
        if kind then sum = sum + money end
    end
    return sum
end

---------------------------------------------------------------------------
-- Ticked mail
---------------------------------------------------------------------------
-- A mail has no id, and its place in the list changes when one above it goes. A ticked mail is known by its
-- sender, subject and COD, and the time it runs out: { sender =, subject =, cod =, ends = }
local ticked = {}
ns.tickedMails = ticked

local function Now() return time and time() or GetTime() end

local function Looks(i)
    local _, _, sender, subject, _, cod, daysLeft = GetInboxHeaderInfo(i)
    if ns.IsSecret(sender) or ns.IsSecret(subject) or ns.IsSecret(cod) or ns.IsSecret(daysLeft) then return nil end
    if type(daysLeft) ~= "number" then return nil end
    return { sender = tostring(sender), subject = tostring(subject), cod = cod or 0, ends = Now() + daysLeft * 86400 }
end

-- [index] = the ticked record on it. Each record goes to the mail most like it, so two alike mails stay apart.
local function Placed()
    local at, looks = {}, {}
    local num = (GetInboxNumItems()) or 0
    for i = 1, num do looks[i] = Looks(i) end
    for _, r in ipairs(ticked) do
        local best, gap
        for i = 1, num do
            local l = looks[i]
            if l and not at[i] and l.sender == r.sender and l.subject == r.subject and l.cod == r.cod then
                local d = math.abs(l.ends - r.ends)
                if d < 86400 and (not gap or d < gap) then best, gap = i, d end
            end
        end
        if best then at[best] = r end
    end
    return at
end

local function Forget(r)
    for k, v in ipairs(ticked) do
        if v == r then return table.remove(ticked, k) end
    end
end

-- Records of mails that are gone. An empty inbox can be one being loaded again, so it forgets nothing.
local function Prune()
    if ((GetInboxNumItems()) or 0) == 0 then return end
    local kept = {}
    for _, r in pairs(Placed()) do kept[r] = true end
    for k = #ticked, 1, -1 do
        if not kept[ticked[k]] then table.remove(ticked, k) end
    end
end

-- Only mail from a player can go back
local function CanReturn(i)
    if not InboxItemCanDelete then return false end
    local can = InboxItemCanDelete(i)
    return not ns.IsSecret(can) and not can
end

function ns.MailTicked(i) return Placed()[i] ~= nil end

-- Ticked indexes, in order
function ns.TickedMails()
    local list = {}
    for i in pairs(Placed()) do list[#list + 1] = i end
    table.sort(list)
    return list
end

-- How many are ticked, how many of them have something to take, and how many can go back
function ns.TickedCounts()
    local all, open, back = 0, 0, 0
    for _, i in ipairs(ns.TickedMails()) do
        all = all + 1
        if ns.MailKind(i) then open = open + 1 end
        if CanReturn(i) then back = back + 1 end
    end
    return all, open, back
end

local function Redraw() if ns.RedrawInbox then ns.RedrawInbox() end end

function ns.TickMail(i, on)
    local r = Placed()[i]
    if on and not r then
        local l = Looks(i)
        if l then ticked[#ticked + 1] = l end
    elseif not on and r then
        Forget(r)
    end
    Redraw()
end

function ns.UntickAll()
    wipe(ticked)
    Redraw()
end

---------------------------------------------------------------------------
-- Opening and returning
---------------------------------------------------------------------------
local job       -- { action =, want =, label =, mails =, money =, failed = {}, skip = {}, waiting =, since =, last = }
                -- taking items: picks = { { item =, name =, limit = (nil for all), got =, had = }, ... }, at =

local function Visible() return InboxFrame ~= nil and InboxFrame:IsVisible() and true or false end

-- Changes as soon as anything in the inbox does
local function Signature()
    local num, total = GetInboxNumItems()
    local t = { tostring(num), tostring(total) }
    for i = 1, num or 0 do
        local _, _, _, _, money, _, _, items = GetInboxHeaderInfo(i)
        if ns.IsSecret(money) or ns.IsSecret(items) then money, items = "?", "?" end
        t[#t + 1] = tostring(money) .. "/" .. tostring(items)
    end
    return table.concat(t, " ")
end

-- How many of an item you carry. nil when the game does not say.
local function Carried(itemID)
    local n = C_Item and C_Item.GetItemCount and C_Item.GetItemCount(itemID)
    if ns.IsSecret(n) then return nil end
    return tonumber(n)
end

local function InMail(itemID)
    for _, e in ipairs(ns.MailItems()) do
        if e.item == itemID then return e.total end
    end
    return 0
end

-- What has come is what the bags have gained. The inbox can change for other reasons, like new mail.
local function CountPick(pick)
    local now = pick.had and Carried(pick.item)
    if now then pick.got = math.max(0, now - pick.had) end
end

local function Purse()
    local n = GetMoney and GetMoney()
    if ns.IsSecret(n) then return nil end
    return tonumber(n)
end

local function CountMoney(j)
    local now = j.purse and Purse()
    if now then j.money = math.max(0, now - j.purse) end
end

-- What you have of the thing asked for, and how much of it is in the mail. For a return only the ticked mail
-- that can go back. nil when the game does not say.
local function Amounts(last)
    if last.record then
        local _, _, back = ns.TickedCounts()
        return nil, back
    elseif last.item then
        return Carried(last.item), InMail(last.item)
    elseif last.money > 0 then
        return Purse(), ns.MailGoldToTake()
    end
end

-- Whether the thing asked for has left the mail. The bags can be slower, so they are only checked at the end
-- (Settled), or here after TIMEOUT when the mail still shows it.
local function Arrived(last, late)
    local has, rest = Amounts(last)
    local left = rest and last.rest and rest < last.rest
    if last.record then return left or (late and Signature() ~= job.waiting) end
    if not has or not last.has then return Signature() ~= job.waiting end
    return left or (late and has > last.has)
end

-- Whether everything that left the mail has reached the bags and the purse
local function Settled(j)
    for _, p in ipairs(j.picks or {}) do
        local now = p.had and Carried(p.item)
        if now and now - p.had < p.got then return false end
    end
    local now = j.purse and Purse()
    return not now or now - j.purse >= j.money
end

-- Not the days left: they can change while the mail is open
local function MailKey(index)
    local _, _, sender, subject, money, _, _, items = GetInboxHeaderInfo(index)
    if ns.IsSecret(sender) or ns.IsSecret(subject) or ns.IsSecret(money) or ns.IsSecret(items) then return index end
    return table.concat({ tostring(sender), tostring(subject), tostring(money), tostring(items) }, "|")
end

function ns.Coins(copper)
    local parts = {}
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

local function Draw()
    if ns.DrawInbox then ns.DrawInbox() end
    Redraw()
end

function ns.InboxBusy() return job ~= nil end

-- settled: the bags have had time to catch up, so they decide the numbers
function ns.InboxStop(why, settled)
    local j = job
    if not j then return end
    job = nil
    if j.action == "open" and C_Mail and C_Mail.SetOpeningAll then C_Mail.SetOpeningAll(false) end
    local text
    if j.picks then
        local parts, over = {}, {}
        for _, p in ipairs(j.picks) do
            if settled then CountPick(p) end
            if p.got > 0 then parts[#parts + 1] = p.got .. " " .. p.name end
            if p.limit and p.got > p.limit then over[#over + 1] = p.name end
        end
        text = #parts > 0 and "took " .. table.concat(parts, ", ") .. "." or "took nothing."
        if #over > 0 then text = text .. " Whole stacks only, so you got more " .. table.concat(over, ", ") .. " than you asked for." end
    else
        if settled then CountMoney(j) end
        text = ("%s: %d %s %s"):format(j.label, j.mails, j.mails == 1 and "mail" or "mails", j.verb)
        if j.money > 0 then text = text .. ", " .. ns.Coins(j.money) end
        text = text .. "."
    end
    if j.ticked then
        -- ticked mail with nothing left in it is done
        for i, r in pairs(Placed()) do
            local _, _, _, _, money, _, _, items = GetInboxHeaderInfo(i)
            if not ns.IsSecret(money) and not ns.IsSecret(items) and (money or 0) == 0 and (items or 0) == 0 then
                Forget(r)
            end
        end
        if j.note then text = text .. " " .. j.note end
    end
    if why then
        text = text .. " " .. why
    elseif not j.ticked then
        local num, total = GetInboxNumItems()
        if num and total and total > num then
            text = text .. (" %d more are not in the inbox yet."):format(total - num)
        end
    end
    ns.Print(text)
    Draw()
end

-- Which stacks to take for a number: exactly that many when the stacks allow it, else the smallest total
-- above it. Returns { [stack size] = how many of them }, or nil when all of them are needed.
function ns.PlanStacks(counts, want)
    local total, biggest = 0, 0
    for _, c in ipairs(counts) do
        total, biggest = total + c, math.max(biggest, c)
    end
    if total <= want then return nil end
    -- the best set never goes past want + the biggest stack
    local cap = want + biggest
    local from = { [0] = false }
    for k, c in ipairs(counts) do
        for sum = cap - c, 0, -1 do
            if from[sum] ~= nil and from[sum + c] == nil then from[sum + c] = { sum, k } end
        end
    end
    local best
    for sum = want, cap do
        if from[sum] then
            best = sum
            break
        end
    end
    if not best then return nil end
    local plan = {}
    while best > 0 do
        local prev, k = from[best][1], from[best][2]
        plan[counts[k]] = (plan[counts[k]] or 0) + 1
        best = prev
    end
    return plan
end

-- The next stack of one item. With a plan only the planned stack sizes. index, slot, 0, items, count, money left
local function FindOne(j, pick)
    if pick.limit and pick.got >= pick.limit then return nil end
    if pick.plan and next(pick.plan) == nil then return nil end
    for i = 1, (GetInboxNumItems()) or 0 do
        local kind, money, items = ns.MailKind(i)
        if kind and not j.skip[MailKey(i)] then
            for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                if HasInboxItem(i, slot) then
                    local _, itemID, _, count = GetInboxItem(i, slot)
                    count = not ns.IsSecret(count) and tonumber(count) or 1
                    if itemID == pick.item and not j.failed[itemID] and (not pick.plan or pick.plan[count]) then
                        if C_Container.CalculateTotalNumberOfFreeBagSlots() <= 0 then return nil, true end
                        return i, slot, 0, items, count, money
                    end
                end
            end
        end
    end
end

-- The picks one after the other
local function FindItem(j)
    while j.picks[j.at] do
        local found = { FindOne(j, j.picks[j.at]) }
        if found[1] or found[2] then return unpack(found, 1, 6) end
        j.at = j.at + 1
    end
end

-- The first thing to take: index, attachment slot (nil for money), money, items
local function FindNext(j)
    if j.picks then return FindItem(j) end
    if j.gold then
        for i = 1, (GetInboxNumItems()) or 0 do
            local kind, money, items = ns.MailKind(i)
            if kind and money > 0 and not j.skip[MailKey(i)] then return i, nil, money, items end
        end
        return nil
    end
    local blocked
    local free = C_Container.CalculateTotalNumberOfFreeBagSlots()
    local at = j.ticked and Placed()
    for i = 1, (GetInboxNumItems()) or 0 do
        local kind, money, items = ns.MailKind(i)
        local wanted = kind and (at and at[i] ~= nil or kind == j.kind)
        if wanted and not j.skip[MailKey(i)] then
            if money > 0 then return i, nil, money, items end
            for slot = 1, ATTACHMENTS_MAX_RECEIVE or 16 do
                if HasInboxItem(i, slot) then
                    local _, itemID = GetInboxItem(i, slot)
                    if not (itemID and j.failed[itemID]) then
                        if free > 0 then return i, slot, 0, items end
                        blocked = true
                    end
                end
            end
        end
    end
    return nil, blocked
end

-- The first ticked mail that can go back: index, record
local function FindReturn(j)
    local at = Placed()
    for i = 1, (GetInboxNumItems()) or 0 do
        if at[i] and not j.skip[at[i]] and CanReturn(i) then return i, at[i] end
    end
end

local Tick

local function Again()
    local j = job
    C_Timer.After(DELAY, function()
        if job == j then Tick() end
    end)
end

-- Nothing more to take: waits for the bags, then says what came
local function Finish(why)
    job.ending, job.why, job.since = true, why, GetTime()
    if Settled(job) then return ns.InboxStop(why, true) end
    Again()
end

function Tick()
    if job.ending then
        if Settled(job) or GetTime() - job.since > SETTLE then return ns.InboxStop(job.why, true) end
        return Again()
    end
    if not Visible() then return ns.InboxStop("Stopped, the inbox was closed.") end
    -- the game's own Open All has been started
    if OpenAllMail and not OpenAllMail:IsEnabled() then return ns.InboxStop("Stopped.") end
    local now = GetTime()
    if C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() then
        if now - job.since > 4 * TIMEOUT then return ns.InboxStop("Stopped, the server does not answer.") end
        return Again()
    end
    if job.waiting then
        -- never ask twice for the same thing: the game may be asking you about money from a stranger
        local late = now - job.since > TIMEOUT
        if not Arrived(job.last, late) then
            if late then
                return ns.InboxStop(("Stopped, the next mail could not be %s."):format(job.action == "return" and "returned" or "taken"))
            end
            return Again()
        end
        job.waiting = nil
        job.money = job.money + job.last.money
        local pick, n = job.last.pick, job.last.count
        if pick then
            pick.got = pick.got + (n or 0)
            if pick.plan and n and pick.plan[n] then
                pick.plan[n] = pick.plan[n] > 1 and pick.plan[n] - 1 or nil
            end
        end
        if job.last.done then job.mails = job.mails + 1 end
        if job.last.record then Forget(job.last.record) end
        Redraw()
    end
    if job.action == "return" then
        local index, record = FindReturn(job)
        if not index then return Finish() end
        job.waiting, job.since = Signature(), now
        job.last = { record = record, money = 0, done = true }
        job.last.has, job.last.rest = Amounts(job.last)
        ReturnInboxItem(index)
        if job then Again() end
        return
    end
    local index, slot, money, items, count, left = FindNext(job)
    if not index then return Finish(slot and "Your bags are full." or nil) end
    job.waiting, job.since = Signature(), now
    job.last = { key = MailKey(index), money = money, count = count, pick = job.picks and job.picks[job.at],
                 done = items == 0 or (not not slot and items == 1 and (left or 0) == 0) }
    if slot then
        local _, itemID = GetInboxItem(index, slot)
        if not ns.IsSecret(itemID) then job.last.item = itemID end
    end
    job.last.has, job.last.rest = Amounts(job.last)
    if slot then TakeInboxItem(index, slot) else TakeInboxMoney(index) end
    if job then Again() end
end

local function Begin(j)
    if job or not Visible() then return end
    if OpenAllMail and not OpenAllMail:IsEnabled() then return ns.Print("the game is already opening mail.") end
    j.mails, j.money, j.failed, j.skip, j.since = 0, 0, {}, {}, GetTime()
    j.purse = Purse()
    job = j
    if j.action == "open" and C_Mail and C_Mail.SetOpeningAll then C_Mail.SetOpeningAll(true) end
    Draw()
    Tick()
end

function ns.InboxStart(kind)
    local label
    for _, c in ipairs(ns.CATEGORIES) do
        if c.key == kind then label = c.label end
    end
    if not label then return end
    Begin({ action = "open", verb = "opened", kind = kind, label = label })
end

-- Take items from all the mail: { [itemID] = a number, or true for all }. Whole stacks, so the last can go over.
function ns.InboxTakeItems(wanted)
    if job or not Visible() then return end
    local picks = {}
    for _, e in ipairs(ns.MailItems()) do
        local w = wanted[e.item]
        if w then
            local limit = tonumber(w)
            limit = limit and limit >= 1 and math.floor(limit) or nil
            local plan = limit and ns.PlanStacks(e.counts, limit)
            picks[#picks + 1] = { item = e.item, name = e.name, limit = plan and limit or nil, plan = plan, got = 0,
                                  had = Carried(e.item) }
        end
    end
    if #picks == 0 then return ns.Print("those items are not in your mail any more.") end
    Begin({ action = "open", verb = "opened", label = "Take items", picks = picks, at = 1 })
end

function ns.InboxTakeGold()
    if job or not Visible() then return end
    if ns.MailGoldToTake() == 0 then return ns.Print("there is no gold in your mail.") end
    Begin({ action = "open", verb = "opened", label = "Take gold", gold = true })
end

function ns.InboxTakeItem(itemID, limit) ns.InboxTakeItems({ [itemID] = limit or true }) end

-- action: "open" or "return"
function ns.InboxTicked(action)
    if job or not Visible() then return end
    local all, open, back = ns.TickedCounts()
    if all == 0 then return ns.Print("no mail is ticked.") end
    if action == "return" then
        if back == 0 then return ns.Print("none of the ticked mail can be returned. Only mail from players can.") end
        local note = all > back and ("%d could not be returned, only mail from players can."):format(all - back) or nil
        return Begin({ action = "return", verb = "returned", ticked = true, label = "Return ticked", note = note })
    end
    if open == 0 then return ns.Print("there is nothing to take in the ticked mail.") end
    local left = 0
    for _, i in ipairs(ns.TickedMails()) do
        local _, _, _, _, _, cod, _, _, _, _, _, _, isGM = GetInboxHeaderInfo(i)
        if not ns.IsSecret(cod) and not ns.IsSecret(isGM) and ((cod or 0) > 0 or isGM) then left = left + 1 end
    end
    Begin({ action = "open", verb = "opened", ticked = true, label = "Open ticked",
            note = left > 0 and "COD and GM mail is left for you to open." or nil })
end

function ns.InboxFailed(itemID)
    if not (job and job.waiting) then return end
    if job.action == "return" then
        job.skip[job.last.record] = true
    elseif itemID and not ns.IsSecret(itemID) then
        job.failed[itemID] = true
    else
        job.skip[job.last.key] = true
    end
    job.waiting = nil
end

local events = CreateFrame("Frame")
ns.inboxEvents = events
events:RegisterEvent("MAIL_FAILED")
events:RegisterEvent("MAIL_CLOSED")
pcall(events.RegisterEvent, events, "MAIL_OPEN_ALL_CANCELED")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "MAIL_FAILED" then
        ns.InboxFailed(arg1)
    elseif event == "MAIL_CLOSED" then
        wipe(ticked)
    else
        ns.InboxStop("Stopped.")
    end
end)

---------------------------------------------------------------------------
-- The pull-down
---------------------------------------------------------------------------
local arrow, menu

local function CloseMenu() if menu then menu:Hide() end end

local function TicksOn() return ns.db.inboxTicks ~= false end

-- The kinds first, then what to do with the ticked mail. count(n, ticked) gives the number on the right.
local MENU = {}
for _, c in ipairs(ns.CATEGORIES) do
    MENU[#MENU + 1] = { label = c.label, run = function() ns.InboxStart(c.key) end,
                        count = function(n) return n[c.key] or 0 end }
end
MENU[#MENU + 1] = { label = "Open ticked", ticks = true, run = function() ns.InboxTicked("open") end,
                    count = function(_, t) return t.open end }
MENU[#MENU + 1] = { label = "Return ticked", ticks = true, run = function() ns.InboxTicked("return") end,
                    count = function(_, t) return t.back end }
MENU[#MENU + 1] = { label = "Untick all", ticks = true, run = function() ns.UntickAll() end,
                    count = function(_, t) return t.all end }

local MENU_W, MENU_H, MENU_PAD, MENU_GAP = 160, 20, 6, 8

local function BuildMenu()
    menu = CreateFrame("Frame", "PostmannInboxMenu", arrow, BackdropTemplateMixin and "BackdropTemplate" or nil)
    ns.inboxMenu = menu
    ns.CloseOnEsc("PostmannInboxMenu")
    menu:Hide()
    menu:SetWidth(MENU_W)
    menu:SetPoint("TOPRIGHT", arrow, "BOTTOMRIGHT", 0, -2)
    menu:SetFrameStrata("DIALOG")
    menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    if menu.SetBackdrop then
        menu:SetBackdrop({ edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14 })
    end
    -- a plain color: the game's tooltip background lets the mail tabs shine through
    local dark = menu:CreateTexture(nil, "BACKGROUND")
    ns.Skin(function(game)
        local inset = game and menu.SetBackdrop and 3 or 0
        dark:ClearAllPoints()
        dark:SetPoint("TOPLEFT", inset, -inset)
        dark:SetPoint("BOTTOMRIGHT", -inset, inset)
        if game then dark:SetColorTexture(0.09, 0.07, 0.05, 1) else dark:SetColorTexture(0.06, 0.06, 0.07, 1) end
        if menu.SetBackdrop then
            if game then menu:SetBackdropBorderColor(0.7, 0.6, 0.4, 1) else menu:SetBackdropBorderColor(0, 0, 0, 0) end
        end
    end)
    menu.rows = {}
    local y = -MENU_PAD
    for i, c in ipairs(MENU) do
        -- a little space between the kinds and the ticked mail
        if c.ticks and not MENU[i - 1].ticks then y = y - MENU_GAP end
        local r = CreateFrame("Button", nil, menu)
        r:SetHeight(MENU_H)
        r:SetPoint("TOPLEFT", MENU_PAD, y)
        r:SetPoint("TOPRIGHT", -MENU_PAD, y)
        y = y - MENU_H
        ns.Bar(r, "HIGHLIGHT", 1, 1, 1, 0.1)
        r.text = ns.Text(r)
        r.text:SetPoint("LEFT", 6, 0)
        r.text:SetText(c.label)
        r.count = ns.Text(r, "RIGHT")
        r.count:SetPoint("RIGHT", -6, 0)
        r:SetScript("OnClick", function()
            CloseMenu()
            c.run()
        end)
        menu.rows[i] = r
    end
    -- a click anywhere else closes it
    menu:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    menu:SetScript("OnHide", function(self) self:UnregisterEvent("GLOBAL_MOUSE_DOWN") end)
    menu:SetScript("OnEvent", function(self)
        if not self:IsMouseOver() and not arrow:IsMouseOver() then self:Hide() end
    end)
end

local function OpenMenu()
    if not menu then BuildMenu() end
    local n, t = ns.CountMail(), {}
    t.all, t.open, t.back = ns.TickedCounts()
    local rows = #ns.CATEGORIES
    for i, c in ipairs(MENU) do
        local r, count = menu.rows[i], c.count(n, t)
        local shown = not c.ticks or TicksOn()
        r:SetShown(shown)
        if shown and i > rows then rows = i end
        r.count:SetText(count)
        r:SetEnabled(count > 0)
        local v = count > 0 and 1 or 0.45
        r.text:SetTextColor(v, v, v)
        r.count:SetTextColor(v, v, v)
    end
    menu:SetHeight(rows * MENU_H + 2 * MENU_PAD + (rows > #ns.CATEGORIES and MENU_GAP or 0))
    ns.HideTip()
    menu:Show()
end

-- A box on each row of mail, on its own frame over the mail window
local boxes = {}
ns.mailBoxes = boxes

local function DrawBoxes()
    local on = TicksOn() and Visible()
    local at = on and Placed() or {}
    for i, b in ipairs(boxes) do
        local row = _G["MailItem" .. i .. "Button"]
        local index = on and row and row:IsShown() and row.index
        b.index = index or nil
        b:SetShown(index and true or false)
        b.Check(index and at[index] ~= nil)
    end
end

local function BuildBoxes()
    for i = 1, INBOXITEMS_TO_DISPLAY or 7 do
        local item = _G["MailItem" .. i]
        if not item then break end
        local b = ns.CheckButton(UIParent, "", function(self)
            if not self.index then return end
            local on = not ns.MailTicked(self.index)
            if IsShiftKeyDown() then
                -- the whole page
                for _, other in ipairs(boxes) do
                    if other.index then ns.TickMail(other.index, on) end
                end
            else
                ns.TickMail(self.index, on)
            end
        end)
        b:SetSize(24, 22)
        b:SetFrameStrata("HIGH")
        b:SetPoint("BOTTOMRIGHT", item, "BOTTOMRIGHT", 0, 2)
        b:Hide()
        ns.Tip(b, "Tick this mail", "Open or return the ticked mail from the arrow beside Open All.",
            { { "Click", "tick it" }, { "Shift-click", "tick the whole page" } })
        boxes[i] = b
    end
end

local function Build()
    -- its own frame on top of the mail window, not a part of it
    arrow = ns.Button(UIParent, "", function()
        if job then
            ns.InboxStop("Stopped.")
        elseif menu and menu:IsShown() then
            CloseMenu()
        else
            OpenMenu()
        end
    end, true)
    ns.inboxArrow = arrow
    arrow:SetSize(24, 24)
    arrow:SetFrameStrata("HIGH")
    arrow:SetPoint("LEFT", OpenAllMail, "RIGHT", 1, 0)
    local icon = arrow:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("CENTER", 0, -3)
    icon:SetSize(14, 14)
    icon:SetTexture("Interface\\Buttons\\Arrow-Down-Up")
    arrow.icon = icon
    ns.Tip(arrow, "Open some of the mail",
        function()
            return job and "Mail is being opened or returned. Click to stop." or "Choose what to open, or open or return the ticked mail."
        end)
    ns.DrawInbox = function()
        icon:SetShown(not job)
        arrow.text:SetText(job and "x" or "")
    end
    ns.DrawInbox()
    BuildBoxes()
end

-- How many mails, the gold and the refresh countdown, on its own frame over the empty bar above the mails
local gold

local function White(v) return "|cffffffff" .. v .. "|r" end

---------------------------------------------------------------------------
-- When the inbox is fetched again. Retail and Forever send the mail list at most every 15 seconds
-- (TradeSkillMaster uses 15 on both and 60 on the other Classic clients).
-- A fetch shows as more mail shown or more mail in all; taking mail only makes both smaller.
---------------------------------------------------------------------------
ns.REFRESH = 15
local fetched           -- GetTime() of the last fetch we know of
local seen              -- { num =, total = } at the last MAIL_INBOX_UPDATE, nil until the first one after opening

function ns.InboxUpdated(now)
    local num, total = GetInboxNumItems()
    num, total = num or 0, total or 0
    if not seen or num > seen.num or total > seen.total then fetched = now end
    seen = { num = num, total = total }
end

function ns.InboxForget() seen = nil end

-- GetTime() of the last fetch, nil while unknown
function ns.RefreshStart() return fetched end

-- Seconds until the next fetch, nil while unknown
function ns.RefreshLeft(now)
    if not fetched then return nil end
    -- the time passed first: fetched + REFRESH - now can land a hair over a whole second
    return math.max(0, ns.REFRESH - (now - fetched))
end

-- At zero, ask for the list. Not while mail is being opened: the list would move under the job.
function ns.RefreshTick(now)
    local left = ns.RefreshLeft(now)
    if not left or left > 0 or not CheckInbox then return end
    if job or (OpenAllMail and not OpenAllMail:IsEnabled()) then return end
    if C_Mail and C_Mail.IsCommandPending and C_Mail.IsCommandPending() then return end
    CheckInbox()
    fetched = now
end

local function Clock(sec)
    sec = math.ceil(sec)
    return ("%d:%02d"):format(math.floor(sec / 60), sec % 60)
end

function ns.InboxLine()
    local num, total = GetInboxNumItems()
    num, total = num or 0, total or 0
    local parts = {}
    if total > num then
        parts[1] = ("%s mails, %s shown, %s waiting"):format(White(total), White(num), White(total - num))
    else
        parts[1] = (total == 1 and "%s mail" or "%s mails"):format(White(total))
    end
    -- the ticked count is in the pull-down, not here: the line has no room for it
    local sum = ns.MailGold()
    if sum > 0 then parts[#parts + 1] = "Gold: " .. White(GetMoneyString and GetMoneyString(sum, true) or ns.Coins(sum)) end
    -- the countdown is on the mail window's round picture; here only when that picture can't be found
    local left = not ns.refreshPortrait and ns.RefreshLeft(GetTime())
    if left then parts[#parts + 1] = "Refresh " .. White(Clock(left)) end
    return table.concat(parts, "    ")
end

-- The countdown on the mail window's round picture in the corner: seconds over a swipe like a spell cooldown
local function Portrait()
    if not MailFrame then return nil end
    if MailFrame.GetPortrait then
        local ok, p = pcall(MailFrame.GetPortrait, MailFrame)
        if ok and p then return p end
    end
    local box = MailFrame.PortraitContainer
    local pic = MailFrame.portrait or (type(box) == "table" and box.portrait) or MailFramePortrait
    return type(pic) == "table" and pic or nil
end

ns.DIGIT_GAP = 1    -- pixels between the two digits of the countdown
ns.DIGIT_SIZE = 24  -- font size of the countdown

local function BuildPortrait()
    local pic = Portrait()
    if not pic then return end
    local f = CreateFrame("Frame", nil, MailFrame)
    f:SetAllPoints(pic)
    -- the picture and its ring sit on frames above MailFrame, so a level just over MailFrame is hidden behind them
    f:SetFrameStrata("HIGH")
    f:SetFrameLevel(20)
    f:EnableMouse(false)
    local ok, cd = pcall(CreateFrame, "Cooldown", nil, f, "CooldownFrameTemplate")
    if ok and cd then
        cd:SetAllPoints(f)
        if cd.SetDrawEdge then cd:SetDrawEdge(false) end
        if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
        -- a round shadow for the round picture
        if cd.SetSwipeTexture then cd:SetSwipeTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask") end
        if cd.SetSwipeColor then cd:SetSwipeColor(0, 0, 0, 0.7) end
        if cd.EnableMouse then cd:EnableMouse(false) end
        f.cooldown = cd
    end
    local over = CreateFrame("Frame", nil, f)
    over:SetAllPoints(f)
    over:SetFrameLevel(f:GetFrameLevel() + 3)
    -- one slot per digit: the font's digits are not all as wide, so a centred number would move as it counts
    local function Digit()
        local t = ns.Text(over, "CENTER")
        t:SetJustifyV("MIDDLE")
        -- the font of the rest of the mail window; the game's number font if it can't be loaded
        if NumberFontNormalHuge then t:SetFontObject(NumberFontNormalHuge) end
        t:SetFont("Fonts\\FRIZQT__.TTF", ns.DIGIT_SIZE, "OUTLINE")
        return t
    end
    f.tens, f.ones = Digit(), Digit()
    ns.refreshPortrait = f
end

function ns.DrawRefresh()
    local f = ns.refreshPortrait
    if not f then return end
    local start, left = ns.RefreshStart(), ns.RefreshLeft(GetTime())
    if not left or left <= 0 then
        f.tens:SetText("") f.ones:SetText("")
        if f.cooldown and f.from and f.cooldown.Clear then f.cooldown:Clear() end
        f.from = nil
        return
    end
    local n = math.ceil(left)
    -- two digits: the tens end at the middle and the ones start there, so each keeps its place.
    -- No width is set, so a wide digit is never cut short. One digit: in the middle.
    local gap = ns.DIGIT_GAP / 2
    f.tens:ClearAllPoints() f.ones:ClearAllPoints()
    if n >= 10 then
        f.tens:SetPoint("TOPRIGHT", f, "TOP", -gap, 0) f.tens:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -gap, 0)
        f.ones:SetPoint("TOPLEFT", f, "TOP", gap, 0) f.ones:SetPoint("BOTTOMLEFT", f, "BOTTOM", gap, 0)
        f.tens:SetJustifyH("RIGHT") f.ones:SetJustifyH("LEFT")
        f.tens:SetText(tostring(math.floor(n / 10)))
    else
        f.ones:SetPoint("TOP", f, "TOP") f.ones:SetPoint("BOTTOM", f, "BOTTOM")
        f.ones:SetJustifyH("CENTER")
        f.tens:SetText("")
    end
    f.ones:SetText(tostring(n % 10))
    if f.cooldown and start ~= f.from then
        f.cooldown:SetCooldown(start, ns.REFRESH)
        f.from = start
    end
end

local function DrawGold()
    if not (gold and gold:IsShown()) then return end
    gold.text:SetText(ns.InboxLine())
    -- the game writes in the same bar when the inbox is too full
    local crowded = InboxTooMuchMail and InboxTooMuchMail:IsShown()
    gold:ClearAllPoints()
    gold:SetPoint("CENTER", MailFrame, "TOP", crowded and 0 or 20, crowded and -53 or -40)
end

function ns.RedrawInbox()
    DrawBoxes()
    DrawGold()
    if ns.DrawRefresh then ns.DrawRefresh() end
    if ns.RefreshMailItems then ns.RefreshMailItems() end
end

local function ShowGold(show)
    if show and not gold then
        gold = CreateFrame("Frame", nil, UIParent)
        ns.inboxGold = gold
        gold:SetSize(400, 16)
        gold:SetFrameStrata("HIGH")
        gold:EnableMouse(false)
        gold.text = ns.Text(gold, "CENTER")
        gold.text:SetPoint("CENTER")
        gold.text:SetFontObject(GameFontNormalSmall)
        gold:RegisterEvent("MAIL_INBOX_UPDATE")
        -- after the game's own frame has had the same event
        gold:SetScript("OnEvent", function()
            ns.InboxUpdated(GetTime())
            C_Timer.After(0, function()
                Prune()
                -- only while it is open: what the game holds once it is closed is not known
                if Visible() then ns.SaveMailNote() end
                ns.RedrawInbox()
            end)
        end)
        -- the countdown, once a second
        local wait = 0
        gold:SetScript("OnUpdate", function(_, elapsed)
            wait = wait - (elapsed or 0)
            if wait > 0 then return end
            wait = 1
            ns.RefreshTick(GetTime())
            DrawGold()
            if ns.DrawRefresh then ns.DrawRefresh() end
        end)
    end
    if show and not ns.refreshPortrait then BuildPortrait() end
    if ns.refreshPortrait then ns.refreshPortrait:SetShown(show) end
    if not show then ns.InboxForget() end
    if gold then gold:SetShown(show) end
    DrawGold()
end

function ns.ShowInbox(show)
    ShowGold(show)
    if not show then
        CloseMenu()
        if arrow then arrow:Hide() end
        if ns.HideMailItems then ns.HideMailItems() end
        DrawBoxes()
        ns.InboxStop("Stopped, the inbox was closed.")
        return
    end
    if not OpenAllMail then return end
    if not arrow then Build() end
    arrow:Show()
    if ns.DrawMailItemsTab then ns.DrawMailItemsTab(true) end
    DrawBoxes()
end

function ns.HookInbox()
    if not InboxFrame then return end
    InboxFrame:HookScript("OnShow", function() ns.ShowInbox(true) end)
    InboxFrame:HookScript("OnHide", function() ns.ShowInbox(false) end)
    -- the rows change with the page
    if type(InboxFrame.Update) == "function" then
        hooksecurefunc(InboxFrame, "Update", function() DrawBoxes() end)
    elseif type(InboxFrame_Update) == "function" then
        hooksecurefunc("InboxFrame_Update", function() DrawBoxes() end)
    end
    if Visible() then ns.ShowInbox(true) end
end
