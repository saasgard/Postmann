-- Postmann - Inbox.lua
-- A pull-down beside the game's Open All button: All Sold, All Bought, All Cancelled, All Expired, All Other.
-- Takes money and items one at a time, the way the game's own Open All does. COD and GM mail are left alone.
-- Above the list it shows how much gold is in the mail.

local ADDON, ns = ...

local DELAY = 0.15        -- the game's own pace
local TIMEOUT = 5         -- seconds to wait for the server before giving up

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

---------------------------------------------------------------------------
-- Opening
---------------------------------------------------------------------------
local job       -- { kind =, label =, mails =, money =, failed = {}, skip = {}, waiting =, since =, last = }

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

local function MailKey(index)
    local _, _, _, subject, money, _, daysLeft, items = GetInboxHeaderInfo(index)
    if ns.IsSecret(subject) or ns.IsSecret(daysLeft) then return index end
    return table.concat({ tostring(subject), tostring(money), tostring(daysLeft), tostring(items) }, "|")
end

function ns.Coins(copper)
    local parts = {}
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return table.concat(parts, " ")
end

local function Draw() if ns.DrawInbox then ns.DrawInbox() end end

function ns.InboxBusy() return job ~= nil end

function ns.InboxStop(why)
    local j = job
    if not j then return end
    job = nil
    if C_Mail and C_Mail.SetOpeningAll then C_Mail.SetOpeningAll(false) end
    local text = ("%s: %d %s opened"):format(j.label, j.mails, j.mails == 1 and "mail" or "mails")
    if j.money > 0 then text = text .. ", " .. ns.Coins(j.money) end
    text = text .. "."
    if why then
        text = text .. " " .. why
    else
        local num, total = GetInboxNumItems()
        if num and total and total > num then
            text = text .. (" %d more are not in the inbox yet."):format(total - num)
        end
    end
    ns.Print(text)
    Draw()
end

-- The first thing to take: index, attachment slot (nil for money), money, items
local function FindNext(j)
    local blocked
    local free = C_Container.CalculateTotalNumberOfFreeBagSlots()
    for i = 1, (GetInboxNumItems()) or 0 do
        local kind, money, items = ns.MailKind(i)
        if kind == j.kind and not j.skip[MailKey(i)] then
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

local Tick

local function Again()
    local j = job
    C_Timer.After(DELAY, function()
        if job == j then Tick() end
    end)
end

function Tick()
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
        if Signature() == job.waiting then
            if now - job.since > TIMEOUT then return ns.InboxStop("Stopped, the next mail could not be taken.") end
            return Again()
        end
        job.waiting = nil
        job.money = job.money + job.last.money
        if job.last.done then job.mails = job.mails + 1 end
    end
    local index, slot, money, items = FindNext(job)
    if not index then return ns.InboxStop(slot and "Your bags are full." or nil) end
    job.waiting, job.since = Signature(), now
    job.last = { key = MailKey(index), money = money, done = items == 0 or (not not slot and items == 1) }
    if slot then TakeInboxItem(index, slot) else TakeInboxMoney(index) end
    if job then Again() end
end

function ns.InboxStart(kind)
    if job or not Visible() then return end
    if OpenAllMail and not OpenAllMail:IsEnabled() then return ns.Print("the game is already opening mail.") end
    local label
    for _, c in ipairs(ns.CATEGORIES) do
        if c.key == kind then label = c.label end
    end
    if not label then return end
    job = { kind = kind, label = label, mails = 0, money = 0, failed = {}, skip = {}, since = GetTime() }
    if C_Mail and C_Mail.SetOpeningAll then C_Mail.SetOpeningAll(true) end
    Draw()
    Tick()
end

function ns.InboxFailed(itemID)
    if not (job and job.waiting) then return end
    if itemID and not ns.IsSecret(itemID) then job.failed[itemID] = true else job.skip[job.last.key] = true end
    job.waiting = nil
end

local events = CreateFrame("Frame")
ns.inboxEvents = events
events:RegisterEvent("MAIL_FAILED")
pcall(events.RegisterEvent, events, "MAIL_OPEN_ALL_CANCELED")
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "MAIL_FAILED" then
        ns.InboxFailed(arg1)
    else
        ns.InboxStop("Stopped.")
    end
