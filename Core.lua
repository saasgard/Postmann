-- Postmann - Core.lua
-- Settings, names, the recipient list and keeping the recipient.

local ADDON, ns = ...

local MAX_RECENT = 15

-- Three clicks with the right button for three things: all of an item, all of its category, never mail.
-- You choose the first two, the third is the one left.
ns.CLICKS = {
    { key = "alt",     label = "Alt + right-click",        alt = true },
    { key = "ctrl",    label = "Ctrl + right-click",       ctrl = true },
    { key = "ctrlalt", label = "Ctrl + Alt + right-click", ctrl = true, alt = true },
}

local DEFAULTS = { keep = true, warn = true, inboxTicks = true, goldSubject = true, expireDays = 3, skin = "game", clickItem = "alt", clickKind = "ctrl" }

function ns.Print(msg) print("|cffffd100Postmann:|r " .. msg) end

-- Esc closes the frame with this name, together with the game's own windows
function ns.CloseOnEsc(name)
    if type(UISpecialFrames) ~= "table" then return end
    for _, n in ipairs(UISpecialFrames) do
        if n == name then return end
    end
    table.insert(UISpecialFrames, name)
end

function ns.IsSecret(v) return issecretvalue ~= nil and issecretvalue(v) and true or false end

---------------------------------------------------------------------------
-- Names. On Forever characters have two names with a space ("Brave Miller"): never split them.
-- On Retail a name is Name-Realm; see ns.Name and ns.Short below.
---------------------------------------------------------------------------
-- Text without spaces around it and with single spaces inside; nil when empty or unreadable
function ns.Clean(name)
    if ns.IsSecret(name) or type(name) ~= "string" then return nil end
    name = name:gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    if name == "" then return nil end
    return name
end

-- For comparing. Only A-Z is lowered: string.lower breaks accented and Cyrillic letters.
function ns.Key(name)
    name = ns.Clean(name)
    return name and (name:gsub("[A-Z]", function(c) return c:lower() end))
end

function ns.Same(a, b)
    local x = ns.Key(a)
    return x ~= nil and x == ns.Key(b)
end

-- Retail names belong to a realm, Forever names don't. Told apart the way TradeSkillMaster does it.
-- Forever wins every doubt: its own project ID, or a second name on your character, means no realms.
function ns.Realms()
    if WOW_PROJECT_CAMELOT ~= nil and WOW_PROJECT_ID == WOW_PROJECT_CAMELOT then return false end
    if UnitName then
        local _, second = UnitName("player")
        if not ns.IsSecret(second) and type(second) == "string" and second ~= "" then return false end
    end
    return WOW_PROJECT_ID ~= nil and WOW_PROJECT_MAINLINE ~= nil and WOW_PROJECT_ID == WOW_PROJECT_MAINLINE
end

-- Your realm as it is written in a full name: no spaces or dashes ("Argent Dawn" is "ArgentDawn")
function ns.MyRealm()
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if ns.IsSecret(realm) or type(realm) ~= "string" or realm == "" then
        realm = GetRealmName and GetRealmName()
    end
    if ns.IsSecret(realm) or type(realm) ~= "string" then return nil end
    realm = realm:gsub("[%s%-]", "")
    return realm ~= "" and realm or nil
end

-- A name as Postmann keeps it. On Retail always Name-Realm, with your realm when none is written.
-- On Forever the name as written, with its two parts.
function ns.Name(name)
    name = ns.Clean(name)
    if not name or not ns.Realms() then return name end
    local base, realm = name:match("^([^%-]*)%-(.*)$")
    base = (base or name):gsub("%s", "")
    realm = realm and realm:gsub("[%s%-]", "") or ""
    if base == "" then return nil end
    if realm == "" then realm = ns.MyRealm() end
    return realm and (base .. "-" .. realm) or base
end

