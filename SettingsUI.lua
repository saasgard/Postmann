-- Postmann - SettingsUI.lua
-- The settings window (/pm): settings on the left; on the right the names with their groups, or the never-mail list.

local ADDON, ns = ...

local WIDTH, HEIGHT, PAD, HEAD = 520, 495, 14, 32
local LEFT_W, ROW, ROWS = 230, 20, 15
local ROOM, SECTION = 300, 8        -- for the rows on the right, and the space between two sections
local GOLD = { 1, 0.82, 0 }

local win
local offset = 0
local rows = {}
local page = "names"              -- names, never
local opened                      -- the name whose groups are shown: { name = } (no name: {})
ns.settingsRows = rows

local Refresh

function ns.SettingsShown() return win ~= nil and win:IsShown() and true or false end

local function Header(parent, text, y)
    local h = CreateFrame("Frame", nil, parent)
    h:SetHeight(18)
    h:SetPoint("TOPLEFT", 4, y)
    h:SetPoint("TOPRIGHT", -4, y)
    ns.HeadBand(h)(true)
    local t = ns.Text(h)
    t:SetPoint("LEFT", 6, 0)
    t:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    t:SetText(text)
end

local function BuildSettings(f)
    local y = -6
    local function Place(b, height)
        b:SetPoint("TOPLEFT", 10, y)
        b:SetPoint("TOPRIGHT", -10, y)
        y = y - height
        return b
    end
    local function Section(text)
        Header(f, text, y)
        y = y - 20
    end
    local function Toggle(key, label, tip, after)
        local b = Place(ns.CheckButton(f, label, function()
            ns.db[key] = not ns.db[key]
            if after then after() end
            Refresh()
            ns.RefreshPanel()
        end), 24)
        ns.Tip(b, label, tip)
        return b
    end

    Section("Look")
    win.skins = {}
    for i, c in ipairs(ns.SKINS) do
        local b = Place(ns.CheckButton(f, c.label, function()
            ns.db.skin = c.key
            ns.ApplySkin()
        end), 24)
        b.key = c.key
        win.skins[i] = b
    end
    y = y - SECTION

    Section("Right-click in your bags to add")
    win.clicks = {}
    for _, c in ipairs({ { "item", "All of one item" }, { "kind", "All of its category" } }) do
        local b = Place(ns.Button(f, "", function()
            ns.NextClick(c[1])
            Refresh()
            ns.RefreshPanel()
        end), 25)
        b.label = c[2]
        ns.Tip(b, c[2], "The key to hold while you right-click an item in your bags.", { { "Click", "choose another key" } })
        win.clicks[c[1]] = b
    end
    y = y - SECTION

    Section("Sending")
    win.keep = Toggle("keep", "Keep the recipient", "The name stays after you send, and comes back the next time you open Send Mail.")
    win.warn = Toggle("warn", "Warn about new names",
        "The first time you send to a name, Send has to be pressed twice. Your characters, favorites and guild are never new.",
        function() ns.RefreshGuard() end)
    win.goldSubject = Toggle("goldSubject", "Gold as the subject",
        "A mail with only gold gets the amount as its subject, like 12g 50s. A subject you write yourself stays.",
        function() ns.FillSubject() end)
    y = y - SECTION

    Section("Inbox")
    win.ticks = Toggle("inboxTicks", "Tick boxes on the mail",
        "A box on each mail. Open or return the ticked mail from the arrow beside Open All.",
        function()
            if not ns.db.inboxTicks then ns.UntickAll() end
            ns.RedrawInbox()
        end)
    win.expire = Place(ns.Button(f, "", function()
        ns.NextExpireDays()
        Refresh()
        ns.RefreshPanel()
    end), 25)
    ns.Tip(win.expire, "Warn about mail running out",
        "Mail with items or gold that runs out within this many days is named in chat when you log in, and marked in red beside your characters in the list. Each character's mail is known from the last time it opened the mailbox.", { { "Click", "choose another number" } })
    y = y - SECTION

    win.groups = Place(ns.Button(f, "Edit groups", function() ns.ToggleGroups() end), 25)
    win.queue = Place(ns.Button(f, "Open the queue", function() ns.ToggleQueue() end), 25)
    win.mailboxes = Place(ns.Button(f, "See all mailboxes", function() ns.ToggleMailboxes() end), 25)
    ns.Tip(win.mailboxes, "See all mailboxes", "The mail of all your characters, from the last time each one had its mailbox open. /pm mail opens it anywhere.")
    win.place = Place(ns.Button(f, "Move the list back to the mail", function()
        ns.db.pos = nil
        ns.PlacePanel()
    end), 25)
end

local function Show(what)
    page, opened, offset = what, nil, 0
    Refresh()
end

