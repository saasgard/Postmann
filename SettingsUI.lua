-- Postmann - SettingsUI.lua
-- The settings window (/pm): settings on the left, the never-mail list on the right.

local ADDON, ns = ...

local WIDTH, HEIGHT, PAD, HEAD = 500, 400, 14, 32
local LEFT_W, ROW, ROWS = 230, 20, 11
local GOLD = { 1, 0.82, 0 }

local win
local offset = 0
local rows = {}
ns.neverRows = rows

local Refresh

function ns.SettingsShown() return win ~= nil and win:IsShown() and true or false end

local function Header(parent, text, x, y)
    local t = ns.Text(parent)
    t:SetPoint("TOPLEFT", x, y)
    t:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    t:SetText(text)
    return t
end

local function BuildSettings(f)
    local y = -10
    local function Place(b, height)
        b:SetPoint("TOPLEFT", 10, y)
        b:SetPoint("TOPRIGHT", -10, y)
        y = y - height
        return b
    end
    local function Section(text)
        Header(f, text, 10, y)
        y = y - 18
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
    y = y - 8

    Section("Right-click in your bags to add")
    win.clicks = {}
    for _, c in ipairs({ { "item", "All of one item" }, { "kind", "All of its category" } }) do
        local b = Place(ns.Button(f, "", function()
            ns.NextClick(c[1])
            Refresh()
            ns.RefreshPanel()
        end), 25)
        b.label = c[2]
        ns.Tip(b, c[2], "The key to hold while you right-click an item in your bags. Click here to choose another one.")
        win.clicks[c[1]] = b
    end
    y = y - 8

    Section("Sending")
    win.keep = Toggle("keep", "Keep the recipient", "The name stays after you send, and comes back the next time you open Send Mail.")
    win.warn = Toggle("warn", "Warn about new names",
        "The first time you send to a name, Send has to be pressed twice. Your characters, favorites and guild are never new.",
        function() ns.RefreshGuard() end)
    y = y - 10

    win.groups = Place(ns.Button(f, "Edit groups", function() ns.ToggleGroups() end), 25)
    win.place = Place(ns.Button(f, "Move the list back to the mail", function()
        ns.db.pos = nil
        ns.PlacePanel()
    end), 25)
end

local function BuildNever(f)
    win.neverTitle = Header(f, "Never mail", 10, -10)
    for i = 1, ROWS do
        local r = CreateFrame("Button", nil, f)
        r:SetHeight(ROW)
        r:SetPoint("TOPLEFT", 4, -28 - (i - 1) * ROW)
        r:SetPoint("TOPRIGHT", -4, -28 - (i - 1) * ROW)
        r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        ns.Bar(r, "HIGHLIGHT", 1, 1, 1, 0.1)
        r.text = ns.Text(r)
        r.text:SetPoint("LEFT", 6, 0)
        r.text:SetPoint("RIGHT", -4, 0)
        r:SetScript("OnClick", function(self, button)
            if button ~= "RightButton" or not self.row then return end
            self.row.remove()
            GameTooltip:Hide()
            Refresh()
            ns.RefreshPanel()
        end)
        r:SetScript("OnEnter", function(self)
            if not self.row then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(self.row.text, 1, 1, 1)
            GameTooltip:AddLine("Right-click to take this off the list.", nil, nil, nil, true)
            GameTooltip:Show()
        end)
        r:SetScript("OnLeave", function() GameTooltip:Hide() end)
        rows[i] = r
    end
    f:EnableMouseWheel(true)
    f:SetScript("OnMouseWheel", function(_, delta)
        offset = offset - delta * 2
        Refresh()
    end)
    win.help = ns.Text(f)
    win.help:SetPoint("BOTTOMLEFT", 10, 10)
    win.help:SetWidth(WIDTH - LEFT_W - 2 * PAD - 8 - 20)
    win.help:SetWordWrap(true)
    win.help:SetTextColor(0.6, 0.6, 0.6)
end

local function Build()
    win = CreateFrame("Frame", "PostmannSettings", UIParent)
    ns.settingsWindow = win
    ns.CloseOnEsc("PostmannSettings")
    win:Hide()
    win:SetSize(WIDTH, HEIGHT)
    win:SetPoint("CENTER")
    win:SetFrameStrata("DIALOG")
    win:SetToplevel(true)
    win:SetClampedToScreen(true)
    win:EnableMouse(true)
    win:SetMovable(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", function(self) self:StartMoving() end)
    win:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetUserPlaced(false)
    end)
    ns.BuildBack(win)
    local top = CreateFrame("Frame", nil, win)
    top:SetAllPoints()
    top:SetFrameLevel(win:GetFrameLevel() + 30)
    local title = ns.Text(top, "CENTER")
    title:SetFontObject(GameFontNormal)
    title:SetText("Postmann settings")
    win.close = ns.CornerButton(win, function() win:Hide() end)
    win.close:SetFrameLevel(win:GetFrameLevel() + 40)
    ns.Skin(function(game)
        title:ClearAllPoints()
        if game then title:SetPoint("TOP", win, "TOP", 0, -6) else title:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -7) end
        win.DrawBack(false)
        win.close.Draw("RedButton-Exit", "x")
    end)

    local l = ns.BuildInset(win)
    l:SetPoint("TOPLEFT", PAD, -HEAD)
    l:SetPoint("BOTTOMLEFT", PAD, 14)
    l:SetWidth(LEFT_W)
    BuildSettings(l)
    local r = ns.BuildInset(win)
    r:SetPoint("TOPLEFT", PAD + LEFT_W + 8, -HEAD)
    r:SetPoint("BOTTOMRIGHT", -PAD, 14)
    BuildNever(r)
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
    local list = ns.NeverRows()
    offset = math.max(0, math.min(offset, #list - ROWS))
    win.neverTitle:SetText(("Never mail (%d)"):format(#list))
    for i, r in ipairs(rows) do
        r.row = list[i + offset]
        r:SetShown(r.row ~= nil)
        if r.row then r.text:SetText(r.row.text) end
    end
    win.help:SetText(("%s on an item in your bags puts it here or takes it off, also while this window is open. Postmann never adds these to a mail.")
        :format(ns.ClickFor("never").label))
end
ns.RefreshSettings = function() Refresh() end

function ns.ToggleSettings()
    if not win then Build() end
    if win:IsShown() then return win:Hide() end
    win:Show()
    Refresh()
end
