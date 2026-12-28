-- Postmann - MailboxUI.lua
-- The mailboxes of all your characters in one window (/pm mail), as they were the last time each one had its
-- mailbox open: the game never shows another character's mail. See SaveMailNote in Expiry.lua.

local ADDON, ns = ...

local WIDTH, HEIGHT, PAD, HEAD = 500, 420, 14, 32
local LEFT_W, ROW, LEFT_ROWS, RIGHT_ROWS = 200, 20, 17, 15
local LEFT_ROOM, RIGHT_ROOM, BOTTOM = 342, 314, 34
local COIN = "Interface\\Icons\\INV_Misc_Coin_01"

local win
local chosen                      -- a name
local search                      -- the text in the search box, as a key
local leftOffset, rightOffset = 0, 0
local left, right = {}, {}
ns.mailboxNames, ns.mailboxRows = left, right

local Refresh

local function Now() return time and time() or GetTime() end

---------------------------------------------------------------------------
-- What is noted
---------------------------------------------------------------------------
-- The mails of a name that are still there, or nil when its mailbox has not been seen
local function Mails(name, now)
    local note = ns.MailNote(name)
    if not note or type(note.mails) ~= "table" then return nil end
    local list = {}
    for _, m in ipairs(note.mails) do
        if not m.ends or m.ends > now then list[#list + 1] = m end
    end
    return list, note
end

-- Your characters, this one first: { { name =, class =, mails = how many, or nil when not seen }, ... }
function ns.MailboxNames(now)
    now = now or Now()
    local list, seen = {}, {}
    local function Add(name)
        local key = ns.Key(name)
        if not key or seen[key] then return end
        seen[key] = true
        local mails = Mails(name, now)
        list[#list + 1] = { name = name, class = ns.ClassOf(name), mails = mails and #mails }
    end
    for name in pairs(ns.db.chars) do Add(name) end
    for name in pairs(ns.db.mail) do Add(name) end
    table.sort(list, function(a, b)
        local x, y = ns.Same(a.name, ns.me), ns.Same(b.name, ns.me)
        if x ~= y then return x end
        return ns.Key(a.name) < ns.Key(b.name)
    end)
    return list
end

-- A mailbox as rows: a heading for each mail, then the gold and the items in it.
-- nil when it has not been seen. The second value is { at =, mails =, money =, hidden = }.
function ns.MailboxRows(name, now)
    now = now or Now()
    local mails, note = Mails(name, now)
    if not mails then return nil end
    local rows, money = {}, 0
    for _, m in ipairs(mails) do
        rows[#rows + 1] = { header = m.subject or m.from or "Mail", mail = m, left = m.ends and m.ends - now }
        if (m.money or 0) > 0 then
            money = money + m.money
            rows[#rows + 1] = { text = ns.Coins(m.money), icon = COIN, mail = m }
        end
        if (m.cod or 0) > 0 then rows[#rows + 1] = { text = "COD: costs " .. ns.Coins(m.cod), icon = COIN, mail = m } end
        for _, it in ipairs(m.items or {}) do
            rows[#rows + 1] = { item = it.id, text = ns.ItemName(it.id, it.name), count = it.count, mail = m }
        end
    end
    return rows, { at = note.at, mails = #mails, money = money, hidden = note.hidden or 0 }
end

-- Items with the text in their name, in every mailbox: a heading for each character that has some
function ns.FindInMail(text, now)
    now = now or Now()
    local rows = {}
    for _, c in ipairs(ns.MailboxNames(now)) do
        local by, list = {}, {}
        for _, m in ipairs(Mails(c.name, now) or {}) do
            local here = {}
            for _, it in ipairs(m.items or {}) do
                local name = ns.ItemName(it.id, it.name)
                if (ns.Key(name) or ""):find(text, 1, true) then
                    local e = by[it.id]
                    if not e then
                        e = { item = it.id, text = name, count = 0, mails = 0 }
                        by[it.id], list[#list + 1] = e, e
                    end
                    e.count = e.count + it.count
                    if not here[it.id] then e.mails, here[it.id] = e.mails + 1, true end
                end
            end
        end
        if #list > 0 then
            table.sort(list, function(a, b)
                if a.text ~= b.text then return a.text < b.text end
                return a.item < b.item
            end)
            rows[#rows + 1] = { header = ns.Short(c.name) }
            for _, e in ipairs(list) do rows[#rows + 1] = e end
        end
    end
    return rows
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------
local function List(parent, count, rows, onWheel)
    for i = 1, count do
        local r = CreateFrame("Button", nil, parent)
        r:SetHeight(ROW)
        r.ShowHead = ns.HeadBand(r)
        r.ShowHover = ns.Bar(r, "HIGHLIGHT", 1, 1, 1, 0.1)
        r.ShowChosen = ns.Bar(r, "BACKGROUND", 1, 0.82, 0, 0.18)
        r.ShowChosen(false)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(16, 16)
        r.icon:SetPoint("LEFT", 4, 0)
        r.text = ns.Text(r)
        r.text:SetPoint("RIGHT", -38, 0)
        r.count = ns.Text(r, "RIGHT")
        r.count:SetPoint("RIGHT", -5, 0)
        rows[i] = r
    end
    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel", function(_, delta)
        onWheel(-delta * 2)
        Refresh()
        ns.RetipRows(rows)
    end)
end

local function Build()
    win = ns.MakeWindow("PostmannMailboxes", "Mailboxes", WIDTH, HEIGHT)
    ns.mailboxWindow = win

    local l = ns.BuildInset(win)
    l:SetPoint("TOPLEFT", PAD, -HEAD)
    l:SetPoint("BOTTOMLEFT", PAD, BOTTOM)
    l:SetWidth(LEFT_W)
    List(l, LEFT_ROWS, left, function(by) leftOffset = leftOffset + by end)
    for _, r in ipairs(left) do
        r.icon:Hide()
        r.text:SetPoint("LEFT", 5, 0)
        r:SetScript("OnClick", function()
            if not r.row then return end
            chosen, rightOffset = r.row.name, 0
            win.search:SetText("")
            win.search:ClearFocus()
            Refresh()
        end)
        ns.TipOn(r, function() return r.row end, function()
            ns.NameTip(r.row.name, { { "Click", "see its mailbox" } })
        end)
    end

    local x = PAD + LEFT_W + 8
    win.search = ns.Field(win)
    win.search:SetPoint("TOPLEFT", x, -HEAD)
    win.search:SetPoint("TOPRIGHT", -PAD, -HEAD)
    win.search.hint = ns.Text(win.search)
    win.search.hint:SetPoint("LEFT", 7, 0)
    win.search.hint:SetTextColor(ns.GREY, ns.GREY, ns.GREY)
    win.search.hint:SetText("Find an item in all mailboxes")
    win.search:SetScript("OnTextChanged", function(self)
        self.hint:SetShown(self:GetText() == "")
        search, rightOffset = ns.Key(self:GetText()), 0
        Refresh()
    end)
    win.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

    local r = ns.BuildInset(win)
    r:SetPoint("TOPLEFT", x, -HEAD - 28)
    r:SetPoint("BOTTOMRIGHT", -PAD, BOTTOM)
    List(r, RIGHT_ROWS, right, function(by) rightOffset = rightOffset + by end)
    for _, f in ipairs(right) do
        -- a heading that only is a character's name has nothing more to say
        ns.TipOn(f, function() return f.row and (f.row.mail or f.row.item) end, function()
            local row = f.row
            local function About()
                if row.mails then
                    ns.TipText(("%d in %d %s."):format(row.count, row.mails, row.mails == 1 and "mail" or "mails"))
                end
                if row.mail then
                    if row.mail.from then ns.TipText("From " .. row.mail.from .. ".") end
                    if row.mail.ends then ns.TipText(("Runs out in %s."):format(ns.TimeLeft(row.mail.ends - Now()))) end
                end
            end
            if row.item then return ns.TipItem(row.item, About) end
            ns.TipTitle(row.header or row.text)
            About()
        end)
    end
    win.help = ns.Text(r)
    win.help:SetPoint("TOPLEFT", 10, -12)
    win.help:SetWidth(WIDTH - x - PAD - 20)
    win.help:SetWordWrap(true)
    win.help:SetTextColor(ns.GREY, ns.GREY, ns.GREY)

    win.status = ns.Text(win)
    win.status:SetPoint("BOTTOMLEFT", PAD + 2, 14)
    win.status:SetPoint("BOTTOMRIGHT", -PAD - 2, 14)
    win.status:SetTextColor(ns.GREY, ns.GREY, ns.GREY)
end

local function Status(about, now)
    local ago = now - (about.at or now)
    local text = ("%s, %s. Seen %s."):format(about.mails == 1 and "1 mail" or about.mails .. " mails",
        about.money > 0 and ns.Coins(about.money) or "no gold", ago < 3600 and "just now" or ns.TimeLeft(ago) .. " ago")
    if about.hidden > 0 then text = text .. (" %d more didn't fit in the inbox."):format(about.hidden) end
    return text
end

function Refresh()
    if not (win and win:IsShown()) then return end
    local now = Now()
    leftOffset = ns.LayRows(left, ns.MailboxNames(now), leftOffset, LEFT_ROOM, 6)
    for _, r in ipairs(left) do
        local row = r.row
        if row then
            r.ShowHead(false)
            r.ShowChosen(not search and ns.Same(row.name, chosen))
            r.text:SetText(ns.Short(row.name) .. ns.SoonMark(row.name))
            r.count:SetText(row.mails or "-")
            local color = row.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[row.class]
            if color then r.text:SetTextColor(color.r, color.g, color.b) else r.text:SetTextColor(1, 1, 1) end
            local v = (row.mails or 0) > 0 and 1 or ns.GREY
            r.count:SetTextColor(v, v, v)
        end
    end

    local rows, about, help
    if search then
        rows = ns.FindInMail(search, now)
        help = #rows == 0 and "No mailbox has an item with that name." or nil
    else
        rows, about = ns.MailboxRows(chosen, now)
        if not rows then
            help = ("Open the mailbox on %s once, and its mail shows up here."):format(chosen and ns.Short(chosen) or "a character")
        elseif #rows == 0 then
            help = "The mailbox is empty."
        end
    end
    rightOffset = ns.LayRows(right, rows or {}, rightOffset, RIGHT_ROOM, 6)
    local warn = (ns.db.expireDays or 0) * 86400
    for _, r in ipairs(right) do
        local row = r.row
        if row then
            r.ShowHead(row.header ~= nil)
            r.ShowHover(row.header == nil)
            local icon = row.icon or row.item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(row.item)
            r.icon:SetShown(icon and true or false)
            if icon then r.icon:SetTexture(icon) end
            r.text:SetPoint("LEFT", row.header and 5 or 24, 0)
            r.text:SetText(row.header or row.text)
            if row.header then r.text:SetTextColor(1, 0.82, 0) else r.text:SetTextColor(1, 1, 1) end
            r.count:SetText(row.left and ns.ShortLeft(row.left) or row.count or "")
            if row.left and row.left <= warn then
                r.count:SetTextColor(1, 0.35, 0.3)
            elseif row.left then
                r.count:SetTextColor(ns.GREY, ns.GREY, ns.GREY)
            else
                r.count:SetTextColor(1, 1, 1)
            end
        end
    end
    win.help:SetShown(help ~= nil)
    win.help:SetText(help or "")
    win.status:SetText(about and Status(about, now) or "")
end
ns.RefreshMailboxes = function() Refresh() end

function ns.ToggleMailboxes()
    if not win then Build() end
    if win:IsShown() then return win:Hide() end
    chosen, leftOffset, rightOffset = chosen or ns.me, 0, 0
    win:Show()
    win.search:SetText("")
    Refresh()
end