local function BuildRight(f)
    win.tabs = {}
    for i, t in ipairs({ { "names", "Groups by name" }, { "never", "Never mail" } }) do
        local b = ns.Button(f, t[2], function() Show(t[1]) end)
        b:SetWidth((WIDTH - LEFT_W - 2 * PAD - 8 - 8 - 3) / 2)
        if i == 1 then b:SetPoint("TOPLEFT", 4, -6) else b:SetPoint("TOPRIGHT", -4, -6) end
        win.tabs[t[1]] = b
    end
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, f)
        r:SetHeight(ROW)
        r.ShowHead = ns.HeadBand(r)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.ShowHover = ns.Bar(r, "HIGHLIGHT", 1, 1, 1, 0.1)
        r.text = ns.Text(r)
        r.text:SetPoint("LEFT", 5, 0)
        r.text:SetPoint("RIGHT", -34, 0)
        r.count = ns.Text(r, "RIGHT")
        r.count:SetPoint("RIGHT", -5, 0)
        ns.TickBox(r)
        r:SetScript("OnClick", function(self, button)
            local row = self.row
            if not row or row.header then return end
            if row.toggle then
                row.toggle()
            elseif row.remove then
                if button ~= "RightButton" then return end
                row.remove()
            elseif row.back then
                return Show("names")
            else
                opened, offset = { name = row.name }, 0
            end
            ns.HideTip()
            Refresh()
            ns.RefreshPanel()
        end)
        ns.TipOn(r, function() return r.row and not r.row.header and not r.row.back end, function()
            local row = r.row
            if row.name then return ns.NameTip(row.name, { { "Click", "choose its groups" } }) end
            ns.TipTitle(row.text)
            ns.TipControls({ row.remove and { "Right-click", "take it off the list" }
                or row.toggle and { "Click", "turn it on or off for the name" }
                or { "Click", "choose the groups" } })
        end)
        rows[i] = r
    end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * 2
        Refresh()
        ns.RetipRows(rows)
    end)
    win.help = ns.Text(f)
    win.help:SetPoint("BOTTOMLEFT", 10, 10)
    win.help:SetWidth(WIDTH - LEFT_W - 2 * PAD - 8 - 20)
    win.help:SetWordWrap(true)
    win.help:SetTextColor(ns.GREY, ns.GREY, ns.GREY)
end

local function Build()
    win = ns.MakeWindow("PostmannSettings", "Postmann settings", WIDTH, HEIGHT)
    ns.settingsWindow = win

    local l = ns.BuildInset(win)
    l:SetPoint("TOPLEFT", PAD, -HEAD)
    l:SetPoint("BOTTOMLEFT", PAD, 14)
    l:SetWidth(LEFT_W)
    BuildSettings(l)
    local r = ns.BuildInset(win)
    r:SetPoint("TOPLEFT", PAD + LEFT_W + 8, -HEAD)
    r:SetPoint("BOTTOMRIGHT", -PAD, 14)
    BuildRight(r)
end

function Refresh()
    if not ns.SettingsShown() then return end
    for _, b in ipairs(win.skins) do b.Check(b.key == (ns.db.skin == "modern" and "modern" or "game")) end
    for action, b in pairs(win.clicks) do
        -- "Alt + right-click" without the click, which the header says
        b.text:SetText(b.label .. ": " .. ns.ClickFor(action).label:gsub(" %+ right%-click$", ""))
    end
    win.keep.Check(ns.db.keep)
    win.warn.Check(ns.db.warn)
    win.goldSubject.Check(ns.db.goldSubject)
    win.ticks.Check(ns.db.inboxTicks)
    local days = ns.db.expireDays or 0
    win.expire.text:SetText(days <= 0 and "Warn about mail: off"
        or ("Warn about mail: %s before"):format(ns.TimeLeft(days * 86400)))
    local never = ns.NeverRows()
    win.tabs.never.text:SetText(("Never mail (%d)"):format(#never))
    for key, b in pairs(win.tabs) do b.SetPicked(key == page) end
    local list, help
    if page == "never" then
        list = never
        help = ("%s on an item in your bags puts it here or takes it off, also while this window is open. Postmann never adds these to a mail.")
            :format(ns.ClickFor("never").label)
    elseif opened then
        list = { { text = "< All names", back = true }, { header = opened.name or "When the To field is empty" } }
        for _, row in ipairs(ns.TickRows(opened.name, ns.BagItems())) do list[#list + 1] = row end
        help = #list == 2 and "No groups yet. Press Edit groups to make one."
            or "Tick the groups that go to this name. Green is how many stacks you have."
    else
        list = ns.NameRows()
        for _, row in ipairs(list) do
            if not row.header then row.groups = ns.TickCount(row.name) end
        end
        help = "Click a name to choose its groups. The number is how many are ticked."
    end
    offset = ns.LayRows(rows, list, offset, ROOM, 34)
    for _, r in ipairs(rows) do
        local row = r.row
        if row then
            r.ShowHead(row.header ~= nil)
            r.DrawGroup(row)
            r.ShowHover(not row.header)
            r.text:SetText(row.header or row.text)
            local n = row.count or row.groups or 0
            r.count:SetText(n > 0 and n or "")
            if row.count then r.count:SetTextColor(0.4, 0.9, 0.4) else r.count:SetTextColor(1, 0.82, 0) end
            local color = row.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[row.class]
            if row.header then
                r.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
            elseif color then
                r.text:SetTextColor(color.r, color.g, color.b)
            else
                r.text:SetTextColor(1, 1, 1)
            end
        end
    end
    win.help:SetText(help)
end
ns.RefreshSettings = function() Refresh() end

function ns.ToggleSettings()
    if not win then Build() end
    if win:IsShown() then return win:Hide() end
    opened, offset = nil, 0
    win:Show()
    Refresh()
end