end)

---------------------------------------------------------------------------
-- The pull-down
---------------------------------------------------------------------------
local arrow, menu

local function CloseMenu() if menu then menu:Hide() end end

local function BuildMenu()
    local W, H, PAD = 160, 20, 6
    menu = CreateFrame("Frame", "PostmannInboxMenu", arrow, BackdropTemplateMixin and "BackdropTemplate" or nil)
    ns.inboxMenu = menu
    ns.CloseOnEsc("PostmannInboxMenu")
    menu:Hide()
    menu:SetSize(W, #ns.CATEGORIES * H + 2 * PAD)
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
    for i, c in ipairs(ns.CATEGORIES) do
        local r = CreateFrame("Button", nil, menu)
        r:SetHeight(H)
        r:SetPoint("TOPLEFT", PAD, -PAD - (i - 1) * H)
        r:SetPoint("TOPRIGHT", -PAD, -PAD - (i - 1) * H)
        ns.Bar(r, "HIGHLIGHT", 1, 1, 1, 0.1)
        r.text = ns.Text(r)
        r.text:SetPoint("LEFT", 6, 0)
        r.text:SetText(c.label)
        r.count = ns.Text(r, "RIGHT")
        r.count:SetPoint("RIGHT", -6, 0)
        r:SetScript("OnClick", function()
            CloseMenu()
            ns.InboxStart(c.key)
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
    local n = ns.CountMail()
    for i, c in ipairs(ns.CATEGORIES) do
        local r, count = menu.rows[i], n[c.key] or 0
        r.count:SetText(count)
        r:SetEnabled(count > 0)
        local v = count > 0 and 1 or 0.45
        r.text:SetTextColor(v, v, v)
        r.count:SetTextColor(v, v, v)
    end
    GameTooltip:Hide()
    menu:Show()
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
    ns.Tip(arrow, "Open some of the mail", "Choose what to open. While mail is being opened, click here to stop.")
    ns.DrawInbox = function()
        icon:SetShown(not job)
        arrow.text:SetText(job and "x" or "")
    end
    ns.DrawInbox()
end

-- The gold, on its own frame over the empty bar above the mails
local gold

local function DrawGold()
    if not (gold and gold:IsShown()) then return end
    local sum, more = ns.MailGold()
    if sum == 0 then return gold.text:SetText("") end
    local money = GetMoneyString and GetMoneyString(sum, true) or ns.Coins(sum)
    gold.text:SetText("Gold in the mail: |cffffffff" .. money .. "|r"
        .. (more > 0 and (" (%d more mails waiting)"):format(more) or ""))
    -- the game writes in the same bar when the inbox is too full
    local crowded = InboxTooMuchMail and InboxTooMuchMail:IsShown()
    gold:ClearAllPoints()
    gold:SetPoint("CENTER", MailFrame, "TOP", crowded and 0 or 20, crowded and -53 or -40)
end

local function ShowGold(show)
    if show and not gold then
        gold = CreateFrame("Frame", nil, UIParent)
        ns.inboxGold = gold
        gold:SetSize(260, 16)
        gold:SetFrameStrata("HIGH")
        gold:EnableMouse(false)
        gold.text = ns.Text(gold, "CENTER")
        gold.text:SetPoint("CENTER")
        gold.text:SetFontObject(GameFontNormalSmall)
        gold:RegisterEvent("MAIL_INBOX_UPDATE")
        -- after the game's own frame has had the same event
        gold:SetScript("OnEvent", function() C_Timer.After(0, DrawGold) end)
    end
    if gold then gold:SetShown(show) end
    DrawGold()
end

function ns.ShowInbox(show)
    ShowGold(show)
    if not show then
        CloseMenu()
        if arrow then arrow:Hide() end
        ns.InboxStop("Stopped, the inbox was closed.")
        return
    end
    if not OpenAllMail then return end
    if not arrow then Build() end
    arrow:Show()
end

function ns.HookInbox()
    if not InboxFrame then return end
    InboxFrame:HookScript("OnShow", function() ns.ShowInbox(true) end)
    InboxFrame:HookScript("OnHide", function() ns.ShowInbox(false) end)
    if Visible() then ns.ShowInbox(true) end
end