-- A name to show or to write in the To field: without the realm when it is yours
function ns.Short(name)
    if not name or not ns.Realms() then return name end
    local base, realm = name:match("^([^%-]*)%-(.*)$")
    if base and base ~= "" and ns.Key(realm) == ns.Key(ns.MyRealm()) then return base end
    return name
end

-- Whether mail can reach this name: on Retail only your own realm and the realms connected to it.
-- GetAutoCompleteRealms lists the connected ones (yours too), and is empty when there are none.
function ns.Mailable(name)
    if not name or not ns.Realms() then return true end
    local realm = name:match("%-(.+)$")
    local mine = ns.MyRealm()
    if not realm or not mine then return true end
    local key = ns.Key(realm)
    if key == ns.Key(mine) then return true end
    local list = GetAutoCompleteRealms and GetAutoCompleteRealms()
        or C_AutoComplete and C_AutoComplete.GetAutoCompleteRealms and C_AutoComplete.GetAutoCompleteRealms()
    for _, r in ipairs(type(list) == "table" and list or {}) do
        if not ns.IsSecret(r) and type(r) == "string" and ns.Key((r:gsub("[%s%-]", ""))) == key then return true end
    end
    return false
end

function ns.PlayerName()
    local first, second = UnitName("player")
    if ns.IsSecret(first) or ns.IsSecret(second) then return nil end
    if ns.Realms() then return ns.Name(first) end
    if first and second and second ~= "" then first = first .. " " .. second end
    return ns.Clean(first)
end

-- Names saved on Retail before realms were kept. Their realm is unknown, so it is not guessed:
-- the character list is cleared once, and each character adds itself with its realm at login.
-- (1.4.0 test builds gave them all the realm of the character you logged in on, which was wrong.)
local REALM_NAMES = 2
local function AddRealms(db)
    if not ns.Realms() or not ns.MyRealm() or db.realmNames == REALM_NAMES then return end
    db.realmNames = REALM_NAMES
    db.chars = {}
end

---------------------------------------------------------------------------
-- Saved settings
---------------------------------------------------------------------------
function ns.Load()
    PostmannDB = type(PostmannDB) == "table" and PostmannDB or {}
    local db = PostmannDB
    for k, v in pairs(DEFAULTS) do
        if db[k] == nil then db[k] = v end
    end
    db.click = nil   -- one click for everything, up to 0.2
    for _, k in ipairs({ "favorites", "chars", "recent", "last", "known", "never", "groups", "active", "queue", "classes", "amounts", "mail" }) do
        if type(db[k]) ~= "table" then db[k] = {} end
    end
    ns.db = db
    if not ns.Click(db.clickItem) or not ns.Click(db.clickKind) or db.clickItem == db.clickKind then
        db.clickItem, db.clickKind = DEFAULTS.clickItem, DEFAULTS.clickKind
    end
    ns.MoveRules()
    ns.RepairGroups()
    ns.RepairQueue()
end

function ns.Click(key)
    for _, c in ipairs(ns.CLICKS) do
        if c.key == key then return c end
    end
end

-- The click for "item", "kind" or "never"
function ns.ClickFor(action)
    if action == "item" then return ns.Click(ns.db.clickItem) end
    if action == "kind" then return ns.Click(ns.db.clickKind) end
    for _, c in ipairs(ns.CLICKS) do
        if c.key ~= ns.db.clickItem and c.key ~= ns.db.clickKind then return c end
    end
end

