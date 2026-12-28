-- Fake WoW, then tests. Every test starts from a fresh addon.
local mt, M = {}, {}
local function obj() return setmetatable({ _s = {}, _shown = true }, mt) end
function M:SetScript(n, f) self._s[n] = f end
function M:HookScript(n, f)
    local o = self._s[n]
    self._s[n] = o and function(...) o(...) f(...) end or f
end
function M:Show()
    local was = self._shown
    self._shown = true
    if not was and self._s.OnShow then self._s.OnShow(self) end
end
function M:Hide()
    local was = self._shown
    self._shown = false
    if was and self._s.OnHide then self._s.OnHide(self) end
end
function M:SetShown(v) if v then self:Show() else self:Hide() end end
function M:IsShown() return self._shown end
function M:IsVisible() return self._shown and (not self.parent or self.parent:IsVisible()) end
function M:SetText(v)
    self._text = v
    if self._s.OnTextChanged then self._s.OnTextChanged(self) end
end
function M:GetFrameLevel() return 1 end
function M:GetVerticalScroll() return 0 end
function M:GetHeight() return 100 end
function M:HasFocus() return false end
function M:GetText() return self._text or "" end
function M:CreateTexture() return obj() end
function M:CreateFontString() return obj() end
-- any other method does nothing
mt.__index = function(_, k)
    if M[k] then return M[k] end
    if type(k) == "string" and k:match("^%u") then return function() end end
end

