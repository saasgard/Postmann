-- Postmann - Rules.lua
-- Item categories, what is never mailed, and the warning for a name you haven't mailed before.

local ADDON, ns = ...

---------------------------------------------------------------------------
-- Categories: the game's own item class and subclass, as in the auction house ("7:5" is Trade Goods, Cloth)
---------------------------------------------------------------------------
function ns.KindOf(itemID)
    local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(itemID)
    if not class or not sub then return nil end
    return class .. ":" .. sub
end

function ns.KindName(kind)
    local class, sub = kind:match("^(%d+):(%d+)$")
    class, sub = tonumber(class), tonumber(sub)
    local name = class and C_Item.GetItemSubClassInfo and C_Item.GetItemSubClassInfo(class, sub)
    if not name or name == "" then return kind end
    -- "Leather" is a trade good and an armor type
    if (class == 2 or class == 4) and C_Item.GetItemClassInfo then
        local group = C_Item.GetItemClassInfo(class)
        if group then name = name .. " (" .. group .. ")" end
    end
    return name
end

local function LinkName(link, itemID)
    return link:match("%[(.-)%]") or tostring(itemID)
end

-- Sorted { id =, text = } from { [id] = text }
local function Sorted(t)
    local list = {}
    for id, text in pairs(t) do list[#list + 1] = { id = id, text = tostring(text) } end
    table.sort(list, function(a, b)
        if a.text ~= b.text then return a.text < b.text end
        return tostring(a.id) < tostring(b.id)
    end)
    return list
end

---------------------------------------------------------------------------
-- Never mail
---------------------------------------------------------------------------
function ns.IsNever(itemID) return ns.db.never[itemID] ~= nil end

function ns.ToggleNever(itemID, link)
    if ns.db.never[itemID] then
        ns.db.never[itemID] = nil
        ns.Print(("%s can be mailed again."):format(link))
    else
        ns.db.never[itemID] = LinkName(link, itemID)
        ns.Print(("%s is on your never-mail list now."):format(link))
    end
    ns.RefreshPanel()
    ns.RefreshSettings()
end

function ns.NeverRows()
    local rows = {}
    for _, e in ipairs(Sorted(ns.db.never)) do
        rows[#rows + 1] = { text = e.text, remove = function() ns.db.never[e.id] = nil end }
    end
    return rows
end

---------------------------------------------------------------------------
-- New names. Nothing of the game's is changed: a clear frame lies over the Send button until you have
-- clicked it once, so the second click is the game's own.
---------------------------------------------------------------------------
local guard, armed, guild

-- [key] = the class ("MAGE"), or true when the roster doesn't say. Read again when the roster changes.
local function GuildNames()
    if guild then return guild end
    guild = {}
    if IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo then
        for i = 1, GetNumGuildMembers() or 0 do
            local name, _, _, _, _, _, _, _, _, _, class = GetGuildRosterInfo(i)
            if not ns.IsSecret(name) and type(name) == "string" then
                -- the roster writes Name-Realm. Retail keeps the realm, Forever names have none.
                local key = ns.Key(ns.Realms() and ns.Name(name) or name:match("^([^%-]+)"))
                if ns.IsSecret(class) or type(class) ~= "string" or class == "" then class = nil end
                if key then guild[key] = class or true end
            end
        end
    end
    return guild
end

local roster = CreateFrame("Frame")
ns.rosterEvents = roster
roster:RegisterEvent("GUILD_ROSTER_UPDATE")
roster:SetScript("OnEvent", function()
    guild = nil
    if ns.RefreshPanel then ns.RefreshPanel() end
end)

-- The class of a name: your own characters, then the guild, then what the guild said before. nil when unknown.
function ns.ClassOf(name)
    local char = ns.db.chars[name]
    if char and char.class then return char.class end
    local key = ns.Key(name)
    if not key then return nil end
    local class = GuildNames()[key]
    if type(class) == "string" then
        -- remembered, so the color stays when they leave or the roster isn't loaded yet
        ns.db.classes[key] = class
        return class
    end
    return ns.db.classes[key]
end

-- What is known about a name, for its tooltip: "Mage, one of your characters." nil when nothing is.
function ns.WhoIs(name)
    local key, parts = ns.Key(name), {}
    if not key then return nil end
    local class = ns.ClassOf(name)
    if class then
        parts[1] = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]
            or class:sub(1, 1) .. class:sub(2):lower()
    end
    local mine
    for n in pairs(ns.db.chars) do mine = mine or ns.Key(n) == key end
    if mine then
        parts[#parts + 1] = "one of your characters"
    elseif GuildNames()[key] then
        parts[#parts + 1] = "in your guild"
    end
    if #parts == 0 then return nil end
    local text = table.concat(parts, ", ")
    return text:sub(1, 1):upper() .. text:sub(2) .. "."
end

function ns.IsNewName(name)
    local key = ns.Key(name)
    if not key or ns.db.known[key] or ns.IsFavorite(name) or GuildNames()[key] then return false end
    for n in pairs(ns.db.chars) do
        if ns.Key(n) == key then return false end
    end
    for _, n in ipairs(ns.db.recent) do
        if ns.Key(n) == key then return false end
    end
    return true
end

function ns.LearnName(name)
    local key = ns.Key(name)
    if key then ns.db.known[key] = true end
end

local function Warn()
    local name = ns.Recipient()
    armed = ns.Key(name)
    ns.RefreshGuard()
    if name then
        ns.Print(("you haven't mailed %s before. Check the name, then press Send again."):format(name))
        if PlaySound and SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION then PlaySound(SOUNDKIT.IG_MAINMENU_OPTION) end
    end
end

function ns.RefreshGuard()
    if not SendMailMailButton then return end
    local name = ns.OnSendTab() and ns.db.warn and ns.Recipient()
    local key = name and ns.Key(name)
    if armed and armed ~= key then armed = nil end
    local show = key ~= nil and key ~= false and armed ~= key and ns.IsNewName(name)
    if show and not guard then
        guard = CreateFrame("Button", nil, UIParent)
        ns.guard = guard
        guard:SetAllPoints(SendMailMailButton)
        guard:SetFrameStrata("HIGH")
        guard:SetScript("OnClick", Warn)
    end
    if guard then guard:SetShown(show and true or false) end
end

-- The Send tab was opened or closed
function ns.ResetGuard()
    armed, guild = nil, nil
    ns.RefreshGuard()
end