-- Give an action the next click; the one that had it takes the old one
function ns.NextClick(action)
    local old = ns.ClickFor(action).key
    local at
    for i, c in ipairs(ns.CLICKS) do
        if c.key == old then at = i end
    end
    local new = ns.CLICKS[at % #ns.CLICKS + 1].key
    local mine = action == "item" and "clickItem" or "clickKind"
    local other = action == "item" and "clickKind" or "clickItem"
    if ns.db[other] == new then ns.db[other] = old end
    ns.db[mine] = new
end

function ns.Login()
    AddRealms(ns.db)
    ns.me = ns.PlayerName()
    if not ns.me then return end
    local _, class = UnitClass("player")
    local faction = UnitFactionGroup("player")
    ns.faction = faction
    ns.db.chars[ns.me] = { class = class, faction = faction }
    ns.RemindLater()
end

---------------------------------------------------------------------------
-- Recipients
---------------------------------------------------------------------------
local function Find(list, name)
    for i, n in ipairs(list) do
        if ns.Same(n, name) then return i end
    end
end

function ns.IsFavorite(name) return Find(ns.db.favorites, name) ~= nil end

-- The spelling already in a list, else the name as given
function ns.Known(name)
    for n in pairs(ns.db.chars) do
        if ns.Same(n, name) then return n end
    end
    for _, list in ipairs({ ns.db.favorites, ns.db.recent }) do
        local i = Find(list, name)
        if i then return list[i] end
    end
    return ns.Name(name)
end

function ns.AddRecent(name)
    name = ns.Known(name)
    if not name then return end
    local recent = ns.db.recent
    local i = Find(recent, name)
    if i then table.remove(recent, i) end
    table.insert(recent, 1, name)
    while #recent > MAX_RECENT do table.remove(recent) end
end

function ns.ToggleFavorite(name)
    name = ns.Known(name)
    if not name then return end
    local i = Find(ns.db.favorites, name)
    if i then
        table.remove(ns.db.favorites, i)
        ns.AddRecent(name)   -- still one click away after a slip
    else
        table.insert(ns.db.favorites, name)
        table.sort(ns.db.favorites, function(a, b) return ns.Key(a) < ns.Key(b) end)
    end
end

-- Take a name out of the list it is shown in
function ns.Remove(kind, name)
    if kind == "char" then
        for n in pairs(ns.db.chars) do
            if ns.Same(n, name) then
                ns.db.chars[n] = nil
                break
            end
        end
        ns.ForgetMailNote(name)
    end
    local list = kind == "favorite" and ns.db.favorites or kind == "recent" and ns.db.recent
    local i = list and Find(list, name)
    if i then table.remove(list, i) end
end

-- The rows of the list: { header = text } or { name =, kind =, class = }. A name is shown once.
function ns.Rows()
    local rows, seen = {}, {}
    if ns.me then seen[ns.Key(ns.me)] = true end
    local function Section(title, kind, names)
        local headed
        for _, name in ipairs(names) do
            local key = ns.Key(name)
            -- names on realms you can't mail from here are hidden, not forgotten
            if key and not seen[key] and ns.Mailable(name) then
                seen[key] = true
                if not headed then
                    headed = true
                    rows[#rows + 1] = { header = title }
                end
                rows[#rows + 1] = { name = name, kind = kind, class = ns.ClassOf(name) }
            end
        end
    end
    local mine = {}
    for name, info in pairs(ns.db.chars) do
        if not info.faction or not ns.faction or info.faction == ns.faction then mine[#mine + 1] = name end
    end
    table.sort(mine, function(a, b) return ns.Key(a) < ns.Key(b) end)
    Section("Favorites", "favorite", ns.db.favorites)
    Section("My characters", "char", mine)
    Section("Recent", "recent", ns.db.recent)
    return rows
end

---------------------------------------------------------------------------
-- The To: field
---------------------------------------------------------------------------
-- IsVisible, not IsShown: closing the mailbox on the Send tab leaves SendMailFrame "shown"
function ns.OnSendTab() return SendMailFrame ~= nil and SendMailFrame:IsVisible() and true or false end

function ns.Recipient()
    return SendMailNameEditBox and ns.Name(SendMailNameEditBox:GetText()) or nil
end

function ns.SetRecipient(name)
    if not (ns.OnSendTab() and SendMailNameEditBox) then return end
    SendMailNameEditBox:SetText(ns.Short(name))
    -- so your next key press moves your character instead of changing the name
    SendMailNameEditBox:ClearFocus()
end

-- Put the name back, unless something is written there already (a reply, or another addon)
function ns.Restore(name)
    if name and ns.OnSendTab() and not ns.Recipient() then ns.SetRecipient(name) end
end

function ns.LastRecipient()
    if ns.db.keep and ns.me then return ns.db.last[ns.me] end
end

function ns.OnSendMail(target)
    ns.sending = ns.Name(target)
    ns.sendingReply = SendMailFrame ~= nil and SendMailFrame.sendMode == "reply"
    ns.QueueSending(ns.sending)
end

function ns.OnSent()
    local name, reply = ns.sending, ns.sendingReply
    ns.sending = nil
    if not name then return end
    ns.AddRecent(name)
    ns.LearnName(name)
    name = ns.Known(name)
    if not reply and ns.me then ns.db.last[ns.me] = name end
    ns.QueueSent(name)
    ns.RefreshPanel()
    ns.RefreshQueue()
    if reply then return end
    local more = ns.AttachSent(name)
    ns.QueueGoOn(name, more)
    -- the game empties the field on this same event, so wait until it is done
    C_Timer.After(0, function()
        if more or ns.db.keep then ns.Restore(name) end
    end)
end

function ns.OnSendTabShown()
    ns.ResetGuard()
    ns.ShowPanel(true)
    C_Timer.After(0, function() ns.Restore(ns.LastRecipient()) end)
end

function ns.OnSendTabHidden()
    ns.SubjectReset()
    ns.ResetGuard()
    ns.ShowPanel(false)
    ns.AttachStop()
    ns.QueueStop()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
function ns.Hook()
    if ns.hooked or not SendMailFrame then return end
    ns.hooked = true
    SendMailFrame:HookScript("OnShow", ns.OnSendTabShown)
    SendMailFrame:HookScript("OnHide", ns.OnSendTabHidden)
    SendMailNameEditBox:HookScript("OnTextChanged", function()
        ns.RefreshGuard()
        ns.RefreshPanel()
    end)
    hooksecurefunc("SendMail", ns.OnSendMail)
    hooksecurefunc("HandleModifiedItemClick", ns.OnItemClick)
    ns.HookSubject()
    ns.HookInbox()
end

local events = CreateFrame("Frame")
ns.events = events
for _, e in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "MAIL_SHOW", "MAIL_SEND_SUCCESS", "MAIL_FAILED",
                     "ADDON_ACTION_FORBIDDEN", "ADDON_ACTION_BLOCKED" }) do
    events:RegisterEvent(e)
end
events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 == ADDON then ns.Load() end
    elseif event == "PLAYER_LOGIN" then
        ns.Login()
        ns.Hook()
    elseif event == "MAIL_SHOW" then
        ns.Hook()
    elseif event == "MAIL_SEND_SUCCESS" then
        ns.OnSent()
    elseif event == "MAIL_FAILED" then
        ns.sending = nil
        ns.QueueFailed()
    elseif arg1 == ADDON then
        ns.Print(("the game blocked %s. Please report this."):format(tostring(arg2)))
    end
end)

SLASH_POSTMANN1, SLASH_POSTMANN2 = "/pm", "/postmann"
SlashCmdList.POSTMANN = function(msg)
    if ns.Key(msg) == "reset" then
        ns.db.pos, ns.db.collapsed = nil, nil
        ns.PlacePanel()
        ns.RefreshPanel()
        ns.Print("the list is back beside the mail window.")
    elseif ns.Key(msg) == "groups" then
        ns.ToggleGroups()
    elseif ns.Key(msg) == "queue" then
        ns.ToggleQueue()
    elseif ns.Key(msg) == "mail" then
        ns.ToggleMailboxes()
    elseif ns.Key(msg) == "mailtest" then
        ns.MailTest()
    elseif ns.Clean(msg) and ns.Key(msg) ~= "settings" then
        ns.Print("/pm opens the settings, /pm groups opens your groups, /pm queue opens the queue, /pm mail shows the mailboxes of your characters, /pm reset moves the list back beside the mail window.")
    else
        ns.ToggleSettings()
    end
end