local ns, clock, timers, out, bags, mail, used, conjured, inbox, taken, refuse, asked, sentBack
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
UIParent, GameTooltip = obj(), obj()
SlashCmdList = {}
UISpecialFrames = { "ItemRefTooltip" }
function UnitName() return ME, ME2 end
function UnitClass() return "Druid", "DRUID" end
function UnitFactionGroup() return "Alliance" end
function print(s) out[#out + 1] = s end
function InCombatLockdown() return COMBAT end
function CursorHasItem() return CURSOR end
function GetMouseButtonClicked() return BTN end
function IsControlKeyDown() return CTRL end
function IsAltKeyDown() return ALT end
function IsShiftKeyDown() return SHIFT end
function hooksecurefunc(n, f)
    local o = _G[n]
    _G[n] = function(...) o(...) f(...) end
end
function CreateFrame() return obj() end
C_Timer = { After = function(d, f) timers[#timers + 1] = { clock + d, f } end }
function HasSendMailItem(i) return mail[i] ~= nil end
function GetSendMailItem(i)
    local p = mail[i]
    if p then
        local it = bags[p[1]][p[2]]
        return "Item " .. it.itemID, it.itemID, nil, p[3] or it.stackCount or 1
    end
end
-- the game puts the whole stack in the mail when a split one is dropped there
function ClickSendMailItemButton() error("a split stack must go to the bags first") end
function MoneyInputFrame_GetCopper() return COPPER end
NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5
function GetTime() return clock end
-- items 7 and 9 are cloth, 8 is leather, 10 is leather armor
local CLASS = { [7] = { 7, 5 }, [9] = { 7, 5 }, [8] = { 7, 6 }, [10] = { 4, 2 } }
C_Item = {
    GetItemInfoInstant = function(id)
        local c = CLASS[id]
        if c then return id, "", "", "", 1, c[1], c[2] end
    end,
    GetItemSubClassInfo = function(c, s)
        return ({ ["7:5"] = "Cloth", ["7:6"] = "Leather", ["4:2"] = "Leather" })[c .. ":" .. s]
    end,
    GetItemCount = function(id) return HAVE[id] or 0 end,
    GetItemNameByID = function(id) return ({ [7] = "Linen", [8] = "Hide" })[id] end,
    RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end,
    GetItemClassInfo = function(c) return c == 4 and "Armor" or "Trade Goods" end,
}
function GetCursorInfo()
    if HELD then return "item", HELD, "[Held " .. HELD .. "]" end
end
function GetCursorPosition() return MX or 0, 0 end
function IsMouseButtonDown() return DOWN end
function ClearCursor() error("the cursor must not be changed") end
function M:IsMouseOver() return self.mouse == true end
function M:GetEffectiveScale() return 1 end
function M:SetEnabled(v) self._enabled = v end
function IsInGuild() return true end
function GetNumGuildMembers() return 1 end
function GetGuildRosterInfo() return GUILDMATE or "Guild Mate-Some Realm", nil, nil, nil, nil, nil, nil, nil, nil, nil, GUILDCLASS end
AUCTION_SOLD_MAIL_SUBJECT, AUCTION_WON_MAIL_SUBJECT = "Auction successful: %s", "Auction won: %s"
AUCTION_REMOVED_MAIL_SUBJECT, AUCTION_EXPIRED_MAIL_SUBJECT = "Auction cancelled: %1$s", "Auction expired (%s)"
C_Mail = { SetOpeningAll = function(v) OPENING = v end, IsCommandPending = function() return PENDING end }
function GetInboxNumItems() return #inbox, #inbox + (LATER or 0) end
function GetInboxHeaderInfo(i)
    local m = inbox[i]
    return nil, nil, m.from or "x", m.subject, m.money or 0, m.cod or 0, (m.days or 30) - clock / 86400,
        m.items and #m.items > 0 and #m.items or nil,
        nil, nil, nil, nil, m.gm
end
function GetInboxInvoiceInfo(i) return inbox[i].invoice end
function HasInboxItem(i, s) return inbox[i].items ~= nil and inbox[i].items[s] ~= nil end
-- an item is an itemID, or { itemID, count }
function GetInboxItem(i, s)
    local it = inbox[i].items[s]
    if type(it) == "table" then return "Item " .. it[1], it[1], nil, it[2] end
    return "n", it, nil, 1
end
-- The server answers after a moment. refuse is an item it keeps, SILENT never answers.
local function server(i, f)
    taken = taken + 1
    local m = inbox[i]
    if SILENT then return end
    PENDING = not QUIET
    C_Timer.After(0.2, function()
        PENDING = false
        f(m)
        if (m.money or 0) == 0 and #(m.items or {}) == 0 and not m.letter then
            for k, v in ipairs(inbox) do
                if v == m then table.remove(inbox, k) break end
            end
        end
    end)
end
function GetMoney() return GOLD end
function TakeInboxMoney(i)
    server(i, function(m)
        local n = m.money or 0
        m.money = 0
        if BAGLAG then C_Timer.After(BAGLAG, function() GOLD = GOLD + n end) else GOLD = GOLD + n end
    end)
end
-- auction and returned mail can only be deleted
function InboxItemCanDelete(i) return inbox[i].invoice ~= nil or inbox[i].returned == true end
function ReturnInboxItem(i)
    server(i, function(m)
        m.money, m.items, m.letter = 0, {}, nil
        sentBack[#sentBack + 1] = m.subject
    end)
end
function TakeInboxItem(i, s)
    local it = inbox[i].items[s]
    server(i, function(m)
        if m.items[s] ~= it then return end        -- asked for twice
        if m.items[s] == refuse then
            ns.inboxEvents._s.OnEvent(nil, "MAIL_FAILED", refuse)
            return
        end
        table.remove(m.items, s)
        local id, n = it, 1
        if type(it) == "table" then id, n = it[1], it[2] end
        local function land() HAVE[id] = (HAVE[id] or 0) + n end
        if BAGLAG then C_Timer.After(BAGLAG, land) else land() end
        FREE = FREE - 1
    end)
end
C_Container = {
    CalculateTotalNumberOfFreeBagSlots = function() return FREE end,
    GetContainerNumSlots = function(b) return bags[b] and 20 or 0 end,
    GetContainerItemInfo = function(b, s) return bags[b] and bags[b][s] end,
    SplitContainerItem = function(b, s, n)
        bags[b][s].isLocked = true
        SPLIT, CURSOR = { b, s, n }, true
    end,
    -- drops the split stack in an empty slot; it lands a moment later
    PickupContainerItem = function(b, s)
        local sp = SPLIT
        if not sp or bags[b][s] then return end
        SPLIT, CURSOR = nil, false
        local from = bags[sp[1]][sp[2]]
        bags[b][s] = { itemID = from.itemID, stackCount = sp[3], isLocked = true }
        from.stackCount = from.stackCount - sp[3]
        C_Timer.After(0.3, function()
            from.isLocked = false
            if bags[b][s] then bags[b][s].isLocked = false end
        end)
    end,
    UseContainerItem = function(b, s)
        local i = bags[b][s]
        if not SendMailFrame:IsVisible() then used[#used + 1] = i.itemID return end
        if i.itemID == conjured then return end
        for k = 1, 12 do
            if not mail[k] then
                mail[k] = { b, s }
                i.isLocked = true
                return
            end
        end
    end,
}

local function advance(sec)
    local stop = clock + sec
    while true do
        table.sort(timers, function(a, b) return a[1] < b[1] end)
        if not timers[1] or timers[1][1] > stop then break end
        local t = table.remove(timers, 1)
        clock = t[1]
        t[2]()
    end
    clock = stop
end
local function fire(e, ...) ns.events._s.OnEvent(ns.events, e, ...) end
local function loc(b, s)
    return { IsBagAndSlot = function() return true end, GetBagAndSlot = function() return b, s end }
end
local function click(b, s)
    BTN, ALT = "RightButton", true
    HandleModifiedItemClick("[link]", loc(b, s))
    ALT = false
end
local function kindClick(b, s)
    BTN, CTRL = "RightButton", true
    HandleModifiedItemClick("[link]", loc(b, s))
    CTRL = false
end
local function neverClick(b, s)
    BTN, CTRL, ALT = "RightButton", true, true
    HandleModifiedItemClick("[link]", loc(b, s))
    CTRL, ALT = false, false
end
-- Press Send: the game sends, then empties the field and the bags. With lag the bags empty later.
local function send(lag)
    SendMail(SendMailNameEditBox:GetText(), "s", "b")
    local sent = mail
    mail = {}
    for _, p in pairs(sent) do bags[p[1]][p[2]].isLocked = not lag end
    fire("MAIL_SEND_SUCCESS")
    SendMailNameEditBox:SetText("")
    SendMailSubjectEditBox:SetText("")
    local function empty() for _, p in pairs(sent) do bags[p[1]][p[2]] = nil end end
    if lag then C_Timer.After(lag, empty) else empty() end
end
local function fresh(db)
    ME, ME2, COMBAT, CURSOR = "Brave", "Miller", false, false
    -- RETAIL: names have a realm, like on the Retail client
    WOW_PROJECT_MAINLINE, WOW_PROJECT_ID, GetRealmName, GetNormalizedRealmName = nil, nil, nil, nil
    GetAutoCompleteRealms = nil
    if RETAIL then
        ME, ME2 = "Bob", nil
        WOW_PROJECT_MAINLINE, WOW_PROJECT_ID = 1, 1
        GetRealmName = function() return "Argent Dawn" end
        GetNormalizedRealmName = function() return "ArgentDawn" end
    end
    BTN, CTRL, ALT, SHIFT, conjured = nil, false, false, false, nil
    clock, timers, out, bags, mail, used = 0, {}, {}, { [0] = {}, [1] = {} }, {}, {}
    asked, HELD = {}, nil
    HAVE, QUIET, BAGLAG, GOLD = {}, false, nil, 5000
    inbox, taken, refuse, PENDING, SILENT, FREE, LATER, OPENING = {}, 0, nil, false, false, 50, 0, false
    InboxFrame, OpenAllMail = obj(), obj()
    sentBack = {}
    -- the game's seven rows of mail
    for i = 1, 7 do
        _G["MailItem" .. i] = obj()
        _G["MailItem" .. i .. "Button"] = obj()
        _G["MailItem" .. i .. "Button"].index = i
    end
    InboxFrame._shown, OpenAllMail.on = false, true
    OpenAllMail.IsEnabled = function(self) return self.on end
    MailFrame, SendMailFrame, SendMailNameEditBox = obj(), obj(), obj()
    SendMailSubjectEditBox, SendMailMoney, SendMailCODButton = obj(), obj(), obj()
    SendMailMoneyGold, SendMailMoneySilver, SendMailMoneyCopper = obj(), obj(), obj()
    SendMailCODButton.GetChecked = function() return CODON end
    COPPER, CODON, SPLIT = 0, false, nil
    SendMailMailButton = obj()
    SendMailFrame.parent, SendMailFrame._shown = MailFrame, false
    SendMail = function() end
    HandleModifiedItemClick = function() end
    PostmannDB = db
    ns = {}
    for _, f in ipairs({ "Core", "Rules", "Lists", "Groups", "Queue", "Attach", "Subject", "Tooltip", "Panel", "Inbox", "Expiry", "GroupsUI", "SettingsUI", "QueueUI", "InboxItemsUI", "MailboxUI" }) do
        assert(loadfile(DIR .. "/" .. f .. ".lua"))("Postmann", ns)
    end
    fire("ADDON_LOADED", "Postmann")
    fire("PLAYER_LOGIN")
end
local function open() SendMailFrame:Show() advance(0.01) end
local function stacks(n, id, from)
    for i = 0, n - 1 do
        local k = (from or 0) + i
        bags[math.floor(k / 20)][k % 20 + 1] = { itemID = id, stackCount = 20 }
    end
end
local function count() local n = 0 for _ in pairs(mail) do n = n + 1 end return n end
local function said(p)
    for _, s in ipairs(out) do if s:find(p, 1, true) then return true end end
    return false
end
local function to() return SendMailNameEditBox:GetText() end
local function write(s) SendMailNameEditBox:SetText(s) end

local passed, failed = 0, 0
local function eq(a, b, what)
    if a ~= b then error((what or "") .. " expected " .. tostring(b) .. " got " .. tostring(a), 2) end
end
local function test(name, f)
    RETAIL = nil
    fresh()
    local ok, e = pcall(f)
    if ok then passed = passed + 1 return end
    failed = failed + 1
    io.write("FAIL " .. name .. ": " .. tostring(e) .. "\n")
    for _, s in ipairs(out) do io.write("   " .. s .. "\n") end
end

local function fill()
    inbox = {
        { subject = "Auction successful: Wool", invoice = "seller", money = 12345 },
        { subject = "Auction won: Silk", invoice = "buyer", items = { 1 } },
        { subject = "Auction cancelled: Linen (20)", items = { 2 } },
        { subject = "Auction expired (Iron)", items = { 3 } },
        { subject = "hello", items = { 4, 5 }, money = 200, letter = true },
        { subject = "cod", items = { 6 }, cod = 100 },
        { subject = "gm", items = { 7 }, gm = true },
        { subject = "Auction successful: Ore", money = 100 },
        { subject = "text only" },
        { subject = "pending", invoice = "seller_temp_invoice" },
    }
end
local function same(n, subject, item)
    for i = 1, n do inbox[i] = { subject = subject, items = { item } } end
end
local function openInbox() InboxFrame:Show() end
local function left()
    local l = {}
    for _, m in ipairs(inbox) do l[#l + 1] = m.subject end
    return table.concat(l, "|")
end
test("two-part name", function()
    eq(ns.me, "Brave Miller")
    eq(ns.Clean("  Perry   Porter "), "Perry Porter")
    eq(ns.Clean("  "), nil)
end)
test("accents survive", function()
    eq(ns.Key("Ærlig ÅS"), "Ærlig Ås")
    eq(ns.Same("brave miller", "Brave Miller"), true)
    eq(ns.Same("", ""), false)
end)
test("name stays after send", function()
    open() write("Perry Porter") send()
    eq(to(), "")
    advance(1)
    eq(to(), "Perry Porter")
end)
test("keep off", function()
    ns.db.keep = false
    open() write("Perry Porter") send() advance(1)
    eq(to(), "")
end)
test("name back on reopen", function()
    open() write("Perry Porter") send() advance(1)
    SendMailFrame:Hide() write("") open()
    eq(to(), "Perry Porter")
end)
test("each character has its own", function()
    open() write("Perry Porter") send() advance(1)
    fresh(PostmannDB)
    ME, ME2 = "Maple", "Hess"
    fire("PLAYER_LOGIN")
    open()
    eq(to(), "")
end)
test("reply is left alone", function()
    ns.db.last[ns.me] = "Perry Porter"
    SendMailFrame:Show() write("Some One") advance(1)
    eq(to(), "Some One")
    SendMailFrame.sendMode = "reply"
    send() advance(1)
    eq(ns.db.last[ns.me], "Perry Porter")
    eq(ns.db.recent[1], "Some One")
end)
test("failed mail is not remembered", function()
    open() write("Typo Name")
    SendMail(to(), "s", "b")
    fire("MAIL_FAILED")
    fire("MAIL_SEND_SUCCESS")
    eq(#ns.db.recent, 0)
end)
test("secret name", function()
    issecretvalue = function(v) return v == "hidden" end
    open() write("hidden") send()
    issecretvalue = nil
    eq(#ns.db.recent, 0)
end)

test("adds all of the clicked item only", function()
    stacks(5, 7) stacks(3, 8, 5) open() click(0, 3) advance(3)
    eq(count(), 5)
    eq(mail[1][2], 3, "clicked first")
    eq(said("added 5 stacks."), true)
    eq(#ns.wants, 0)
end)
test("one stack wording", function()
    stacks(1, 7) open() click(0, 1) advance(3)
    eq(said("added 1 stack."), true)
end)
test("30 stacks over three mails, also with keep off", function()
    ns.db.keep = false
    stacks(30, 7) open() write("Perry Porter") click(0, 1) advance(5)
    eq(count(), 12)
    eq(said("18 left"), true)
    send() advance(5)
    eq(count(), 12)
    eq(to(), "Perry Porter")
    send() advance(5)
    eq(count(), 6)
    eq(#ns.wants, 0)
    send() advance(5)
    eq(count(), 0)
    eq(to(), "")
end)
test("bags empty late after a send", function()
    stacks(15, 7) open() write("A B") click(0, 1) advance(5)
    send(0.3) advance(5)
    eq(count(), 3)
    eq(mail[1][2], 13)
end)
test("bags empty late, nothing left", function()
    stacks(12, 7) open() write("A B") click(0, 1) advance(5)
    local lines = #out
    send(0.3) advance(5)
    eq(count(), 0)
    eq(#out, lines, "quiet")
end)
test("exactly 12", function()
    stacks(12, 7) open() write("A B") click(0, 1) advance(5)
    eq(count(), 12)
    eq(said("added 12 stacks."), true)
    send() advance(5)
    eq(count(), 0)
end)
test("sent to someone else stops the rest", function()
    stacks(30, 7) open() write("A B") click(0, 1) advance(5) send() advance(5)
    write("C D") send() advance(5)
    eq(count(), 0)
    eq(said("someone else"), true)
end)
test("bound and locked are skipped", function()
    stacks(3, 7)
    bags[0][2].isBound = true
    bags[0][3].isLocked = true
    open() click(0, 1) advance(3)
    eq(count(), 1)
end)
test("only bound", function()
    stacks(1, 7)
    bags[0][1].isBound = true
    open() click(0, 1) advance(3)
    eq(count(), 0)
    eq(said("nothing more to add"), true)
end)
test("unmailable items end", function()
    stacks(3, 7)
    conjured = 7
    open() click(0, 1) advance(9)
    eq(count(), 0)
    eq(said("3 stacks could not be mailed"), true)
    eq(#timers, 0)
end)
test("two items in a row", function()
    stacks(3, 7) stacks(4, 8, 3) open() click(0, 1) click(0, 4) advance(5)
    eq(count(), 7)
end)
test("never uses an item when the tab closes", function()
    stacks(8, 7) open() click(0, 1) advance(0.25) SendMailFrame:Hide() advance(5)
    eq(#used, 0)
    eq(#ns.wants, 0)
end)
test("never uses an item when the mailbox closes on the Send tab", function()
    stacks(8, 7) open() click(0, 1) advance(0.25)
    MailFrame._shown = false
    advance(5)
    eq(#used, 0)
    click(0, 8) advance(5)
    eq(#used, 0)
end)
test("combat stops", function()
    stacks(8, 7) open() click(0, 1) advance(0.25)
    COMBAT = true
    advance(5)
    eq(count() < 8, true)
    eq(said("in combat"), true)
end)
test("held item stops", function()
    stacks(8, 7)
    CURSOR = true
    open() click(0, 1) advance(5)
    eq(count(), 0)
    eq(said("holding"), true)
end)
test("other clicks do nothing", function()
    stacks(3, 7) open()
    BTN, CTRL = "LeftButton", true
    HandleModifiedItemClick("[l]", loc(0, 1))
    BTN, SHIFT = "RightButton", true
    HandleModifiedItemClick("[l]", loc(0, 1))
    SHIFT, CTRL = false, false
    HandleModifiedItemClick("[l]", loc(0, 1))
    ALT = true
    HandleModifiedItemClick("[l]")
    HandleModifiedItemClick("[l]", loc(6, 1))
    HandleModifiedItemClick(nil, loc(0, 1))
    ALT = false
    advance(3)
    eq(count(), 0)
    SendMailFrame:Hide()
    click(0, 1) advance(3)
    eq(count(), 0)
    eq(#used, 0)
end)
test("chosen click", function()
    ns.NextClick("item")
    eq(ns.db.clickItem, "ctrl")
    eq(ns.db.clickKind, "alt", "swapped")
    ns.NextClick("item")
    eq(ns.db.clickItem, "ctrlalt")
    eq(ns.ClickFor("never").key, "ctrl")
    stacks(3, 7) open() neverClick(0, 1) advance(3)
    eq(count(), 3)
end)
test("broken clicks are put right", function()
    fresh({ clickItem = "ctrl", clickKind = "ctrl", click = "ctrl" })
    eq(ns.db.clickItem, "alt")
    eq(ns.db.clickKind, "ctrl")
    eq(ns.db.click, nil)
end)
test("category click", function()
    stacks(3, 7) stacks(2, 9, 3) stacks(4, 8, 5) stacks(1, 10, 9)
    open() kindClick(0, 4) advance(3)
    eq(count(), 5)
    eq(mail[1][2], 4, "clicked first")
    eq(said("added 5 stacks."), true)
end)
test("leather goods and leather armor are apart", function()
    stacks(2, 8) stacks(3, 10, 2)
    open() kindClick(0, 1) advance(3)
    eq(count(), 2)
    eq(ns.KindName("4:2"), "Leather (Armor)")
    eq(ns.KindName("99:1"), "99:1")
end)
test("category over several mails", function()
    stacks(10, 7) stacks(10, 9, 10) open() write("A B") kindClick(0, 1) advance(5)
    eq(count(), 12)
    eq(said("8 left"), true)
    send() advance(5)
    eq(count(), 8)
end)
test("an item wanted twice is counted once", function()
    stacks(20, 7) open() write("A B") click(0, 1) advance(5) kindClick(0, 1) advance(5)
    eq(said("the mail is full, 8 stacks left"), true)
end)
test("item without a category", function()
    stacks(2, 55) open() kindClick(0, 1) advance(3)
    eq(count(), 0)
end)
test("never mail", function()
    stacks(3, 7) stacks(2, 9, 3)
    open() neverClick(0, 1)
    eq(ns.db.never[7], "link")
    click(0, 1) advance(3)
    eq(count(), 0)
    eq(said("never-mail list. Ctrl + Alt + right-click takes it off"), true)
    kindClick(0, 4) advance(3)
    eq(count(), 2)
    neverClick(0, 1)
    eq(ns.db.never[7], nil)
end)
test("settings window and the never-mail list", function()
    stacks(1, 7)
    eq(ns.SettingsShown(), false)
    neverClick(0, 1)
    eq(next(ns.db.never), nil, "nothing without a window or a mailbox")
    SlashCmdList.POSTMANN("")
    local w = ns.settingsWindow
    eq(w:IsShown(), true)
    w.tabs.never._s.OnClick()
    eq(w.tabs.never.text:GetText(), "Never mail (0)")
    neverClick(0, 1)
    eq(w.tabs.never.text:GetText(), "Never mail (1)")
    eq(ns.settingsRows[1].text:GetText(), "link")
    -- the other clicks do nothing here
    click(0, 1) kindClick(0, 1) advance(3)
    eq(count(), 0) eq(#used, 0)
    ns.settingsRows[1]._s.OnClick(ns.settingsRows[1], "LeftButton")
    eq(ns.db.never[7], "link")
    ns.settingsRows[1]._s.OnClick(ns.settingsRows[1], "RightButton")
    eq(next(ns.db.never), nil)
    eq(ns.settingsRows[1]:IsShown(), false)
    for i = 1, 30 do ns.db.never[i] = "Item " .. i end
    ns.RefreshSettings()
    eq(w.tabs.never.text:GetText(), "Never mail (30)")
    w.close._s.OnClick()
    eq(ns.SettingsShown(), false)
    SlashCmdList.POSTMANN("settings")
    eq(ns.SettingsShown(), true)
    SlashCmdList.POSTMANN("")
    eq(ns.SettingsShown(), false, "again closes it")
    SlashCmdList.POSTMANN("what")
    eq(said("/pm opens the settings"), true) eq(ns.SettingsShown(), false)
end)
local function leather()
    local g = ns.NewGroup("Stuff")
    ns.KIND_ITEMS = { ["7:5"] = { 7, 9 }, ["7:6"] = { 8 } }
    ns.AddKind(g, "7:5")
    ns.AddToGroup(g, 10, "[Armor piece]")
    return g
end
test("groups and fill", function()
    stacks(3, 7) stacks(2, 9, 3) stacks(4, 8, 5) stacks(2, 10, 9)
    open() write("Perry Porter")
    ns.panel.fill._s.OnClick()
    eq(said("no groups are ticked for Perry Porter"), true)
    leather()
    ns.panel.groups._s.OnClick()
    eq(ns.panel.add.text:GetText(), "Edit groups")
    local row = ns.rowFrames[2]
    eq(row.text:GetText(), "Stuff (3)")
    eq(row.tick:IsShown(), false)
    row._s.OnClick(row, "LeftButton")
    eq(row.tick:IsShown(), true)
    ns.panel.fill._s.OnClick()
    advance(5)
    eq(count(), 7)
end)
test("ticks belong to a name", function()
    local g = leather()
    ns.Tick("Perry Porter", g.id)
    eq(ns.IsTicked("perry porter", g.id), true)
    eq(ns.IsTicked("Maple Hess", g.id), false)
    eq(ns.IsTicked(nil, g.id), false)
    ns.Tick(nil, g.id)
    eq(ns.IsTicked(nil, g.id), true)
    ns.Tick("Perry Porter", g.id)
    eq(ns.db.active["perry porter"], nil)
end)
test("fill without a name uses its own ticks", function()
    stacks(2, 7) open()
    ns.Tick(nil, leather().id)
    ns.Fill() advance(3)
    eq(count(), 2)
end)
test("fill with two groups over several mails", function()
    stacks(10, 7) stacks(10, 8, 10)
    local a, b = ns.NewGroup("A"), ns.NewGroup("B")
    ns.AddToGroup(a, 7) ns.AddToGroup(b, 8, "[Hide]") ns.AddToGroup(b, 7)
    open() write("A B") ns.Tick("A B", a.id) ns.Tick("A B", b.id)
    ns.Fill() advance(5)
    eq(count(), 12)
    eq(said("8 left"), true)
    send() advance(5)
    eq(count(), 8)
end)
test("groups skip the never-mail list", function()
    stacks(3, 7) stacks(2, 9, 3)
    open() neverClick(0, 1)
    ns.Tick(nil, leather().id)
    ns.Fill() advance(3)
    eq(count(), 2)
end)
test("group names, delete and reuse of the number", function()
    local a, b = ns.NewGroup(), ns.NewGroup()
    eq(a.name, "New group") eq(b.name, "New group 2")
    ns.RenameGroup(a, "  Zed ") ns.RenameGroup(b, "   ")
    eq(a.name, "Zed") eq(b.name, "New group 2")
    eq(ns.Groups()[1], b)
    ns.Tick("A B", b.id)
    ns.DeleteGroup(b.id)
    eq(#ns.db.groups, 1)
    local c = ns.NewGroup("C")
    eq(ns.IsTicked("A B", c.id), false)
end)
test("old rules become groups", function()
    fresh({ rules = { ["maple morgan"] = { items = {}, kinds = { ["7:6"] = "Leather" } },
                      ["perry porter"] = { items = { [7] = "Linen" }, kinds = { ["7:6"] = "Leather" } } } })
    eq(ns.db.rules, nil)
    eq(#ns.db.groups, 2)
    local g = ns.Groups()
    eq(g[1].name, "Leather") eq(g[2].name, "perry porter")
    eq(ns.IsTicked("Maple Morgan", g[1].id), true)
    eq(ns.IsTicked("Maple Morgan", g[2].id), false)
    eq(g[1].kinds, nil)
    eq(g[1].items[2318], true, "Light Leather")
    eq(g[1].items[2589], nil, "no cloth")
    eq(ns.GroupSize(g[1]) > 50, true)
    eq(ns.GroupSize(g[2]), ns.GroupSize(g[1]) + 1)
    fresh(PostmannDB)
    eq(#ns.db.groups, 2)
    fresh({ groups = { { id = 3, name = "Cloth", items = {}, kinds = { ["7:5"] = "Cloth", ["4:2"] = "x" } } } })
    eq(ns.db.groups[1].items[2589], true)
    eq(ns.db.groups[1].kinds, nil)
end)
local function ids(text)
    local r, l = ns.ReadItems(text), {}
    for id in pairs(r.items) do l[#l + 1] = id end
    table.sort(l)
    return table.concat(l, ","), r
end
test("import reads many kinds of text", function()
    eq(ids("7, 8, 9"), "7,8,9")
    eq(ids("7\r\n8\n\n9 7"), "7,8,9")
    eq(ids("https://www.wowhead.com/forever/item=7/linen-9 and https://www.wowhead.com/forever/item=8?bonus=10"), "7,8")
    eq(ids("|cffffffff|Hitem:7::::::::9:::|h[Linen 10]|h|r"), "7")
    eq(ids("i:7,i:8::9"), "7,8")
    eq(ids("7;8|9\t10"), "7,8,9,10")
    local l, r = ids("7 555 99999999999")
    eq(l, "7") eq(r.unknown, 2) eq(r.found, 1)
    l, r = ids("")
    eq(l, "") eq(r.found, 0)
    eq(ids(nil), "")
end)
test("export and back", function()
    local g = leather()
    ns.AddToGroup(g, 8, "[Hide]")
    eq(ns.ExportGroup(g), "# Stuff\n7, 8, 9, 10")
    local r = ns.ReadItems(ns.ExportGroup(g))
    eq(r.name, "Stuff") eq(r.found, 4)
    local n = ns.NewGroup(r.name)
    eq(n.name, "Stuff 2")
    eq(ns.ImportInto(n, r), 4)
    eq(ns.ImportInto(n, r), 0)
    eq(ns.ExportGroup(n):gsub("Stuff 2", "Stuff"), ns.ExportGroup(g))
    ns.RenameGroup(g, "Item 7 and 9")
    ns.RemoveFromGroup(g, 7) ns.RemoveFromGroup(g, 9)
    eq(ids(ns.ExportGroup(g)), "8,10", "numbers in the name are no items")
end)
test("category adds the list and the bags", function()
    local g = ns.NewGroup("C")
    ns.KIND_ITEMS = { ["7:5"] = { 7 } }
    stacks(1, 9) stacks(1, 8, 1)
    eq(ns.AddKind(g, "7:5"), 2)
    eq(g.items[9], true) eq(g.items[8], nil)
    eq(ns.AddKind(g, "7:5"), 0)
    eq(ns.AddKind(g, "4:2"), 0)
end)
test("move and copy between groups", function()
    local a, b = ns.NewGroup("A"), ns.NewGroup("B")
    ns.AddToGroup(a, 7, "[Linen]") ns.AddToGroup(a, 8)
    eq(ns.MoveItem(a, b, 7), true)
    eq(a.items[7], nil) eq(b.items[7], "Linen")
    eq(ns.MoveItem(a, b, 8, true), true)
    eq(a.items[8], true) eq(b.items[8], true)
    eq(ns.MoveItem(a, a, 8), false)
    eq(ns.MoveItem(a, b, 55), false)
    eq(a.items[8], true)
end)
test("drag in the window", function()
    local a, b = ns.NewGroup("A"), ns.NewGroup("B")
    ns.AddToGroup(a, 7) ns.AddToGroup(a, 8)
    ns.ToggleGroups()
    local function press(row)
        MX, DOWN = 0, true
        row._s.OnMouseDown(row, "LeftButton")
    end
    local function move(x)
        MX = x
        ns.ghost._s.OnUpdate(ns.ghost)
    end
    local function release()
        DOWN = false
        ns.ghost._s.OnUpdate(ns.ghost)
    end
    local row, target = ns.itemRows[2], ns.groupRows[2]
    eq(row.line.item, 7)
    -- a click without moving is no drag
    target.mouse = true
    press(row) move(3)
    eq(ns.ghost.text:IsShown(), false)
    release()
    eq(a.items[7], "Linen")
    press(row) move(40)
    eq(ns.ghost.text:GetText(), "Move to B: Linen")
    release()
    eq(ns.ghost:IsShown(), false)
    eq(a.items[7], nil) eq(b.items[7], "Linen")
    eq(said("Linen moved to B."), true)
    -- Ctrl held from the start, or pressed on the way
    row = ns.itemRows[1]
    CTRL = true
    press(row) move(40)
    eq(ns.ghost.text:GetText(), "Copy to B: Hide")
    release()
    CTRL = false
    eq(a.items[8], "Hide") eq(b.items[8], "Hide")
    eq(said("Hide copied to B."), true)
    press(row) move(40)
    SHIFT = true
    move(41)
    release()
    SHIFT = false
    eq(said("Hide is already in B."), true)
    eq(a.items[8], "Hide")
    -- over its own group, or outside
    target.mouse = false
    ns.groupRows[1].mouse = true
    press(row) move(40)
    eq(ns.ghost.text:GetText(), "Hide")
    release()
    ns.groupRows[1].mouse = false
    press(row) move(40) release()
    eq(a.items[8], "Hide")
    -- the window closes in the middle of it
    target.mouse = true
    press(row) move(40)
    ns.groupsWindow.close._s.OnClick()
    eq(ns.ghost:IsShown(), false)
    release()
    eq(a.items[8], "Hide")
    -- not while an item from the bags is held, and not with the right button
    ns.ToggleGroups()
    HELD = 9
    press(ns.itemRows[1])
    eq(ns.ghost:IsShown(), false)
    HELD = nil
    ns.itemRows[1]._s.OnMouseDown(ns.itemRows[1], "RightButton")
    eq(ns.ghost:IsShown(), false)
    MX, DOWN = nil, nil
end)
test("drop from the bags", function()
    local a, b = ns.NewGroup("A"), ns.NewGroup("B")
    ns.ToggleGroups()
    local w = ns.groupsWindow
    eq(w.title:GetText(), "Postmann groups")
    HELD = 7
    ns.groupEvents._s.OnEvent(nil, "CURSOR_CHANGED")
    eq(w.title:GetText(), "Put the item back in your bags")
    ns.groupRows[2]._s.OnReceiveDrag(ns.groupRows[2])
    eq(b.items[7], "Held 7") eq(a.items[7], nil)
    eq(said("[Held 7] added to B"), true)
    -- on the list: the chosen group
    w.items._s.OnReceiveDrag(w.items)
    eq(a.items[7] ~= nil, true)
    w.items._s.OnMouseUp(w.items)
    eq(said("already in A"), true)
    -- a click with an item in the hand adds too, and does not choose
    HELD = 9
    ns.groupRows[2]._s.OnClick(ns.groupRows[2], "LeftButton")
    eq(b.items[9] ~= nil, true)
    eq(w.name:GetText(), "A")
    -- a click on a line does not take it out
    ns.itemRows[1]._s.OnClick(ns.itemRows[1], "RightButton")
    eq(a.items[7] ~= nil, true)
    HELD = nil
    ns.groupEvents._s.OnEvent(nil, "CURSOR_CHANGED")
    eq(w.title:GetText(), "Postmann groups")
    w._s.OnMouseUp(w)
    ns.groupRows[2]._s.OnClick(ns.groupRows[2], "LeftButton")
    eq(w.name:GetText(), "B")
end)
test("bag counts", function()
    stacks(3, 7) stacks(2, 9, 3) stacks(4, 8, 5)
    bags[0][1].isBound = true
    bags[0][4].isLocked = true
    ns.db.never[8] = "x"
    local f = ns.BagItems()
    eq(f[7].stacks, 2) eq(f[7].total, 40) eq(f[9].stacks, 1) eq(f[8], nil)
    local a, b = ns.NewGroup("A"), ns.NewGroup("B")
    ns.AddToGroup(a, 7) ns.AddToGroup(b, 7) ns.AddToGroup(b, 9)
    eq(ns.GroupStacks(b, f), 3)
    eq(ns.NameStacks("X Y", f), 0)
    ns.Tick("X Y", a.id) ns.Tick("X Y", b.id)
    eq(ns.NameStacks("x y", f), 3, "each stack once")
    eq(table.concat(ns.AlsoIn(7, a), ","), "B")
    eq(#ns.AlsoIn(9, b), 0)
end)
test("counts in the panel", function()
    stacks(3, 7)
    local a = ns.NewGroup("A")
    ns.AddToGroup(a, 7)
    ns.ToggleFavorite("Perry Porter")
    ns.Tick("Perry Porter", a.id)
    open()
    eq(ns.rowFrames[2].count:GetText(), 3)
    eq(ns.rowFrames[1].count:GetText(), "")
    write("Perry Porter")
    ns.panel.groups._s.OnClick()
    eq(ns.rowFrames[2].count:GetText(), 3)
    ns.Fill() advance(3)
    ns.groupEvents._s.OnEvent(nil, "MAIL_SEND_INFO_UPDATE")
    advance(1)
    eq(ns.rowFrames[2].count:GetText(), "", "in the mail now")
end)
test("undo", function()
    local g = ns.Change("new", function() return ns.NewGroup("A") end)
    ns.Tick("X Y", g.id)
    eq(ns.Change("nothing", function() return false end), false)
    ns.Change("add", function() return ns.AddToGroup(g, 7) end)
    eq(ns.Change("add", function() return ns.AddToGroup(g, 7) end), false)
    ns.Change("delete", function() ns.DeleteGroup(g.id) return true end)
    eq(#ns.db.groups, 0) eq(ns.db.active["x y"], nil)
    eq(ns.Undo(), "delete")
    eq(ns.db.groups[1].items[7], true) eq(ns.IsTicked("X Y", g.id), true)
    eq(ns.Undo(), "add")
    eq(ns.db.groups[1].items[7], nil)
    eq(ns.Undo(), "new")
    eq(#ns.db.groups, 0)
    eq(ns.Undo(), nil) eq(ns.CanUndo(), nil)
    for i = 1, 30 do ns.Change("n" .. i, function() return ns.NewGroup("N") end) end
    local n = 0
    while ns.Undo() do n = n + 1 end
    eq(n, 20)
end)
test("undo keeps later names and ticks", function()
    local a = ns.NewGroup("A")
    ns.Change("add", function() return ns.AddToGroup(a, 7) end)
    ns.RenameGroup(a, "Better")
    ns.Tick("X Y", a.id)
    local b = ns.Change("new", function() return ns.NewGroup("B") end)
    ns.Tick("X Y", b.id)
    ns.Undo() ns.Undo()
    eq(#ns.db.groups, 1)
    eq(ns.db.groups[1].name, "Better") eq(ns.db.groups[1].items[7], nil)
    eq(ns.IsTicked("X Y", a.id), true) eq(ns.IsTicked("X Y", b.id), false)
end)
test("damaged groups are repaired", function()
    fresh({ groups = { "x", { id = 1, name = "A", items = { [7] = "Linen", ["8"] = 1, bad = true, [-1] = true, [1.5] = true } },
                       { id = 1, name = "  ", items = 5 }, { name = 7 }, k = { id = "9", name = "K", items = {} } },
            active = { ["x y"] = { [1] = true, [44] = true }, [3] = {}, bad = 1 },
            rules = { ["o k"] = { items = { [7] = "L" } } } })
    local ids, names = {}, {}
    for _, g in ipairs(ns.Groups()) do
        eq(ids[g.id], nil, "own number")
        ids[g.id] = true
        names[#names + 1] = g.name
        eq(type(g.items), "table")
    end
    eq(table.concat(names, "|"), "A|Group|Group|K|o k")
    local a = ns.Groups()[1]
    eq(a.items[7], "Linen") eq(a.items[8], true) eq(ns.GroupSize(a), 2)
    eq(ns.db.active[3], nil) eq(ns.db.active.bad, nil)
    open() ns.ToggleGroups()
end)
local function pressRow(row) MX, DOWN = 0, true row._s.OnMouseDown(row, "LeftButton") end
local function releaseRow() DOWN = false ns.ghost._s.OnUpdate(ns.ghost) end
local function pick(i) pressRow(ns.itemRows[i]) releaseRow() end
test("select several, move, remove and undo", function()
    local a, b = ns.NewGroup("A"), ns.NewGroup("B")
    for _, id in ipairs({ 7, 8, 9, 10 }) do ns.AddToGroup(a, id, "[i" .. id .. "]") end
    ns.ToggleGroups()
    local w = ns.groupsWindow
    -- Hide(8), Linen(7), i10, i9 in order
    eq(ns.itemRows[1].line.item, 8) eq(ns.itemRows[2].line.item, 7)
    pick(1)
    SHIFT = true pick(3) SHIFT = false
    CTRL = true pick(2) CTRL = false
    -- 8 and the third are selected
    ns.groupRows[2].mouse = true
    pressRow(ns.itemRows[3])
    MX = 50
    ns.ghost._s.OnUpdate(ns.ghost)
    eq(ns.ghost.text:GetText(), "Move to B: 2 items")
    releaseRow()
    eq(ns.GroupSize(a), 2) eq(ns.GroupSize(b), 2) eq(a.items[7] ~= nil, true)
    w.undo._s.OnClick()
    eq(ns.GroupSize(ns.Groups()[1]), 4) eq(ns.GroupSize(ns.Groups()[2]), 0)
    eq(said("undid moving"), true)
    -- remove a selection, or only the one clicked
    pick(1)
    CTRL = true pick(2) CTRL = false
    ns.itemRows[4]._s.OnClick(ns.itemRows[4], "RightButton")
    eq(ns.GroupSize(ns.Groups()[1]), 3)
    pick(1)
    CTRL = true pick(2) CTRL = false
    ns.itemRows[2]._s.OnClick(ns.itemRows[2], "RightButton")
    eq(ns.GroupSize(ns.Groups()[1]), 1)
    w.undo._s.OnClick() w.undo._s.OnClick()
    eq(ns.GroupSize(ns.Groups()[1]), 4)
    MX, DOWN = nil, nil
end)
test("search", function()
    local a = ns.NewGroup("A")
    for _, id in ipairs({ 7, 8, 9 }) do ns.AddToGroup(a, id, "[Thing " .. id .. "]") end
    ns.ToggleGroups()
    local w = ns.groupsWindow
    w.search._text = "LIN"
    w.search._s.OnTextChanged(w.search, true)
    eq(ns.itemRows[1].line.item, 7) eq(ns.itemRows[2]:IsShown(), false)
    w.search._text = "9"
    w.search._s.OnTextChanged(w.search, true)
    eq(ns.itemRows[1].line.item, 9)
    w.search._text = "(%["
    w.search._s.OnTextChanged(w.search, true)
    eq(ns.itemRows[1]:IsShown(), false)
    eq(w.help:GetText(), "Nothing found in this group.")
    ns.groupRows[1]._s.OnClick(ns.groupRows[1])
    eq(w.search:GetText(), "")
    eq(ns.itemRows[3]:IsShown(), true)
end)
test("undo a delete from the window", function()
    ns.ToggleGroups()
    local w = ns.groupsWindow
    eq(w.undo:IsShown(), true) eq(w.undo.off, true)
    w.undo._s.OnClick()
    eq(said("there is nothing to undo"), true)
    w.new._s.OnClick()
    eq(w.undo.off, false)
    w.delete._s.OnClick() w.delete._s.OnClick()
    eq(#ns.db.groups, 0)
    w.undo._s.OnClick()
    eq(#ns.db.groups, 1)
    eq(w.name:GetText(), "New group")
end)
local function tree()
    local lw = ns.NewGroup("Leatherworking")
    local a, b = ns.NewGroup("Leather", lw), ns.NewGroup("Crafted", lw)
    ns.AddToGroup(a, 8) ns.AddToGroup(b, 10) ns.AddToGroup(b, 8)
    return lw, a, b
end
local function names(list)
    local t = {}
    for _, g in ipairs(list) do t[#t + 1] = (g.parent and "-" or "") .. g.name end
    return table.concat(t, "|")
end
test("subgroups: order, folding, sizes", function()
    local lw, a, b = tree()
    ns.NewGroup("Alchemy") ns.NewGroup("Zed")
    eq(names(ns.Groups()), "Alchemy|Leatherworking|-Crafted|-Leather|Zed")
    eq(ns.GroupPath(a), "Leatherworking > Leather") eq(ns.GroupPath(lw), "Leatherworking")
    eq(ns.TreeSize(lw), 2, "each item once") eq(ns.GroupSize(lw), 0) eq(ns.TreeSize(b), 2)
    eq(table.concat(ns.AlsoIn(8, a), ","), "Leatherworking > Crafted")
    ns.Fold(lw)
    eq(names(ns.VisibleGroups()), "Alchemy|Leatherworking|Zed")
    -- beside a subgroup, not under it; and it opens the group
    local c = ns.NewGroup("Crafted", a)
    eq(c.parent, lw.id) eq(c.name, "Crafted 2") eq(lw.folded, nil)
    -- the same name is fine in another place
    eq(ns.NewGroup("Crafted").name, "Crafted")
    eq(ns.NewGroup(nil, lw).name, "New subgroup")
end)
test("subgroups: ticks", function()
    local lw, a, b = tree()
    eq(ns.TickState("X Y", lw), "none")
    ns.Tick("X Y", a.id)
    eq(ns.TickState("X Y", lw), "some") eq(ns.IsTicked("X Y", b.id), false)
    ns.Tick("X Y", lw.id)
    eq(ns.TickState("X Y", lw), "all") eq(ns.IsTicked("X Y", b.id), true)
    ns.Tick("X Y", b.id)
    eq(ns.TickState("X Y", lw), "some")
    ns.Tick("X Y", b.id)
    eq(ns.TickState("X Y", lw), "all")
    -- a new subgroup of a whole group is ticked, for that name only
    local c = ns.NewGroup("Scales", lw)
    eq(ns.IsTicked("X Y", c.id), true) eq(ns.IsTicked("Other One", c.id), false)
    ns.Tick("X Y", lw.id)
    eq(ns.db.active["x y"], nil)
    -- a new one under a partly ticked group is not
    ns.Tick("X Y", a.id)
    eq(ns.IsTicked("X Y", ns.NewGroup("More", lw).id), false)
    -- own items count as well
    ns.Tick("X Y", lw.id)
    ns.AddToGroup(lw, 7)
    eq(ns.TickState("X Y", lw), "all")
    ns.Tick("X Y", 99)
end)
test("subgroups: fill and counts", function()
    stacks(2, 8) stacks(3, 10, 2) stacks(4, 7, 5)
    local lw, a, b = tree()
    local f = ns.BagItems()
    eq(ns.GroupStacks(lw, f), 5, "each stack once") eq(ns.GroupStacks(a, f), 2)
    open() write("X Y")
    ns.Tick("X Y", lw.id)
    eq(ns.NameStacks("X Y", f), 5)
    ns.Fill() advance(3)
    eq(count(), 5)
end)
test("subgroups: move in and out", function()
    local lw, a = tree()
    local c = ns.NewGroup("Cloth")
    local d = ns.NewGroup("Leather", c)
    eq(ns.PutUnder(lw, lw), false)
    local ok, why = ns.PutUnder(lw, c)
    eq(ok, false) eq(why ~= nil, true)
    eq(ns.PutUnder(a, lw), false, "already there")
    eq(ns.PutUnder(a, d), true, "beside the subgroup")
    eq(a.parent, c.id) eq(a.name, "Leather 2")
    eq(ns.PutUnder(a, nil), true)
    eq(a.parent, nil)
    eq(ns.PutUnder(a, nil), false)
    ns.Tick("X Y", a.id)
    ns.PutUnder(a, lw)
    eq(ns.IsTicked("X Y", a.id), true) eq(ns.TickState("X Y", lw), "some", "nothing new is ticked by a move")
end)
test("subgroups: delete and undo", function()
    local lw, a = tree()
    ns.Tick("X Y", a.id)
    eq(ns.Change("delete", function() return ns.DeleteGroup(lw.id) end), 3)
    eq(#ns.db.groups, 0) eq(next(ns.db.active), nil)
    ns.Undo()
    eq(names(ns.Groups()), "Leatherworking|-Crafted|-Leather")
    eq(ns.IsTicked("X Y", a.id), true)
end)
test("subgroups: export and import", function()
    local lw = tree()
    ns.AddToGroup(lw, 7)
    local text = ns.ExportGroup(lw)
    eq(text, "# Leatherworking\n7\n## Crafted\n8, 10\n## Leather\n8")
    local r = ns.ReadItems(text)
    eq(r.name, "Leatherworking") eq(r.found, 4) eq(#r.subs, 2) eq(r.items[10], nil)
    local n = ns.NewGroup(r.name)
    ns.ImportInto(n, r)
    eq(ns.ExportGroup(n), (text:gsub("Leatherworking", "Leatherworking 2")))
    -- again: into the same subgroups, nothing new
    eq(ns.ImportInto(n, r), 0) eq(#ns.Subgroups(n), 2)
    -- into a subgroup everything goes together
    local s = ns.Subgroups(n)[2]
    ns.ImportInto(s, r)
    eq(ns.GroupSize(s), 3) eq(#ns.Subgroups(n), 2)
    -- subgroups without a name or a first group, and links in one of them
    r = ns.ReadItems("##\r\nhttps://x/item=7/linen-9\r\n ## B 10\r\n8 555")
    eq(#r.subs, 2) eq(r.subs[1].name, "Subgroup") eq(r.subs[1].items[7], true) eq(r.subs[1].items[9], nil)
    eq(r.subs[2].name, "B 10") eq(r.subs[2].items[10], nil) eq(r.found, 2) eq(r.unknown, 1)
end)
test("subgroups: damaged data", function()
    fresh({ groups = { { id = 1, name = "A", items = {}, parent = 1 }, { id = 2, name = "B", items = {}, parent = 77 },
                       { id = 3, name = "C", items = {}, parent = "4", folded = "x" }, { id = 4, name = "D", items = {}, folded = true },
                       { id = 5, name = "E", items = {}, parent = 3 }, { id = 6, name = "F", items = {}, parent = {} } } })
    eq(names(ns.Groups()), "A|B|D|-C|E|F")
    eq(ns.Group(4).folded, true) eq(ns.Group(3).folded, nil)
end)
test("subgroups in the window", function()
    ns.ToggleGroups()
    local w = ns.groupsWindow
    eq(w.newSub:IsShown(), false)
    w.new._s.OnClick()
    w.newSub._s.OnClick()
    local g, s = ns.Groups()[1], ns.Groups()[2]
    eq(s.parent, g.id) eq(w.name:GetText(), "New subgroup")
    -- from a subgroup the next one is beside it
    w.newSub._s.OnClick()
    eq(#ns.Subgroups(g), 2)
    -- fold: the chosen subgroup is hidden, so its group is chosen
    local row = ns.groupRows[1]
    eq(row.fold:IsShown(), true) eq(ns.groupRows[2].fold:IsShown(), false)
    row.fold._s.OnClick()
    eq(ns.groupRows[2]:IsShown(), false) eq(w.name:GetText(), g.name)
    row.fold._s.OnClick()
    -- right-click takes it out, only for subgroups
    ns.groupRows[2]._s.OnClick(ns.groupRows[2], "RightButton")
    eq(s.parent, nil)
    eq(said("on its own now"), true)
    w.undo._s.OnClick()
    eq(#ns.Subgroups(ns.Group(g.id)), 2)
    -- delete takes them all
    ns.groupRows[1]._s.OnClick(ns.groupRows[1], "LeftButton")
    w.delete._s.OnClick() w.delete._s.OnClick()
    eq(#ns.db.groups, 0)
    eq(said("and 2 subgroups deleted"), true)
    w.undo._s.OnClick()
    eq(#ns.db.groups, 3)
end)
test("dragging groups", function()
    local lw, a = tree()
    local c = ns.NewGroup("Cloth")
    ns.ToggleGroups()
    -- Cloth, Leatherworking, Crafted, Leather
    local rows = ns.groupRows
    local function dragRow(i, over, text)
        MX, DOWN = 0, true
        rows[i]._s.OnMouseDown(rows[i], "LeftButton")
        if over then over.mouse = true end
        MX = 60
        ns.ghost._s.OnUpdate(ns.ghost)
        eq(ns.ghost.text:GetText(), text)
        DOWN = false
        ns.ghost._s.OnUpdate(ns.ghost)
        if over then over.mouse = false end
        MX, DOWN = nil, nil
    end
    dragRow(1, rows[4], "Put under Leatherworking: Cloth")
    eq(c.parent, lw.id)
    eq(names(ns.Groups()), "Leatherworking|-Cloth|-Crafted|-Leather")
    dragRow(2, rows[3], "Cloth")
    eq(c.parent, lw.id, "same place")
    dragRow(2, ns.groupList, "Out on its own: Cloth")
    eq(c.parent, nil)
    dragRow(2, rows[1], "Put under Cloth: Leatherworking")
    eq(lw.parent, nil)
    eq(said("has subgroups of its own"), true)
    dragRow(1, nil, "Cloth")
    eq(c.parent, nil)
    -- items can be dropped on a subgroup
    ns.AddToGroup(c, 7)
    rows[1]._s.OnClick(rows[1], "LeftButton")
    MX, DOWN = 0, true
    ns.itemRows[1]._s.OnMouseDown(ns.itemRows[1], "LeftButton")
    rows[4].mouse = true
    MX = 60
    ns.ghost._s.OnUpdate(ns.ghost)
    eq(ns.ghost.text:GetText(), "Move to Leatherworking > Leather: Linen")
    DOWN = false
    ns.ghost._s.OnUpdate(ns.ghost)
    rows[4].mouse = false
    MX, DOWN = nil, nil
    eq(a.items[7], "Linen")
end)
test("subgroups in the panel", function()
    local lw, a, b = tree()
    open() write("X Y")
    ns.panel.groups._s.OnClick()
    local rows = ns.rowFrames
    eq(rows[2].text:GetText(), "Leatherworking (2)") eq(rows[2].fold:IsShown(), true)
    eq(rows[3].text:GetText(), "Crafted (2)") eq(rows[3].fold:IsShown(), false)
    local alpha
    rows[2].tick.SetAlpha = function(_, v) alpha = v end
    rows[3]._s.OnClick(rows[3], "LeftButton")
    eq(rows[2].tick:IsShown(), true) eq(alpha, 0.35) eq(rows[4].tick:IsShown(), false)
    rows[2]._s.OnClick(rows[2], "LeftButton")
    eq(alpha, 1) eq(rows[4].tick:IsShown(), true)
    rows[2].fold._s.OnClick()
    eq(rows[3]:IsShown(), false)
    eq(rows[2].fold.art:IsShown(), true) eq(rows[2].fold.across:IsShown(), false)
    ns.db.skin = "modern"
    ns.ApplySkin()
    eq(rows[2].fold.art:IsShown(), false) eq(rows[2].fold.across:IsShown(), true)
    eq(rows[2].fold.down:IsShown(), true, "a plus when folded")
    rows[2].fold._s.OnClick()
    eq(rows[2].fold.down:IsShown(), false, "a minus when open")
    rows[2]._s.OnClick(rows[2], "LeftButton")
    eq(ns.IsTicked("X Y", a.id), false) eq(ns.IsTicked("X Y", b.id), false)
end)
test("names and their groups in the settings", function()
    local lw, a, b = tree()
    local c = ns.NewGroup("Cloth")
    ns.AddToGroup(c, 7)
    stacks(3, 7)
    ns.ToggleFavorite("Perry Porter")
    ns.db.chars["Maple Hess"] = { class = "MAGE", faction = "Alliance" }
    ns.Tick("Old Friend", c.id)
    ns.Tick("Perry Porter", lw.id)
    SlashCmdList.POSTMANN("")
    local rows = ns.settingsRows
    local function texts()
        local t = {}
        for _, r in ipairs(rows) do
            if r:IsShown() then t[#t + 1] = r.text:GetText() .. ":" .. tostring(r.count:GetText()) end
        end
        return table.concat(t, "|")
    end
    eq(texts(), "Favorites:|Perry Porter:2|My characters:|Maple Hess:|Others with groups:|old friend:1|Other:|When the To field is empty:")
    -- headers do nothing
    rows[1]._s.OnClick(rows[1], "LeftButton")
    eq(rows[1].text:GetText(), "Favorites")
    rows[4]._s.OnClick(rows[4], "LeftButton")
    eq(texts(), "< All names:|Maple Hess:|Cloth (1):3|Leatherworking (2):|Crafted (2):|Leather (1):")
    eq(rows[3].box:IsShown(), true) eq(rows[1].box:IsShown(), false)
    rows[3]._s.OnClick(rows[3], "LeftButton")
    rows[6]._s.OnClick(rows[6], "LeftButton")
    eq(ns.IsTicked("Maple Hess", c.id), true) eq(ns.IsTicked("Maple Hess", a.id), true) eq(ns.IsTicked("Maple Hess", b.id), false)
    eq(rows[3].tick:IsShown(), true)
    rows[4].fold._s.OnClick()
    eq(rows[5]:IsShown(), false)
    rows[1]._s.OnClick(rows[1], "LeftButton")
    eq(rows[4].count:GetText(), 2)
    -- no name
    rows[8]._s.OnClick(rows[8], "LeftButton")
    rows[3]._s.OnClick(rows[3], "LeftButton")
    eq(ns.IsTicked(nil, c.id), true)
    -- a name that is in no list
    rows[1]._s.OnClick(rows[1], "LeftButton")
    rows[6]._s.OnClick(rows[6], "LeftButton")
    rows[3]._s.OnClick(rows[3], "LeftButton")
    eq(ns.db.active["old friend"], nil)
    -- opens at the names again
    SlashCmdList.POSTMANN("") SlashCmdList.POSTMANN("")
    eq(rows[1].text:GetText(), "Favorites")
    ns.db.skin = "modern"
    ns.ApplySkin()
end)
test("the panel and the settings follow each other", function()
    local c = ns.NewGroup("Cloth")
    ns.AddToGroup(c, 7)
    ns.ToggleFavorite("Perry Porter")
    open() write("Perry Porter")
    ns.panel.groups._s.OnClick()
    ns.ToggleSettings()
    ns.settingsRows[2]._s.OnClick(ns.settingsRows[2], "LeftButton")
    ns.settingsRows[3]._s.OnClick(ns.settingsRows[3], "LeftButton")
    eq(ns.rowFrames[2].tick:IsShown(), true)
    ns.rowFrames[2]._s.OnClick(ns.rowFrames[2], "LeftButton")
    eq(ns.settingsRows[3].tick:IsShown(), false)
    ns.ToggleGroups()
    ns.groupsWindow.new._s.OnClick()
    eq(ns.settingsRows[4].text:GetText(), "New group (0)")
end)
local function box(i) return ns.mailBoxes[i] end
local function tickBox(i) box(i)._s.OnClick(box(i)) end
test("tick mail and open it", function()
    fill()
    openInbox()
    eq(box(1):IsShown(), true) eq(box(1).check:IsShown(), false)
    tickBox(1) tickBox(5)
    eq(box(1).check:IsShown(), true) eq(box(5).check:IsShown(), true) eq(box(2).check:IsShown(), false)
    eq(ns.InboxLine(), "|cffffffff10|r mails    Gold: |cffffffff1g 26s 45c|r")
    local all, open, back = ns.TickedCounts()
    eq(all, 2) eq(open, 2) eq(back, 1)
    ns.InboxTicked("open") advance(20)
    eq(left(), "Auction won: Silk|Auction cancelled: Linen (20)|Auction expired (Iron)|hello|cod|gm|Auction successful: Ore|text only|pending")
    eq(inbox[4].money, 0) eq(#inbox[4].items, 0)
    eq(inbox[1].items[1], 1, "not ticked, not opened")
    eq(#ns.TickedMails(), 0, "done, so unticked")
    assert(said("Open ticked: 2 mails opened, 1g 25s 45c."))
end)
test("a ticked mail keeps its tick when the list moves", function()
    fill()
    openInbox()
    tickBox(3)
    ns.InboxStart("sold") advance(20)
    eq(inbox[2].subject, "Auction cancelled: Linen (20)")
    eq(ns.TickedMails()[1], 2)
    -- two alike mails: only the one ticked
    inbox = { { subject = "same", items = { 1 } }, { subject = "same", items = { 1 }, days = 20 } }
    ns.UntickAll()
    tickBox(2)
    eq(ns.MailTicked(1), false) eq(ns.MailTicked(2), true)
    advance(3600)
    eq(ns.MailTicked(2), true, "an hour later")
end)
test("return ticked mail", function()
    inbox = {
        { subject = "Auction successful: Wool", invoice = "seller", money = 5 },
        { subject = "gift", from = "Perry Porter", items = { 4 } },
        { subject = "back to you", from = "Maple Hess", items = { 3 }, returned = true },
        { subject = "letter", from = "Maple Hess", letter = true },
    }
    openInbox()
    for i = 1, 4 do tickBox(i) end
    local all, _, back = ns.TickedCounts()
    eq(all, 4) eq(back, 2)
    ns.InboxTicked("return") advance(10)
    eq(table.concat(sentBack, "|"), "gift|letter")
    eq(left(), "Auction successful: Wool|back to you")
    eq(#ns.TickedMails(), 2, "the ones that could not go back stay ticked")
    assert(said("Return ticked: 2 mails returned. 2 could not be returned, only mail from players can."))
    ns.UntickAll()
    ns.InboxTicked("return")
    assert(said("no mail is ticked."))
end)
test("shift-click ticks the page, the setting hides the boxes", function()
    fill()
    openInbox()
    SHIFT = true
    tickBox(2)
    SHIFT = false
    eq(#ns.TickedMails(), 7)
    _G.MailItem7Button:Hide()
    ns.RedrawInbox()
    eq(box(7):IsShown(), false)
    ns.inboxArrow._s.OnClick()
    local rows = ns.inboxMenu.rows
    eq(rows[6].text:GetText(), "Open ticked") eq(rows[6].count:GetText(), 5)
    eq(rows[7].count:GetText(), 5) eq(rows[8].count:GetText(), 7)
    rows[8]._s.OnClick()
    eq(#ns.TickedMails(), 0)
    tickBox(1)
    ns.ToggleSettings()
    ns.settingsWindow.ticks._s.OnClick()
    eq(ns.db.inboxTicks, false)
    eq(box(1):IsShown(), false) eq(#ns.TickedMails(), 0)
    ns.inboxArrow._s.OnClick()
    eq(ns.inboxMenu.rows[6]:IsShown(), false)
end)
test("ticks are forgotten when the mailbox closes", function()
    fill()
    openInbox()
    tickBox(1)
    ns.inboxEvents._s.OnEvent(nil, "MAIL_CLOSED")
    eq(#ns.TickedMails(), 0)
end)
test("gold in the inbox", function()
    fill()
    openInbox()
    local g = ns.inboxGold
    eq(g:IsShown(), true)
    eq(ns.MailGold(), 12345 + 200 + 100)
    eq(g.text:GetText(), "|cffffffff10|r mails    Gold: |cffffffff1g 26s 45c|r")
    ns.InboxStart("sold") advance(10)
    g._s.OnEvent(g, "MAIL_INBOX_UPDATE")
    advance(0.1)
    eq(g.text:GetText(), "|cffffffff8|r mails    Gold: |cffffffff2s|r    Refresh |cffffffff0:15|r")
    LATER = 30
    GetMoneyString = function(v) return "<" .. v .. ">" end
    InboxTooMuchMail = obj()
    g._s.OnEvent(g, "MAIL_INBOX_UPDATE")
    advance(0.1)
    eq(g.text:GetText(), "|cffffffff38|r mails, |cffffffff8|r shown, |cffffffff30|r waiting    Gold: |cffffffff<200>|r    Refresh |cffffffff0:15|r")
    GetMoneyString, InboxTooMuchMail, LATER = nil, nil, 0
    inbox = { { subject = "a" } }
    g._s.OnEvent(g, "MAIL_INBOX_UPDATE")
    advance(0.1)
    eq(g.text:GetText(), "|cffffffff1|r mail    Refresh |cffffffff0:15|r")
    InboxFrame:Hide()
    eq(g:IsShown(), false)
end)
test("the refresh countdown on the mail picture", function()
    CheckInbox = function() end
    fill()
    MailFramePortrait = obj()
    openInbox()
    local g, f = ns.inboxGold, ns.refreshPortrait
    eq(f ~= nil, true)
    g._s.OnEvent(g, "MAIL_INBOX_UPDATE")
    advance(3.1) g._s.OnUpdate(g, 1)
    eq(f.tens:GetText() .. f.ones:GetText(), "12")
    eq(g.text:GetText():match("Refresh"), nil, "not in the line")
    advance(12) g._s.OnUpdate(g, 1)
    eq(f.tens:GetText() .. f.ones:GetText(), "15", "asked again at zero, so a new round")
    InboxFrame:Hide()
    eq(f:IsShown(), false)
    MailFramePortrait, CheckInbox = nil, nil
end)
test("the inbox refresh countdown", function()
    local asked = 0
    CheckInbox = function() asked = asked + 1 end
    fill()
    LATER = 30
    openInbox()
    local g = ns.inboxGold
    eq(ns.RefreshLeft(clock), nil, "unknown before the first list")
    g._s.OnEvent(g, "MAIL_INBOX_UPDATE")
    advance(0.1)
    advance(2.9) g._s.OnUpdate(g, 1)
    eq(g.text:GetText():match("Refresh (.*)$"), "|cffffffff0:12|r", "in the line without a picture")
    -- taking mail makes both numbers smaller: not a fetch
    table.remove(inbox, 1) LATER = 30
    g._s.OnEvent(g, "MAIL_INBOX_UPDATE")
    eq(math.ceil(ns.RefreshLeft(clock)), 12)
    -- busy opening mail: wait
    OpenAllMail.on = false
    advance(20) g._s.OnUpdate(g, 1)
    eq(asked, 0) eq(ns.RefreshLeft(clock), 0)
    OpenAllMail.on = true
    g._s.OnUpdate(g, 1)
    eq(asked, 1) eq(ns.RefreshLeft(clock), 15)
    -- the new list: more mail shown
    advance(1)
    inbox[#inbox + 1] = { subject = "new" } LATER = 29
    g._s.OnEvent(g, "MAIL_INBOX_UPDATE")
    eq(ns.RefreshLeft(clock), 15)
    -- closing forgets the numbers, so the list after opening again counts as a fetch
    InboxFrame:Hide()
    advance(30)
    openInbox()
    g._s.OnEvent(g, "MAIL_INBOX_UPDATE")
    eq(ns.RefreshLeft(clock), 15)
    CheckInbox, LATER = nil, 0
end)
local function queued(name)
    local q, t = ns.QueueFor(name), {}
    for id in pairs(q and q.items or {}) do t[#t + 1] = id end
    table.sort(t)
    return table.concat(t, ",")
end
test("queue: away from a mailbox", function()
    stacks(3, 7) stacks(2, 9, 3) stacks(4, 8, 5)
    bags[0][4].isBound = true
    ns.ToggleFavorite("Perry Porter")
    click(0, 1)
    eq(#ns.Queues(), 0, "the window is closed")
    SlashCmdList.POSTMANN("queue")
    click(0, 1)
    eq(said("choose a name in the queue first"), true)
    ns.queueNames[2]._s.OnClick(ns.queueNames[2], "LeftButton")
    click(0, 1)
    eq(queued("perry porter"), "7")
    -- a category takes what is in the bags and can be mailed
    kindClick(0, 1)
    eq(queued("Perry Porter"), "7,9")
    eq(#used, 0) eq(count(), 0)
    eq(ns.queueNames[2].count:GetText(), 4)
    eq(ns.queueItems[1].text:GetText(), "Item 9")
    ns.queueItems[1]._s.OnClick(ns.queueItems[1], "LeftButton")
    ns.queueItems[1]._s.OnClick(ns.queueItems[1], "RightButton")
    eq(queued("Perry Porter"), "7")
    neverClick(0, 6)
    click(0, 6)
    eq(queued("Perry Porter"), "7", "never mail")
    -- drag in
    HELD = 9
    ns.queueNames[2]._s.OnReceiveDrag(ns.queueNames[2])
    eq(queued("Perry Porter"), "7,9")
    HELD = nil
    -- a new name
    local w = ns.queueWindow
    w.name:SetText("New  Person")
    w.name._s.OnEnterPressed(w.name)
    eq(ns.IsFavorite("New Person"), true)
    w.name:SetText("Brave Miller")
    w.name._s.OnEnterPressed(w.name)
    eq(ns.IsFavorite("Brave Miller"), false, "not yourself")
    click(0, 1)
    eq(queued("New Person"), "7")
    -- clear asks first
    w.clear._s.OnClick()
    eq(queued("New Person"), "7")
    advance(4)
    w.clear._s.OnClick() w.clear._s.OnClick()
    eq(ns.QueueFor("New Person"), nil)
    -- one window at a time
    ns.ToggleGroups()
    eq(w:IsShown(), false)
    ns.ToggleQueue()
    eq(ns.groupsWindow:IsShown(), false)
    w.post._s.OnClick()
    eq(said("open Send Mail at a mailbox first"), true)
end)
test("queue: from groups", function()
    stacks(3, 7) stacks(2, 8, 3)
    local g = ns.NewGroup("G")
    ns.AddToGroup(g, 7) ns.AddToGroup(g, 10)
    ns.ToggleFavorite("Perry Porter")
    ns.ToggleQueue()
    ns.queueNames[2]._s.OnClick(ns.queueNames[2], "LeftButton")
    ns.queueWindow.fromGroups._s.OnClick()
    eq(said("no groups are ticked for Perry Porter"), true)
    ns.Tick("Perry Porter", g.id)
    ns.queueWindow.fromGroups._s.OnClick()
    eq(queued("Perry Porter"), "7")
end)
test("queue: posted name by name, cleared as it posts", function()
    stacks(15, 7) stacks(2, 8, 15) stacks(1, 10, 17)
    ns.QueueAdd("Abe First", 7) ns.QueueAdd("Abe First", 8)
    ns.QueueAdd("Zed Last", 10) ns.QueueAdd("Zed Last", 55)
    open()
    eq(ns.panel.post.text:GetText(), "Post queue (18)")
    ns.panel.post._s.OnClick()
    advance(3)
    eq(to(), "Abe First") eq(count(), 12)
    eq(queued("Abe First"), "7,8", "nothing is sent yet")
    send() advance(3)
    eq(count(), 5) eq(to(), "Abe First")
    eq(queued("Abe First"), "7,8", "three stacks of 7 were left")
    send() advance(3)
    eq(ns.QueueFor("Abe First"), nil)
    eq(to(), "Zed Last") eq(count(), 1)
    send() advance(3)
    eq(queued("Zed Last"), "55", "not in the bags")
    eq(count(), 0)
    eq(said("nothing more of the queue is in your bags"), true)
end)
test("queue: done message and empty queue", function()
    stacks(1, 7) open()
    ns.panel.post._s.OnClick()
    eq(said("the queue is empty"), true)
    ns.QueueAdd("A B", 7)
    ns.PostQueue() advance(2)
    send() advance(3)
    eq(#ns.Queues(), 0)
    eq(said("the queue is posted"), true)
end)
test("queue: the name in the To field comes first", function()
    stacks(1, 7) stacks(1, 8, 1)
    ns.QueueAdd("A B", 7) ns.QueueAdd("Y Z", 8)
    open() write("y z")
    ns.PostQueue() advance(2)
    eq(to(), "y z") eq(count(), 1) eq(bags[mail[1][1]][mail[1][2]].itemID, 8)
end)
test("queue: never mixes with a mail to someone else", function()
    stacks(1, 7) stacks(1, 8, 1)
    ns.QueueAdd("A B", 8)
    open() write("Some One") click(0, 1) advance(2)
    ns.PostQueue() advance(2)
    eq(to(), "Some One") eq(count(), 1)
    eq(said("has items already"), true)
    -- and with no name
    write("")
    ns.PostQueue() advance(2)
    eq(to(), "") eq(count(), 1)
end)
test("queue: a mail by hand clears too, a failed one does not", function()
    stacks(1, 7)
    ns.QueueAdd("A B", 7)
    open() write("A B") click(0, 1) advance(2)
    SendMail(to(), "s", "b")
    fire("MAIL_FAILED")
    fire("MAIL_SEND_SUCCESS")
    eq(queued("A B"), "7")
    send() advance(2)
    eq(ns.QueueFor("A B"), nil)
end)
test("queue: sent to someone else it stays", function()
    stacks(1, 7) stacks(1, 8, 1)
    ns.QueueAdd("A B", 7) ns.QueueAdd("C D", 8)
    open()
    ns.PostQueue() advance(2)
    write("X Y")
    send() advance(3)
    eq(queued("A B"), "7")
    eq(count(), 0, "does not go on")
end)
test("queue: another name written meanwhile stops it", function()
    stacks(1, 7) stacks(1, 8, 1)
    ns.QueueAdd("A B", 7) ns.QueueAdd("C D", 8)
    open()
    ns.PostQueue() advance(2)
    send() advance(0.2)
    write("X Y")
    advance(3)
    eq(to(), "X Y") eq(count(), 0)
end)
test("queue: closing the mailbox stops it", function()
    stacks(1, 7) stacks(1, 8, 1)
    ns.QueueAdd("A B", 7) ns.QueueAdd("C D", 8)
    open()
    ns.PostQueue() advance(2)
    send()
    SendMailFrame:Hide()
    advance(3)
    eq(#used, 0) eq(queued("C D"), "8")
end)
test("queue: each character its own, and repair", function()
    ns.QueueAdd("A B", 7)
    local db = PostmannDB
    db.queue["Bad One"] = 5
    db.queue["Other Me"] = { ["x"] = { name = "X Y", items = { ["8"] = "Hide", bad = 1 } }, ["e"] = { name = "E", items = {} }, z = 3 }
    fresh(db)
    eq(queued("A B"), "7")
    eq(db.queue["Bad One"], nil) eq(db.queue["Other Me"]["x y"].items[8], "Hide") eq(db.queue["Other Me"].e, nil)
    ME, ME2 = "Other", "Me"
    fire("PLAYER_LOGIN")
    eq(queued("A B"), "") eq(queued("X Y"), "8")
end)
test("queue: an amount, with a split stack for the last part", function()
    stacks(3, 7)                                      -- 60 of item 7, 20 a stack
    ns.QueueAdd("A B", 7)
    ns.QueueSetCount("A B", 7, 25)
    eq(ns.QueueCount(ns.QueueFor("A B"), 7), 25)
    open()
    eq(ns.panel.post.text:GetText(), "Post queue (2)")
    ns.PostQueue() advance(3)
    eq(count(), 2) eq(select(4, GetSendMailItem(2)), 5, "five split off")
    eq(bags[0][2].stackCount, 15, "the rest stays")
    eq(CURSOR, false)
    send() advance(3)
    eq(ns.QueueFor("A B"), nil, "25 sent")
    eq(count(), 0)
end)
test("queue: 111 of seven stacks of 20, and a full bag", function()
    stacks(7, 7)
    ns.QueueAdd("A B", 7)
    ns.QueueSetCount("A B", 7, 111)
    open()
    ns.PostQueue() advance(3)
    local t = {}
    for i = 1, 12 do if mail[i] then t[#t + 1] = select(4, GetSendMailItem(i)) end end
    eq(table.concat(t, ","), "20,20,20,20,20,11")
    send() advance(3)
    eq(ns.QueueFor("A B"), nil)
    -- no empty slot: the whole stacks only
    fresh()
    stacks(40, 7)
    ns.QueueAdd("A B", 7)
    ns.QueueSetCount("A B", 7, 30)
    open()
    ns.PostQueue() advance(3)
    eq(count(), 1)
    eq(said("no empty slot"), true)
end)
test("queue: an amount over more mails goes down as it is sent", function()
    stacks(14, 7)
    ns.QueueAdd("A B", 7)
    ns.QueueSetCount("A B", 7, 250)
    open()
    ns.PostQueue() advance(3)
    eq(count(), 12)
    send() advance(0.01)
    eq(ns.QueueCount(ns.QueueFor("A B"), 7), 10)
    advance(3)
    eq(count(), 1) eq(select(4, GetSendMailItem(1)), 10)
    send() advance(3)
    eq(ns.QueueFor("A B"), nil)
end)
test("queue: an amount above what you have, and back to all", function()
    stacks(2, 7)
    ns.QueueAdd("A B", 7)
    ns.QueueSetCount("A B", 7, 99)
    ns.QueueSetCount("A B", 7, "0")
    eq(ns.QueueCount(ns.QueueFor("A B"), 7), nil)
    ns.QueueSetCount("A B", 7, 99)
    open()
    ns.PostQueue() advance(3)
    eq(count(), 2)
    send() advance(3)
    eq(ns.QueueFor("A B"), nil, "nothing more in the bags")
end)
test("queue: the amount is typed in the window and saved", function()
    stacks(2, 7)
    ns.QueueAdd("Perry Porter", 7)
    ns.ToggleFavorite("Perry Porter")
    ns.ToggleQueue()
    ns.queueNames[2]._s.OnClick(ns.queueNames[2], "LeftButton")
    local r = ns.queueItems[1]
    eq(r.count:GetText(), 40)
    r.amount._s.OnClick(r.amount, "LeftButton")
    eq(ns.queueWindow.amount:GetText(), "40")
    ns.queueWindow.amount:SetText("15")
    ns.queueWindow.amount._s.OnEnterPressed(ns.queueWindow.amount)
    eq(r.count:GetText(), 15)
    local db = PostmannDB
    fresh(db)
    eq(ns.QueueCount(ns.QueueFor("Perry Porter"), 7), 15, "kept")
    db.queue["Brave Miller"]["perry porter"].counts = { [7] = "x", [8] = 3 }
    fresh(db)
    eq(ns.QueueFor("Perry Porter").counts, nil, "repaired")
    ns.ToggleQueue()
    ns.queueNames[2]._s.OnClick(ns.queueNames[2], "LeftButton")
    r.amount._s.OnClick(r.amount, "RightButton")
    eq(ns.QueueFor("Perry Porter"), nil, "right-click on the number takes it out")
end)
test("gold subject", function()
    eq(ns.GoldText(125003), "12g 50s 3c") eq(ns.GoldText(500), "5s")
    open()
    local s = SendMailSubjectEditBox
    COPPER = 125000
    SendMailMoneyGold:SetText("12")
    eq(s:GetText(), "12g 50s")
    COPPER = 0
    SendMailMoneyGold:SetText("")
    eq(s:GetText(), "")
    -- your own subject stays
    s:SetText("Rent")
    COPPER = 10000
    SendMailMoneyGold:SetText("1")
    eq(s:GetText(), "Rent")
    s:SetText("")
    SendMailMoneyGold:SetText("1")
    eq(s:GetText(), "1g")
    -- COD is not gold sent
    CODON = true
    SendMailCODButton._s.OnClick()
    eq(s:GetText(), "")
    CODON = false
    SendMailCODButton._s.OnClick()
    eq(s:GetText(), "1g")
    -- an item came: its name, as the game would write
    stacks(1, 7) click(0, 1) advance(1)
    ns.subjectEvents._s.OnEvent()
    eq(s:GetText(), "Item 7")
    PostmannDB.goldSubject = false
    s:SetText("")
    SendMailMoneyGold:SetText("2")
    eq(s:GetText(), "")
end)
test("inbox items: the list, all of one item", function()
    inbox = {
        { subject = "a", items = { { 7, 20 }, { 8, 5 } } },
        { subject = "b", items = { { 7, 15 } }, money = 100 },
        { subject = "cod", items = { { 7, 20 } }, cod = 500 },
        { subject = "c", items = { { 9, 1 } } },
    }
    openInbox()
    local list = ns.MailItems()
    eq(#list, 3)
    eq(list[1].item, 7) eq(list[1].total, 35) eq(list[1].mails, 2) eq(list[1].stacks, 2)
    ns.mailItemsTab._s.OnClick()
    local w = ns.mailItemsWindow
    eq(w:IsShown(), true)
    eq(ns.mailItemRows[1].count:GetText(), 35)
    -- a click only chooses
    ns.mailItemRows[1]._s.OnClick(ns.mailItemRows[1])
    advance(3)
    eq(taken, 0)
    eq(ns.mailItemsChosen[7], true)
    eq(w.take.text:GetText(), "Take (1)")
    ns.mailItemRows[1]._s.OnClick(ns.mailItemRows[1])
    eq(ns.mailItemsChosen[7], nil, "click again: not chosen")
    -- shift-click takes at once
    SHIFT = true
    ns.mailItemRows[1]._s.OnClick(ns.mailItemRows[1])
    SHIFT = false
    advance(3)
    eq(said("took 35 Item 7"), true)
    eq(left(), "a|b|cod|c", "the gold and the other item stay")
    eq(inbox[2].money, 100)
    eq(#inbox[1].items, 1)
    eq(ns.mailItemRows[1].text:GetText(), "Item 8")
    eq(ns.mailItemsTab:IsShown(), false, "the list is open")
    w:Hide()
    eq(ns.mailItemsTab:IsShown(), true)
    ns.mailItemsTab._s.OnClick()
    InboxFrame:Hide()
    eq(w:IsShown(), false)
    eq(ns.mailItemsTab:IsShown(), false)
end)
test("inbox items: a stack is counted once when the inbox changes early", function()
    local function three()
        inbox = {
            { subject = "a", items = { { 7, 13 } } },
            { subject = "b", items = { { 7, 20 } } },
            { subject = "c", items = { { 7, 7 } } },
        }
    end
    three()
    HAVE[7] = 100
    openInbox()
    -- new mail is on its way before the first stack has come, and the game does not say it is busy
    QUIET = true
    ns.InboxTakeItem(7)
    LATER = 1
    advance(4)
    eq(said("took 40 Item 7."), true)
    eq(taken, 3, "no stack is asked for twice")
    eq(HAVE[7], 140)
    -- the bags are slower than the inbox
    three()
    BAGLAG = 0.5
    out = {}
    ns.InboxTakeItem(7)
    advance(1)
    eq(taken, 6, "does not wait for the bags between stacks")
    advance(5)
    eq(said("took 40 Item 7."), true)
    eq(HAVE[7], 180)
    -- no answer: nothing is claimed
    three()
    SILENT, out = true, {}
    ns.InboxTakeItem(7)
    LATER = 2
    advance(8)
    eq(said("took nothing. Stopped, the next mail could not be taken."), true)
end)
test("inbox: mail and gold are counted once when the inbox changes early", function()
    local function two()
        inbox = { { subject = "a", money = 10000 }, { subject = "b", money = 500, items = { 8, 8 } } }
    end
    two()
    openInbox()
    QUIET = true
    ns.InboxStart("other")
    LATER = 1
    advance(5)
    eq(said("All Other: 2 mails opened, 1g 5s."), true)
    eq(taken, 4, "nothing is asked for twice")
    -- the purse and the bags are slower than the inbox
    two()
    BAGLAG, out = 0.5, {}
    ns.InboxTakeGold()
    LATER = 2
    advance(5)
    eq(said("Take gold: 1 mail opened, 1g 5s."), true)
    eq(GOLD, 5000 + 2 * 10500)
    -- no answer: nothing is claimed
    two()
    SILENT, out = true, {}
    ns.InboxTakeGold()
    LATER = 3
    advance(8)
    eq(said("Take gold: 0 mails opened. Stopped, the next mail could not be taken."), true)
end)
test("inbox: returned mail is counted once when the inbox changes early", function()
    inbox = { { subject = "a", from = "Bob", letter = true }, { subject = "b", from = "Bob", letter = true } }
    openInbox()
    ns.TickMail(1, true) ns.TickMail(2, true)
    QUIET = true
    ns.InboxTicked("return")
    LATER = 1
    advance(4)
    eq(said("Return ticked: 2 mails returned."), true)
    eq(taken, 2)
    eq(#sentBack, 2)
end)
test("inbox items: a number of them", function()
    inbox = {
        { subject = "a", items = { { 7, 20 }, { 7, 20 } } },
        { subject = "b", items = { { 7, 5 } } },
        { subject = "c", items = { { 7, 10 } } },
    }
    openInbox()
    ns.mailItemsTab._s.OnClick()
    local r, w = ns.mailItemRows[1], ns.mailItemsWindow
    r.amount._s.OnClick(r.amount)
    eq(w.amount:GetText(), "55")
    w.amount:SetText("25")
    w.amount._s.OnEnterPressed(w.amount)
    advance(3)
    eq(taken, 0, "typing a number only chooses")
    eq(r.count:GetText(), "25/55")
    w.take._s.OnClick()
    advance(3)
    eq(said("took 25 Item 7."), true)
    eq(ns.MailItems()[1].total, 30)
    -- whole stacks: the 20 alone is closer than the 10 and then the 20
    ns.InboxTakeItem(7, 12) advance(3)
    eq(said("took 20 Item 7. Whole stacks only, so you got more Item 7 than you asked for."), true)
    eq(left(), "c")
    inbox = { { subject = "d", items = { { 7, 1 } } } }
    FREE = 0
    ns.InboxTakeItem(7) advance(3)
    eq(said("Your bags are full"), true)
end)
test("inbox items: several at once", function()
    inbox = {
        { subject = "a", items = { { 7, 20 }, { 8, 5 } } },
        { subject = "b", items = { { 7, 20 }, { 9, 3 } } },
    }
    openInbox()
    ns.mailItemsTab._s.OnClick()
    local w, rows = ns.mailItemsWindow, ns.mailItemRows
    w.take._s.OnClick()
    eq(said("click the items you want first"), true)
    rows[1]._s.OnClick(rows[1])                       -- item 7
    rows[3]._s.OnClick(rows[3])                       -- item 9
    rows[1].amount._s.OnClick(rows[1].amount)
    w.amount:SetText("20")
    w.amount._s.OnEnterPressed(w.amount)
    w.take._s.OnClick()
    advance(3)
    eq(said("took 20 Item 7, 3 Item 9."), true)
    eq(#ns.MailItems(), 2)
    eq(w.take.text:GetText(), "Take")
end)
test("class colors from the guild", function()
    ns.ToggleFavorite("Guild Mate") ns.ToggleFavorite("Other One")
    GUILDCLASS = "MAGE"
    ns.rosterEvents._s.OnEvent()
    local rows = ns.Rows()
    eq(rows[2].name, "Guild Mate") eq(rows[2].class, "MAGE")
    eq(rows[3].class, nil)
    eq(ns.ClassOf("Brave Miller"), "DRUID", "own characters")
    -- remembered when the roster says nothing
    GUILDMATE = "Someone Else-Realm"
    ns.rosterEvents._s.OnEvent()
    eq(ns.ClassOf("guild mate"), "MAGE")
    GUILDMATE, GUILDCLASS = nil, nil
end)
test("inbox items: the stacks closest to the number", function()
    local function plan(counts, want)
        local p = ns.PlanStacks(counts, want)
        if not p then return "all" end
        local t = {}
        for size, n in pairs(p) do t[#t + 1] = size .. "x" .. n end
        table.sort(t)
        return table.concat(t, " ")
    end
    eq(plan({ 20, 4 }, 16), "20x1", "the 20, not 4 + 20")
    eq(plan({ 20, 5, 4, 9 }, 16), "4x1 5x1 9x1", "18 is closer than 20")
    local sum = 0
    for size, n in pairs(ns.PlanStacks({ 20, 5, 4, 9, 7 }, 16)) do sum = sum + size * n end
    eq(sum, 16, "exactly")
    eq(plan({ 20, 20, 20 }, 45), "20x3")
    eq(plan({ 20, 20 }, 40), "all")
    eq(plan({ 20, 20 }, 99), "all")
    -- in the mail
    inbox = { { subject = "a", items = { { 7, 4 } } }, { subject = "b", items = { { 7, 20 } } } }
    openInbox()
    ns.InboxTakeItem(7, 16) advance(3)
    eq(said("took 20 Item 7."), true)
    eq(left(), "a")
end)
test("inbox items: search and take gold", function()
    inbox = {
        { subject = "a", items = { { 7, 20 } }, money = 500 },
        { subject = "b", items = { { 8, 5 } } },
        { subject = "cod", items = { { 9, 1 } }, cod = 100, money = 0 },
        { subject = "c", money = 10000 },
    }
    openInbox()
    ns.mailItemsTab._s.OnClick()
    local w, rows = ns.mailItemsWindow, ns.mailItemRows
    eq(rows[2]:IsShown(), true)
    w.search:SetText("item 8")
    eq(rows[1].text:GetText(), "Item 8") eq(rows[2]:IsShown(), false)
    w.search:SetText("nothing")
    eq(w.note:GetText(), "No items match the search.")
    w.search:SetText("")
    eq(ns.MailGoldToTake(), 10500)
    eq(w.gold._enabled, true)
    w.gold._s.OnClick()
    advance(3)
    eq(said("Take gold: 1 mail opened, 1g 5s."), true)
    eq(left(), "a|b|cod", "the items stay")
    eq(inbox[1].money, 0)
    eq(w.gold._enabled, false)
end)
test("queue: an amount is remembered for the next time", function()
    stacks(3, 7)
    ns.QueueAdd("A B", 7)
    ns.QueueSetCount("A B", 7, 25)
    ns.QueueRemove("A B", 7)
    ns.QueueAdd("a b", 7)
    eq(ns.QueueCount(ns.QueueFor("A B"), 7), 25)
    ns.QueueAdd("C D", 7)
    eq(ns.QueueCount(ns.QueueFor("C D"), 7), nil, "per name")
    -- sent: the amount goes down, but 25 comes back next time
    open()
    ns.PostQueue() advance(3)
    send() advance(3)
    eq(ns.QueueFor("A B"), nil)
    local db = PostmannDB
    fresh(db)
    ns.QueueAdd("A B", 7)
    eq(ns.QueueCount(ns.QueueFor("A B"), 7), 25)
    -- back to all forgets it
    ns.QueueSetCount("A B", 7, 0)
    ns.QueueRemove("A B", 7)
    ns.QueueAdd("A B", 7)
    eq(ns.QueueCount(ns.QueueFor("A B"), 7), nil)
end)
test("inbox items: as tall as the mail window", function()
    inbox = {}
    local m = { subject = "a", items = {} }
    for id = 1, 16 do m.items[id] = { id, 1 } end
    inbox[1] = m
    MailFrame.GetHeight = function() return 424 end
    openInbox()
    ns.mailItemsTab._s.OnClick()
    eq(ns.mailItemRows[14]:IsShown(), true)
    eq(ns.mailItemRows[15]:IsShown(), false, "14 rows fit")
    MailFrame.GetHeight = nil
end)
test("Esc closes the windows", function()
    ns.ToggleGroups()
    ns.ToggleGroups()
    InboxFrame:Show()
    ns.inboxArrow._s.OnClick()
    local n = {}
    for _, name in ipairs(UISpecialFrames) do n[name] = (n[name] or 0) + 1 end
    eq(n.PostmannGroups, 1) eq(n.PostmannInboxMenu, 1) eq(n.ItemRefTooltip, 1)
end)
test("drop without a group", function()
    ns.ToggleGroups()
    HELD = 7
    ns.groupsWindow._s.OnReceiveDrag(ns.groupsWindow)
    eq(said("make a group first"), true)
end)
test("the window", function()
    stacks(2, 7) stacks(1, 8, 2)
    ns.KIND_ITEMS = { ["7:6"] = { 8 } }
    ns.ToggleGroups()
    local w = ns.groupsWindow
    eq(w:IsShown(), true)
    eq(w.noGroups:IsShown(), true)
    eq(w.name:IsShown(), false)
    w.new._s.OnClick()
    w.name._text = "Cloth things"
    w.name._s.OnTextChanged(w.name, true)
    eq(ns.db.groups[1].name, "Cloth things")
    eq(ns.groupRows[1].text:GetText(), "Cloth things (0)")
    -- clicks in the bags, without a mailbox
    click(0, 1) kindClick(0, 3)
    eq(ns.GroupSize(ns.db.groups[1]), 2)
    eq(#used, 0)
    eq(said("1 item of Leather added to Cloth things"), true)
    eq(ns.itemRows[1].text:GetText(), "Hide")
    eq(ns.itemRows[2].text:GetText(), "Linen")
    ns.itemRows[1]._s.OnClick(ns.itemRows[1], "LeftButton")
    eq(ns.GroupSize(ns.db.groups[1]), 2)
    ns.itemRows[1]._s.OnClick(ns.itemRows[1], "RightButton")
    eq(ns.GroupSize(ns.db.groups[1]), 1)
    -- IDs
    w.id:SetText("9 10")
    w.add._s.OnClick()
    eq(ns.GroupSize(ns.db.groups[1]), 3)
    eq(w.id:GetText(), "")
    eq(#asked > 0, true, "asks for unknown names")
    w.id:SetText("555")
    w.add._s.OnClick()
    eq(said("no item with that ID"), true)
    local n = #asked
    ns.groupEvents._s.OnEvent(nil, "ITEM_DATA_LOAD_RESULT")
    advance(1)
    eq(#asked, n, "asks once")
    -- import as new
    w.import._s.OnClick()
    eq(w.scroll:IsShown(), true)
    w.box:SetText("# Hides\n8, 555")
    eq(w.status:GetText(), "1 found, 1 not items in this game.")
    w.toNew._s.OnClick()
    eq(#ns.db.groups, 2)
    eq(w.name:GetText(), "Hides")
    -- import into the chosen one
    w.import._s.OnClick()
    w.box:SetText("nothing")
    w.toGroup._s.OnClick()
    eq(said("found no item IDs"), true)
    w.box:SetText("7")
    w.toGroup._s.OnClick()
    eq(ns.GroupSize(ns.Group(2)), 2)
    -- export
    w.export._s.OnClick()
    eq(w.box:GetText(), "# Hides\n7, 8")
    w.box._text = "broken"
    w.box._s.OnTextChanged(w.box, true)
    eq(w.box:GetText(), "# Hides\n7, 8")
    w.back._s.OnClick()
    eq(w.items:IsShown(), true)
    -- delete asks first
    w.delete._s.OnClick()
    eq(#ns.db.groups, 2)
    eq(w.delete.text:GetText(), "Really?")
    advance(4)
    eq(w.delete.text:GetText(), "Delete")
    w.delete._s.OnClick() w.delete._s.OnClick()
    eq(#ns.db.groups, 1)
    ns.groupRows[1]._s.OnClick(ns.groupRows[1])
    ns.db.skin = "modern"
    ns.ApplySkin()
    w.close._s.OnClick()
    eq(w:IsShown(), false)
    eq(ns.EditedGroup(), nil)
end)
test("choosing another group ends the naming", function()
    ns.NewGroup("A") ns.NewGroup("B")
    ns.ToggleGroups()
    local w = ns.groupsWindow
    local focus = true
    w.name.HasFocus = function() return focus end
    w.name.ClearFocus = function(self) focus = false self._s.OnEditFocusLost(self) end
    ns.groupRows[2]._s.OnClick(ns.groupRows[2])
    eq(focus, false)
    eq(w.name:GetText(), "B")
    eq(ns.db.groups[1].name, "A")
end)
test("window closed, clicks add to the mail again", function()
    stacks(2, 7) open() leather()
    ns.ToggleGroups()
    click(0, 1) advance(2)
    eq(count(), 0)
    ns.ToggleGroups()
    click(0, 1) advance(2)
    eq(count(), 2)
end)
test("slash command", function()
    SlashCmdList.POSTMANN("groups")
    eq(ns.groupsWindow:IsShown(), true)
end)
test("a folded panel adds to the mail", function()
    stacks(1, 7) open()
    ns.panel.groups._s.OnClick()
    ns.panel.fold._s.OnClick()
    click(0, 1) advance(3)
    eq(count(), 1)
end)
test("warning for a new name", function()
    open()
    eq(ns.guard, nil)
    write("New Name")
    eq(ns.guard:IsShown(), true)
    ns.guard._s.OnClick()
    eq(ns.guard:IsShown(), false)
    eq(said("you haven't mailed New Name before"), true)
    write("New Nam")
    eq(ns.guard:IsShown(), true, "another name asks again")
    write("New Name")
    eq(ns.guard:IsShown(), true)
    ns.guard._s.OnClick()
    send() advance(1)
    eq(to(), "New Name")
    eq(ns.guard:IsShown(), false, "known now")
    write("")
    eq(ns.guard:IsShown(), false)
    write("guild mate")
    eq(ns.guard:IsShown(), false)
    write("brave miller")
    eq(ns.guard:IsShown(), false)
    write("Typo")
    eq(ns.guard:IsShown(), true)
    SendMailFrame:Hide()
    eq(ns.guard:IsShown(), false)
end)
test("warning stays known after the recent list is full, and can be off", function()
    open() write("Old Friend") send() advance(1)
    for i = 1, 20 do ns.AddRecent("N " .. i) end
    eq(ns.IsNewName("old friend"), false)
    ns.db.warn = false
    write("Somebody New")
    eq(ns.guard == nil or not ns.guard:IsShown(), true)
end)
test("sending before adding is done", function()
    stacks(20, 7) open() write("A B") click(0, 1) advance(0.35)
    eq(count() < 12, true)
    send() advance(5)
    eq(count(), 12)
end)

test("list", function()
    ns.db.chars["Perry Porter"] = { class = "ROGUE", faction = "Alliance" }
    ns.db.chars["Horde Guy"] = { faction = "Horde" }
    ns.AddRecent("Friend One") ns.AddRecent("perry porter")
    ns.ToggleFavorite("Zed Last") ns.ToggleFavorite("Abe First")
    local t = {}
    for _, r in ipairs(ns.Rows()) do t[#t + 1] = r.header and "#" .. r.header or r.name end
    eq(table.concat(t, "|"), "#Favorites|Abe First|Zed Last|#My characters|Perry Porter|#Recent|Friend One")
end)
test("favorites", function()
    ns.ToggleFavorite("Friend One")
    eq(ns.IsFavorite("friend one"), true)
    ns.ToggleFavorite("friend one")
    eq(#ns.db.favorites, 0)
    eq(ns.db.recent[1], "Friend One")
end)
-- Retail: names with realms
local function retail(db) RETAIL = true fresh(db) end
test("retail: full names, short to show", function()
    retail()
    eq(ns.Realms(), true)
    eq(ns.me, "Bob-ArgentDawn")
    eq(ns.Name("Alice"), "Alice-ArgentDawn")
    eq(ns.Name(" Carl - Twisting Nether "), "Carl-TwistingNether")
    eq(ns.Name("-Realm"), nil)
    eq(ns.Short("Alice-ArgentDawn"), "Alice")
    eq(ns.Short("alice-argentdawn"), "alice")
    eq(ns.Short("Carl-TwistingNether"), "Carl-TwistingNether")
    eq(ns.Same(ns.Name("alice"), "Alice-ArgentDawn"), true)
end)
test("forever: names stay as written", function()
    eq(ns.Realms(), false)
    -- even if the project IDs said Retail, a second name or Forever's own ID means Forever
    WOW_PROJECT_MAINLINE, WOW_PROJECT_ID = 1, 1
    eq(ns.Realms(), false, "two-part name")
    ME2, WOW_PROJECT_CAMELOT = nil, 1
    eq(ns.Realms(), false, "Forever's ID")
    WOW_PROJECT_MAINLINE, WOW_PROJECT_ID, WOW_PROJECT_CAMELOT, ME2 = nil, nil, nil, "Miller"
    eq(ns.Name("Perry Porter-Some Realm"), "Perry Porter-Some Realm")
    eq(ns.Short("Perry Porter"), "Perry Porter")
end)
test("retail: sending keeps the realm", function()
    retail()
    GetAutoCompleteRealms = function() return { "ArgentDawn", "TwistingNether" } end
    open() write("Alice") send() advance(1)
    eq(ns.db.recent[1], "Alice-ArgentDawn")
    eq(to(), "Alice", "your own realm is left out of the To field")
    eq(ns.LastRecipient(), "Alice-ArgentDawn")
    write("Carl-Twisting Nether") send() advance(1)
    eq(ns.db.recent[1], "Carl-TwistingNether")
    eq(to(), "Carl-TwistingNether")
    write("alice-argentdawn") send() advance(1)
    eq(#ns.db.recent, 2, "the same person once")
    eq(ns.db.recent[1], "Alice-ArgentDawn")
    eq(ns.rowFrames[2].text:GetText(), "Alice")
    eq(ns.rowFrames[3].text:GetText(), "Carl-TwistingNether")
    GetAutoCompleteRealms = nil
end)
test("retail: old characters are not given a guessed realm", function()
    retail({ chars = { Allakiirr = { class = "MAGE" }, ["Drakseru-ArgentDawn"] = { class = "ROGUE" } },
             recent = { "Alice-SomeRealm" } })
    eq(ns.db.chars.Allakiirr, nil)
    eq(ns.db.chars["Drakseru-ArgentDawn"], nil, "maybe guessed by a test build, so cleared too")
    eq(ns.db.chars["Bob-ArgentDawn"].class, "DRUID", "you, with your realm")
    eq(ns.db.recent[1], "Alice-SomeRealm", "other lists are kept")
    -- once only: the next login keeps what was learned
    local db = ns.db
    db.chars["Carl-TwistingNether"] = { class = "MAGE" }
    retail(db)
    eq(ns.db.chars["Carl-TwistingNether"].class, "MAGE")
end)
test("retail: only realms you can mail are listed", function()
    retail({ realmNames = 2, chars = { ["Ann-ArgentDawn"] = {}, ["Cid-TwistingNether"] = {}, ["Dee-Un'Goro"] = {} } })
    GetAutoCompleteRealms = function() return { "ArgentDawn", "Un'Goro" } end
    eq(ns.Mailable("Ann-ArgentDawn"), true)
    eq(ns.Mailable("Dee-Un'Goro"), true, "connected")
    eq(ns.Mailable("Cid-TwistingNether"), false)
    local names = {}
    for _, r in ipairs(ns.Rows()) do if r.name then names[#names + 1] = r.name end end
    eq(table.concat(names, ","), "Ann-ArgentDawn,Dee-Un'Goro")
    eq(ns.db.chars["Cid-TwistingNether"] ~= nil, true, "hidden, not forgotten")
    GetAutoCompleteRealms = function() return {} end
    eq(ns.Mailable("Dee-Un'Goro"), false, "no connected realms: only your own")
    GetAutoCompleteRealms = nil
end)
test("forever: every name is listed", function()
    eq(ns.Mailable("Perry Porter"), true)
    eq(ns.Mailable("Perry Porter-Some Realm"), true)
end)
test("retail: guild names keep their realm", function()
    retail()
    GUILDMATE, GUILDCLASS = "Guild Mate-Some Realm", "PRIEST"
    eq(ns.ClassOf("GuildMate-SomeRealm"), "PRIEST")
    eq(ns.IsNewName("GuildMate-SomeRealm"), false)
    eq(ns.IsNewName("GuildMate-OtherRealm"), true, "same name on another realm is someone else")
    GUILDMATE, GUILDCLASS = nil, nil
end)
test("recent limit and order", function()
    for i = 1, 20 do ns.AddRecent("N " .. i) end
    ns.AddRecent("n 10")
    eq(#ns.db.recent, 15)
    eq(ns.db.recent[1], "N 10")
end)
test("remove", function()
    ns.AddRecent("A B")
    ns.Remove("recent", "a b")
    eq(#ns.db.recent, 0)
    ns.ToggleFavorite("A B")
    ns.Remove("favorite", "A B")
    eq(#ns.db.favorites, 0)
end)
test("panel opens, folds, closes", function()
    open()
    eq(ns.panel:IsShown(), true)
    ns.db.pos = { x = 5, y = 5 }
    local at
    ns.panel.SetPoint = function(_, _, to, _, x) at = to end
    ns.panel.fold._s.OnClick()
    eq(ns.panel.body:IsShown(), false)
    eq(at, MailFrame, "hugs the mail window")
    eq(ns.panel.tab:IsShown(), true) eq(ns.panel.fold:IsShown(), false)
    local moved
    ns.panel.StartMoving = function() moved = true end
    ns.panel._s.OnDragStart(ns.panel)
    ns.panel._s.OnDragStop(ns.panel)
    eq(moved, nil) eq(ns.db.pos.x, 5)
    ns.panel.tab._s.OnClick()
    eq(ns.panel.body:IsShown(), true) eq(ns.panel.tab:IsShown(), false)
    eq(at, UIParent, "back where it was")
    ns.panel._s.OnDragStart(ns.panel)
    eq(moved, true)
    ns.panel.fold._s.OnClick()
    SendMailFrame:Hide()
    eq(ns.panel:IsShown(), false)
end)
test("panel buttons", function()
    open() write("Perry Porter")
    ns.panel.add._s.OnClick()
    eq(ns.db.favorites[1], "Perry Porter")
    ns.panel.add._s.OnClick()
    eq(#ns.db.favorites, 1)
    ns.panel.keep._s.OnClick()
    eq(ns.db.keep, false)
    ns.panel.options._s.OnClick()
    local w = ns.settingsWindow
    eq(w:IsShown(), true)
    eq(w.keep.check:IsShown(), false)
    w.keep._s.OnClick()
    eq(ns.db.keep, true) eq(ns.panel.keep.check:IsShown(), true)
    ns.panel.keep._s.OnClick()
    eq(w.keep.check:IsShown(), false)
    eq(w.clicks.item.text:GetText(), "All of one item: Alt")
    w.clicks.item._s.OnClick()
    eq(w.clicks.item.text:GetText(), "All of one item: Ctrl")
    eq(w.clicks.kind.text:GetText(), "All of its category: Alt")
    w.warn._s.OnClick()
    eq(ns.db.warn, false)
    ns.panel.options._s.OnClick()
    eq(w:IsShown(), false)
    ns.panel.groups._s.OnClick()
    eq(ns.panel.options.text:GetText(), "Back")
    ns.panel.options._s.OnClick()
    eq(ns.panel.options.text:GetText(), "Settings") eq(w:IsShown(), false)
    SlashCmdList.POSTMANN("reset")
end)
test("skins", function()
    local atlas
    C_Texture = { GetAtlasInfo = function() return {} end }
    NineSliceUtil = { GetLayout = function() return {} end, ApplyLayoutByName = function(f, n) atlas = n end }
    open()
    eq(ns.db.skin, "game")
    eq(atlas, "InsetFrameTemplate")
    eq(ns.panel.metal:IsShown(), true)
    eq(ns.panel.fold.art:IsShown(), true)
    ns.ToggleSettings()
    ns.settingsWindow.skins[2]._s.OnClick()
    eq(ns.db.skin, "modern")
    eq(ns.panel.metal:IsShown(), false)
    eq(ns.panel.fold.art:IsShown(), false)
    eq(ns.settingsWindow.skins[2].check:IsShown(), true)
    ns.settingsWindow.skins[1]._s.OnClick()
    eq(ns.panel.metal:IsShown(), true)
    ns.panel.fold._s.OnClick()
    eq(ns.panel.metal:IsShown(), false, "folded")
    eq(ns.panel.tabArt:IsShown(), true)
    ns.settingsWindow.skins[2]._s.OnClick()
    eq(ns.panel.tabArt:IsShown(), false)
    ns.settingsWindow.skins[1]._s.OnClick()
    ns.panel.fold._s.OnClick()
    NineSliceUtil, C_Texture = nil, nil
end)
test("game skin without the game's border", function()
    open()
    eq(ns.panel.metal, nil)
    eq(ns.panel:IsShown(), true)
end)
test("a broken border is left out", function()
    NineSliceUtil = { GetLayout = function() return {} end, ApplyLayoutByName = function() error("x") end }
    open()
    NineSliceUtil = nil
    eq(ns.panel.metal, nil)
end)
test("panel rows", function()
    ns.ToggleFavorite("Perry Porter")
    open()
    local row = ns.rowFrames[2]
    row._s.OnClick(row, "LeftButton")
    eq(to(), "Perry Porter")
    row.star._s.OnClick()
    eq(#ns.db.favorites, 0)
    row._s.OnClick(row, "RightButton")
    eq(#ns.Rows(), 0)
end)
test("broken settings", function()
    fresh({ favorites = 1, recent = "x" })
    open()
    eq(#ns.Rows(), 0)
end)

test("kinds of mail", function()
    fill()
    local n = ns.CountMail()
    eq(n.sold, 2) eq(n.bought, 1) eq(n.cancelled, 1) eq(n.expired, 1) eq(n.other, 1)
end)
test("all sold, and the rest is left", function()
    fill() openInbox() ns.InboxStart("sold") advance(10)
    eq(#inbox, 8)
    eq(taken, 2)
    eq(said("All Sold: 2 mails opened, 1g 24s 45c."), true)
    eq(OPENING, false)
end)
test("each kind takes its own", function()
    fill() openInbox()
    for _, c in ipairs(ns.CATEGORIES) do ns.InboxStart(c.key) advance(10) end
    eq(left(), "hello|cod|gm|text only|pending")
    eq(inbox[1].money, 0)
    eq(#inbox[1].items, 0)
    eq(inbox[2].items[1], 6)
    eq(said("All Other: 1 mail opened, 2s."), true)
end)
test("same mail many times", function()
    same(60, "Auction expired (Iron)", 3)
    FREE = 100
    openInbox() ns.InboxStart("expired") advance(60)
    eq(#inbox, 0)
    eq(taken, 60)
end)
test("full bags", function()
    same(5, "Auction expired (Iron)", 3)
    FREE = 2
    openInbox() ns.InboxStart("expired") advance(20)
    eq(#inbox, 3)
    eq(said("bags are full"), true)
end)
test("money needs no bag room", function()
    fill()
    FREE = 0
    openInbox() ns.InboxStart("sold") advance(20)
    eq(#inbox, 8)
end)
test("an item the game refuses is passed over", function()
    inbox = { { subject = "a", items = { 9 } }, { subject = "b", items = { 8 } } }
    refuse = 9
    openInbox() ns.InboxStart("other") advance(20)
    eq(left(), "a")
    eq(taken, 2)
end)
test("money the game refuses is passed over", function()
    inbox = { { subject = "a", money = 5 }, { subject = "b", items = { 8 } } }
    openInbox()
    SILENT = true
    ns.InboxStart("other")
    SILENT = false
    ns.InboxFailed(nil)
    advance(20)
    eq(left(), "a")
    eq(said("All Other: 1 mail opened."), true)
end)
test("asks once and gives up when nothing happens", function()
    inbox = { { subject = "a", money = 5 } }
    SILENT = true
    openInbox() ns.InboxStart("other") advance(60)
    eq(taken, 1)
    eq(said("could not be taken"), true)
    eq(ns.InboxBusy(), false)
end)
test("server never done", function()
    inbox = { { subject = "a", money = 5 } }
    SILENT = true
    openInbox() ns.InboxStart("other")
    PENDING = true
    advance(60)
    eq(said("does not answer"), true)
end)
test("closing the inbox stops", function()
    same(9, "a", 3)
    openInbox() ns.InboxStart("other") advance(0.6) InboxFrame:Hide() advance(20)
    eq(#inbox > 5, true)
    eq(ns.InboxBusy(), false)
    eq(OPENING, false)
end)
test("the game's own Open All comes first", function()
    fill() openInbox()
    OpenAllMail.on = false
    ns.InboxStart("sold")
    eq(taken, 0)
    OpenAllMail.on = true
    ns.InboxStart("sold")
    OpenAllMail.on = false
    advance(5)
    eq(ns.InboxBusy(), false)
end)
test("stop with the arrow", function()
    same(9, "a", 3)
    openInbox() ns.InboxStart("other") advance(0.6)
    ns.inboxArrow._s.OnClick()
    eq(ns.InboxBusy(), false)
    advance(5)
    eq(#inbox > 5, true)
end)
test("menu", function()
    fill() openInbox()
    ns.inboxArrow._s.OnClick()
    eq(ns.inboxMenu:IsShown(), true)
    eq(ns.inboxMenu.rows[1].count:GetText(), 2)
    ns.inboxMenu.rows[1]._s.OnClick()
    eq(ns.inboxMenu:IsShown(), false)
    advance(10)
    eq(#inbox, 8)
    ns.inboxArrow._s.OnClick()
    ns.db.skin = "modern"
    ns.ApplySkin()
    eq(ns.inboxArrow.red, true)
    InboxFrame:Hide()
    eq(ns.inboxMenu:IsShown(), false)
    eq(ns.inboxArrow:IsShown(), false)
end)
test("more mail waiting is mentioned", function()
    fill()
    LATER = 40
    openInbox() ns.InboxStart("sold") advance(10)
    eq(said("40 more are not in the inbox yet"), true)
end)
test("secret headers are left alone", function()
    issecretvalue = function(v) return v == 777 end
    inbox = { { subject = "a", money = 777 } }
    local n = ns.CountMail()
    issecretvalue = nil
    eq(next(n), nil)
end)

---------------------------------------------------------------------------
-- Mail running out
---------------------------------------------------------------------------
local DAY = 86400
local function mailUpdate()
    local g = ns.inboxGold
    g._s.OnEvent(g, "MAIL_INBOX_UPDATE")
    advance(0.1)
end
test("expiry: the inbox is noted with the mail that has items or gold", function()
    inbox = {
        { subject = "gold", money = 100, days = 2.5 },
        { subject = "items", items = { 1 }, days = 0.5 },
        { subject = "letter", days = 1 },
        { subject = "later", items = { 2 }, days = 29 },
    }
    LATER = 3
    openInbox() mailUpdate()
    local note = ns.db.mail["Brave Miller"]
    eq(#note.ends, 3, "the letter has nothing to lose")
    eq(math.floor(note.ends[1] / 3600), 12, "soonest first")
    eq(note.hidden, 3)
    -- emptied, while still open
    inbox, LATER = {}, 0
    mailUpdate()
    eq(#ns.db.mail["Brave Miller"].ends, 0)
    -- closed: what comes after is not noted
    inbox = { { subject = "x", money = 1, days = 1 } }
    openInbox() InboxFrame:Hide()
    ns.inboxGold._s.OnEvent(ns.inboxGold, "MAIL_INBOX_UPDATE") advance(0.1)
    eq(#ns.db.mail["Brave Miller"].ends, 0)
end)
test("expiry: counted within the days chosen, not after and not gone", function()
    ns.db.mail["Bear Minimum"] = { at = 0, ends = { -5, 2 * 3600, 2 * DAY, 5 * DAY }, hidden = 0 }
    local n, first = ns.MailSoon("bear minimum", 0)
    eq(n, 2) eq(first, 2 * 3600)
    ns.db.expireDays = 7
    eq((ns.MailSoon("Bear Minimum", 0)), 3)
    ns.db.expireDays = 0
    eq(ns.MailSoon("Bear Minimum", 0), nil, "off")
    eq(ns.MailSoon("Nobody", 0), nil)
end)
test("expiry: time left in words", function()
    eq(ns.TimeLeft(3 * DAY + 5), "3 days") eq(ns.TimeLeft(DAY), "1 day")
    eq(ns.TimeLeft(5 * 3600 - 10), "5 hours") eq(ns.TimeLeft(60), "1 hour")
    eq(ns.ShortLeft(2 * DAY + 100), "2d") eq(ns.ShortLeft(90 * 60), "2h")
end)
test("expiry: the reminder at login", function()
    fresh({ chars = { ["Bear Minimum"] = { class = "MAGE" }, ["Perry Porter"] = { class = "ROGUE" }, ["Ann Other"] = {} },
            mail = { ["Brave Miller"] = { at = 0, ends = { 20 * 3600, 2 * DAY + 60 }, hidden = 4 },
                     ["Bear Minimum"] = { at = 0, ends = { DAY + 60 } },
                     ["Perry Porter"] = { at = 0, ends = { 10 * DAY } },
                     ["Gone Away"] = { at = 0, ends = { 3600 } } } })
    eq(said("run out"), false, "not at once")
    advance(10)
    eq(said("2 mails with items or gold run out within 3 days, the first in 20 hours."), true)
    eq(said("4 mails more were not shown in the mailbox and can run out sooner."), true)
    eq(said("Mail running out on Bear Minimum (1 mail, first in 1 day)."), true)
    eq(said("Perry"), false, "not within 3 days")
    eq(said("Gone Away"), false, "only characters still in the list")
end)
test("expiry: no reminder when off or nothing runs out", function()
    fresh({ expireDays = 0, mail = { ["Brave Miller"] = { at = 0, ends = { 3600 } } } })
    advance(10)
    eq(#out, 0)
    fresh({ mail = { ["Brave Miller"] = { at = 0, ends = { 20 * DAY } } } })
    advance(10)
    eq(#out, 0)
end)
test("expiry: marked in the list and its tooltip", function()
    fresh({ chars = { ["Bear Minimum"] = { class = "MAGE" }, ["Perry Porter"] = {} },
            mail = { ["Bear Minimum"] = { at = 0, ends = { 30 * 3600 } } } })
    advance(2 * DAY) -- seen two days ago, runs out in 6 hours... after the clock moves on
    open()
    local bear, perry = ns.rowFrames[2], ns.rowFrames[3]
    eq(bear.text:GetText(), "Bear Minimum")
    ns.db.mail["Bear Minimum"].ends = { clock + 6 * 3600 }
    ns.RefreshPanel()
    eq(bear.text:GetText(), "Bear Minimum  |cffff5a4d6h|r")
    eq(perry.text:GetText(), "Perry Porter")
    local lines = {}
    GameTooltip.AddLine = function(_, l) lines[#lines + 1] = l end
    bear._s.OnEnter(bear)
    GameTooltip.AddLine = nil
    local all = table.concat(lines, "|")
    eq(all:find("1 mail with items or gold runs out within 3 days, the first in 6 hours.", 1, true) ~= nil, true, all)
    eq(all:find("Last seen 2 days ago.", 1, true) ~= nil, true, all)
    -- taking the name off the list forgets the note
    bear._s.OnClick(bear, "RightButton")
    eq(ns.db.mail["Bear Minimum"], nil)
end)
test("expiry: the setting goes round", function()
    SlashCmdList.POSTMANN("")
    local w = ns.settingsWindow
    eq(w.expire.text:GetText(), "Warn about mail: 3 days before")
    w.expire._s.OnClick()
    eq(ns.db.expireDays, 7) eq(w.expire.text:GetText(), "Warn about mail: 7 days before")
    w.expire._s.OnClick()
    eq(w.expire.text:GetText(), "Warn about mail: off")
    w.expire._s.OnClick()
    eq(w.expire.text:GetText(), "Warn about mail: 1 day before")
end)

test("expiry: /pm mailtest warns about mail with plenty of time left", function()
    fresh({ chars = { ["Bear Minimum"] = {} }, mail = { ["Bear Minimum"] = { at = 0, ends = { 28 * DAY } } } })
    advance(10)
    eq(#out, 0, "nothing within 3 days")
    SlashCmdList.POSTMANN("mailtest")
    eq(said("Mail running out on Bear Minimum (1 mail, first in 27 days)."), true)
    open()
    eq(ns.rowFrames[2].text:GetText(), "Bear Minimum  |cffff5a4d27d|r")
    eq(ns.db.expireDays, 3, "the setting is kept")
    SlashCmdList.POSTMANN("mailtest")
    eq(ns.rowFrames[2].text:GetText(), "Bear Minimum")
    out = {}
    fresh({})
    SlashCmdList.POSTMANN("mailtest")
    eq(said("no mail with items or gold is noted yet"), true)
end)

-- The title of the tooltip that f opens, and its lines
local function tip(f)
    local lines, title = {}, nil
    GameTooltip.SetText = function(_, s) title, lines = s, {} end
    GameTooltip.AddLine = function(_, s) lines[#lines + 1] = s end
    GameTooltip.AddDoubleLine = function(_, a, b) lines[#lines + 1] = a .. "=" .. b end
    GameTooltip.SetHyperlink = function(_, s) title, lines = s, {} end
    GameTooltip.IsOwned = function() return true end
    GameTooltip:Show()
    local ok, e = pcall(f)
    for _, k in ipairs({ "SetText", "AddLine", "AddDoubleLine", "SetHyperlink", "IsOwned" }) do GameTooltip[k] = nil end
    if not ok then error(e, 0) end
    return title, table.concat(lines, "|")
end
test("tooltips: who a character is, then the controls", function()
    fresh({ chars = { ["Bear Minimum"] = { class = "MAGE" } } })
    open()
    local row = ns.rowFrames[2]
    local title, text = tip(function() row._s.OnEnter(row) end)
    eq(title, "Bear Minimum")
    eq(text, "Mage, one of your characters.|Click=send to this character|Right-click=take it off the list")
    GUILDCLASS = "PRIEST"
    ns.rosterEvents._s.OnEvent()
    eq(ns.WhoIs("Guild Mate"), "Priest, in your guild.")
    GUILDCLASS = nil
    eq(ns.WhoIs("Un Known"), nil)
end)
test("tooltips: many controls wait for Shift", function()
    local g = ns.NewGroup("Cloth")
    ns.AddToGroup(g, 7)
    ns.ToggleGroups()
    ns.groupRows[1]._s.OnClick(ns.groupRows[1], "LeftButton")
    local row = ns.itemRows[1]
    local _, text = tip(function() row._s.OnEnter(row) end)
    eq(text, "Hold Shift for controls")
    SHIFT = true
    _, text = tip(function() ns.shiftEvents._s.OnEvent(nil, "MODIFIER_STATE_CHANGED", "LSHIFT") end)
    eq(text:find("Drag=move it to another group|Ctrl or Shift and drag=copy it", 1, true), 1)
    -- once the mouse has left, Shift does nothing
    row._s.OnLeave(row)
    local title = tip(function() ns.shiftEvents._s.OnEvent(nil, "MODIFIER_STATE_CHANGED", "LSHIFT") end)
    eq(title, nil)
end)
test("tooltips: the row under the mouse after scrolling", function()
    for i = 1, 20 do ns.ToggleFavorite("Name " .. string.char(64 + i)) end
    open()
    local row = ns.rowFrames[3]
    local was = row.row.name
    row.mouse = true
    local title = tip(function() ns.panel._s.OnMouseWheel(nil, -1) end)
    eq(title, row.row.name)
    eq(title ~= was, true, "it moved")
end)
test("lists: space above a heading, and the end can be reached", function()
    local rows, at = {}, {}
    for i = 1, 6 do
        rows[i] = CreateFrame("Frame")
        rows[i].SetPoint = function(_, p, _, y) if p == "TOPLEFT" then at[i] = y end end
    end
    local list = { { header = "A" }, { name = "1" }, { name = "2" }, { header = "B" }, { name = "3" } }
    local offset, used = ns.LayRows(rows, list, 0, 106, 6)
    eq(offset, 0) eq(used, 106)
    eq(at[1], -6) eq(at[3], -46) eq(at[4], -72, "6 more") eq(at[5], -92)
    eq(rows[6]:IsShown(), false)
    -- too low for all of it: scrolling stops where the last one is seen
    offset = ns.LayRows(rows, list, 99, 100, 6)
    eq(offset, 1) eq(rows[4].row.name, "3")
    ns.LayRows(rows, list, 0, 100, 6)
    eq(rows[5]:IsShown(), false, "no room")
    eq(ns.LayRows(rows, {}, 3, 100, 6), 0)
end)
test("buttons: off when there is nothing to do, and the open page is marked", function()
    stacks(2, 7)
    local g = ns.NewGroup("Cloth")
    ns.AddToGroup(g, 7)
    open() write("Perry Porter")
    ns.RefreshPanel()
    local p = ns.panel
    eq(p.fill.off, true) eq(p.post.off, true) eq(p.add.off, false)
    ns.Tick("Perry Porter", g.id)
    ns.QueueAdd("Perry Porter", 7)
    ns.ToggleFavorite("Perry Porter")
    ns.RefreshPanel()
    eq(p.fill.off, false) eq(p.post.off, false) eq(p.add.off, true)
    p.groups._s.OnClick()
    eq(p.groups.picked, true) eq(p.add.off, false, "Edit groups")
    ns.ToggleSettings()
    local tabs = ns.settingsWindow.tabs
    eq(tabs.names.picked, true) eq(tabs.never.picked, false)
    tabs.never._s.OnClick()
    eq(tabs.names.picked, false) eq(tabs.never.picked, true)
end)
test("buttons: Clear, From groups and Export stay, but grey", function()
    stacks(1, 7)
    ns.ToggleFavorite("Perry Porter")
    ns.ToggleQueue()
    local w = ns.queueWindow
    eq(w.fromGroups.off, true) eq(w.clear.off, true) eq(w.clear:IsShown(), true)
    ns.queueNames[2]._s.OnClick(ns.queueNames[2], "LeftButton")
    eq(w.fromGroups.off, false)
    w.clear._s.OnClick()
    eq(said("there is nothing to clear"), true) eq(w.clear.text:GetText(), "Clear")
    click(0, 1)
    eq(w.clear.off, false)
    ns.ToggleGroups()
    local g = ns.groupsWindow
    eq(g.export:IsShown(), true) eq(g.export.off, true)
    g.new._s.OnClick()
    eq(g.export.off, false)
end)
test("mailboxes: what each character has", function()
    inbox = {
        { from = "Perry Porter", subject = "cloth", money = 12300, days = 20, items = { { 7, 20 }, { 7, 5 }, 8 } },
        { from = "Someone", subject = "cod", cod = 100, days = 2, items = { { 9, 1 } } },
        { from = "Someone", subject = "gone soon", days = 0.5 },
    }
    LATER = 4
    openInbox()
    ns.inboxGold._s.OnEvent(ns.inboxGold, "MAIL_INBOX_UPDATE") advance(1)
    InboxFrame:Hide()
    local db = PostmannDB
    -- on another character, away from a mailbox
    fresh(db)
    ns.db.chars["Bear Minimum"] = { class = "MAGE" }
    ME, ME2 = "Bear", "Minimum"
    ns.Login()
    SlashCmdList.POSTMANN("mail")
    local names, rows, w = ns.mailboxNames, ns.mailboxRows, ns.mailboxWindow
    eq(w:IsShown(), true)
    eq(names[1].text:GetText(), "Bear Minimum") eq(names[1].count:GetText(), "-")
    eq(w.help:GetText(), "Open the mailbox on Bear Minimum once, and its mail shows up here.")
    eq(names[2].count:GetText(), 3)
    names[2]._s.OnClick()
    eq(w.help:IsShown(), false)
    local t = {}
    for _, r in ipairs(rows) do
        if r:IsShown() then t[#t + 1] = r.text:GetText() .. ":" .. tostring(r.count:GetText()) end
    end
    eq(table.concat(t, "|"), "cloth:20d|1g 23s:|Linen:20|Linen:5|Hide:1|cod:2d|COD: costs 1s:|Item 9:1|gone soon:12h")
    eq(w.status:GetText(), "3 mails, 1g 23s. Seen just now. 4 more didn't fit in the inbox.")
    local title, text = tip(function() rows[1]._s.OnEnter(rows[1]) end)
    eq(title, "cloth") eq(text, "From Perry Porter.|Runs out in 20 days.")
    -- every mailbox at once
    w.search:SetText("lin")
    eq(rows[1].text:GetText(), "Brave Miller")
    eq(rows[2].text:GetText(), "Linen") eq(rows[2].count:GetText(), 25)
    eq(rows[3]:IsShown(), false)
    w.search:SetText("zzz")
    eq(w.help:GetText(), "No mailbox has an item with that name.")
    -- mail that has run out is not shown
    eq(#ns.MailboxRows("Brave Miller", clock + 86400), 8)
    eq(#ns.MailboxRows("Brave Miller", clock + 40 * 86400), 0)
    SlashCmdList.POSTMANN("mail")
    eq(w:IsShown(), false)
end)
test("tooltips: lines under an item stay when the game builds it again", function()
    local build
    Enum = { TooltipDataType = { Item = 0 } }
    TooltipDataProcessor = { AddTooltipPostCall = function(_, f) build = f end }
    local ok, e = pcall(function()
        ns.db.mail["Brave Miller"] = { at = 0, mails = { { from = "Perry Porter", subject = "s", items = { { id = 7, count = 1 } } } } }
        ns.ToggleMailboxes()
        local row = ns.mailboxRows[2]
        local lines = 0
        GameTooltip.IsOwned = function(_, f) return f == row end
        GameTooltip.AddLine = function(_, s) if s == "From Perry Porter." then lines = lines + 1 end end
        GameTooltip.SetHyperlink = function() lines = 0 build(GameTooltip) end
        row._s.OnEnter(row)
        eq(lines, 1, "once, not twice")
        lines = 0
        build(GameTooltip)
        eq(lines, 1, "built again")
        build(obj())
        eq(lines, 1, "another tooltip")
        row._s.OnLeave(row)
        build(GameTooltip)
        eq(lines, 1, "after the mouse has left")
    end)
    Enum, TooltipDataProcessor = nil, nil
    GameTooltip.IsOwned, GameTooltip.AddLine, GameTooltip.SetHyperlink = nil, nil, nil
    if not ok then error(e, 0) end
end)
test("mailboxes: a note from before the mails were saved, and a name taken off", function()
    fresh({ chars = { ["Bear Minimum"] = {} }, mail = { ["Bear Minimum"] = { at = 0, ends = { 20 * 86400 } } } })
    eq(ns.MailboxRows("Bear Minimum"), nil)
    ns.ToggleMailboxes()
    eq(ns.mailboxNames[2]:IsShown(), true)
    ns.Remove("char", "Bear Minimum")
    eq(ns.mailboxNames[2]:IsShown(), false)
end)
test("mailboxes: the tab beside the inbox", function()
    openInbox()
    eq(ns.mailboxesTab:IsShown(), true)
    ns.mailboxesTab._s.OnClick()
    eq(ns.mailboxWindow:IsShown(), true)
    ns.mailItemsTab._s.OnClick()
    eq(ns.mailboxesTab:IsShown(), false, "the list is there")
    InboxFrame:Hide()
    eq(ns.mailboxesTab:IsShown(), false)
    eq(ns.mailboxWindow:IsShown(), true, "stays open")
end)
test("buttons: a row ends where the list above it ends", function()
    for n = 1, 3 do
        local left, width
        for i = 1, n do
            local b = CreateFrame("Button")
            b.SetWidth = function(_, w) width = w end
            b.SetPoint = function(_, _, x) left = x end
            ns.InRow(b, i, n, 14, 12, 252)
            if i == 1 then eq(left, 14) end
        end
        eq(math.abs(left + width - 266) < 0.001, true)
    end
end)

io.write(passed .. " passed, " .. failed .. " failed\n")
FAILED = failed > 0
