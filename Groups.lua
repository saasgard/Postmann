-- Postmann - Groups.lua
-- Named groups of items, which of them are ticked for whom, and import and export by item ID.
-- A group: { id =, name =, items = { [itemID] = name or true }, parent =, folded = }
-- parent is the id of the group it is a subgroup of. There are two levels: a subgroup has no subgroups.

local ADDON, ns = ...

---------------------------------------------------------------------------
-- Groups
---------------------------------------------------------------------------
-- All groups, each followed by its subgroups
function ns.Groups()
    local byId = {}
    for _, g in ipairs(ns.db.groups) do byId[g.id] = g end
    local function Root(g) return g.parent and byId[g.parent] or g end
    table.sort(ns.db.groups, function(a, b)
        local ra, rb = Root(a), Root(b)
        if ra ~= rb then
            local x, y = ns.Key(ra.name) or "", ns.Key(rb.name) or ""
            if x ~= y then return x < y end
            return ra.id < rb.id
        end
        if a == ra or b == rb then return a == ra and b ~= rb end
        local x, y = ns.Key(a.name) or "", ns.Key(b.name) or ""
        if x ~= y then return x < y end
        return a.id < b.id
    end)
    return ns.db.groups
end

function ns.Group(id)
    for _, g in ipairs(ns.db.groups) do
        if g.id == id then return g end
    end
end

function ns.Subgroups(g)
    local list = {}
    for _, s in ipairs(ns.Groups()) do
        if s.parent == g.id then list[#list + 1] = s end
    end
    return list
end

-- Without the subgroups of folded groups
function ns.VisibleGroups()
    local folded, list = {}, {}
    for _, g in ipairs(ns.Groups()) do
        if g.folded and not g.parent then folded[g.id] = true end
    end
    for _, g in ipairs(ns.Groups()) do
        if not (g.parent and folded[g.parent]) then list[#list + 1] = g end
    end
    return list
end

function ns.HasSubgroups()
    for _, g in ipairs(ns.db.groups) do
        if g.parent then return true end
    end
    return false
end

-- "Leatherworking > Leather"
function ns.GroupPath(g)
    local p = g.parent and ns.Group(g.parent)
    return p and p.name .. " > " .. g.name or g.name
end

-- Names are told apart among the groups in the same place
local function FreeName(name, parent)
    local n, try = 1, name
    local function Taken(s)
        for _, g in ipairs(ns.db.groups) do
            if g.parent == parent and ns.Same(g.name, s) then return true end
        end
    end
    while Taken(try) do
        n = n + 1
        try = name .. " " .. n
    end
    return try
end

-- under: make it a subgroup of this one (or beside it, when that is a subgroup itself)
function ns.NewGroup(name, under)
    local top = 0
    for _, g in ipairs(ns.db.groups) do top = math.max(top, g.id) end
    local parent = under and (under.parent or under.id) or nil
    local g = { id = top + 1, name = FreeName(ns.Clean(name) or (parent and "New subgroup" or "New group"), parent),
                items = {}, parent = parent }
    -- who gets the whole group gets its new subgroup too
    local whole = {}
    if parent then
        local p = ns.Group(parent)
        for key in pairs(ns.db.active) do
            if ns.TickState(key, p) == "all" then whole[#whole + 1] = key end
        end
        p.folded = nil
    end
    table.insert(ns.db.groups, g)
    for _, key in ipairs(whole) do ns.db.active[key][g.id] = true end
    return g
end

-- Put a group under another one, or on its own (under = nil). Returns false and why not.
function ns.PutUnder(g, under)
    local target = under and under.parent and ns.Group(under.parent) or under
    if target == g then return false end
    if (target and target.id or nil) == g.parent then return false end
    if target and #ns.Subgroups(g) > 0 then
        return false, ("%s has subgroups of its own, so it can't be put under %s."):format(g.name, target.name)
    end
    local parent = target and target.id or nil
    g.name = FreeName(g.name, parent)
    g.parent = parent
    if target then target.folded = nil end
    return true
end

function ns.Fold(g) g.folded = not g.folded or nil end

function ns.RenameGroup(g, name)
    name = ns.Clean(name)
    if name then g.name = name end
end

-- Its subgroups go with it. Returns how many groups went.
function ns.DeleteGroup(id)
    local n = 0
    for i = #ns.db.groups, 1, -1 do
        local g = ns.db.groups[i]
        if g.id == id or g.parent == id then
            table.remove(ns.db.groups, i)
            n = n + 1
            -- a new group can get the same number: it must not be ticked already
            for key, ticked in pairs(ns.db.active) do
                ticked[g.id] = nil
                if next(ticked) == nil then ns.db.active[key] = nil end
            end
        end
    end
    return n
end

function ns.GroupSize(g)
    local n = 0
    for _ in pairs(g.items) do n = n + 1 end
    return n
end

-- Everything in a group and its subgroups, each item once
function ns.TreeItems(g)
    local all = {}
    for id in pairs(g.items) do all[id] = true end
    for _, s in ipairs(ns.db.groups) do
        if s.parent == g.id then
            for id in pairs(s.items) do all[id] = true end
        end
    end
    return all
end

function ns.TreeSize(g)
    local n = 0
    for _ in pairs(ns.TreeItems(g)) do n = n + 1 end
    return n
end

function ns.ItemName(itemID, saved)
    local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)
    if name and name ~= "" then return name, true end
    if type(saved) == "string" then return saved, true end
    return "Item " .. itemID, false
end

-- The lines of a group, by name; with a search text only those that match
function ns.GroupLines(g, search)
    search = ns.Key(search)
    local lines = {}
    for itemID, saved in pairs(g.items) do
        local name, known = ns.ItemName(itemID, saved)
        -- remembered, so the list is in order at once the next time
        if known then g.items[itemID] = name end
        if not search or (ns.Key(name) or ""):find(search, 1, true) or tostring(itemID) == search then
            lines[#lines + 1] = { item = itemID, text = name, known = known }
        end
    end
    table.sort(lines, function(a, b)
        if a.known ~= b.known then return a.known end
        if a.text ~= b.text then return a.text < b.text end
        return a.item < b.item
    end)
    return lines
end

-- Returns true when it was new
function ns.AddToGroup(g, itemID, link)
    if g.items[itemID] then return false end
    g.items[itemID] = link and link:match("%[(.-)%]") or true
    return true
end

function ns.RemoveFromGroup(g, itemID) g.items[itemID] = nil end

function ns.MoveItem(from, to, itemID, copy)
    if not from or not to or from == to or not from.items[itemID] then return false end
    to.items[itemID] = to.items[itemID] or from.items[itemID]
    if not copy then from.items[itemID] = nil end
    return true
end

-- Every item of a category: the game's list, and what is in your bags. Returns how many were new.
function ns.AddKind(g, kind)
    local n = 0
    for _, id in ipairs(ns.KIND_ITEMS[kind] or {}) do
        if ns.AddToGroup(g, id) then n = n + 1 end
    end
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and ns.KindOf(info.itemID) == kind and ns.AddToGroup(g, info.itemID) then n = n + 1 end
        end
    end
    return n
end

-- The names of the other groups an item is in
function ns.AlsoIn(itemID, g)
    local names = {}
    for _, other in ipairs(ns.Groups()) do
        if other ~= g and other.items[itemID] then names[#names + 1] = ns.GroupPath(other) end
    end
    return names
end

---------------------------------------------------------------------------
-- What is in the bags: { [itemID] = { stacks =, total = } }, only what can be mailed and isn't in the mail yet
---------------------------------------------------------------------------
function ns.BagItems()
    local found = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not info.isBound and not info.isLocked and not ns.IsNever(id) then
                local e = found[id] or { stacks = 0, total = 0 }
                e.stacks, e.total = e.stacks + 1, e.total + (info.stackCount or 1)
                found[id] = e
            end
        end
    end
    return found
end

-- Stacks of a group and its subgroups in the bags
function ns.GroupStacks(g, found)
    local n, all = 0, ns.TreeItems(g)
    for id, e in pairs(found) do
        if all[id] then n = n + e.stacks end
    end
    return n
end

-- Stacks waiting for a recipient: in any of the groups ticked for that name, each counted once
function ns.NameStacks(name, found)
    local ticked = ns.db.active[ns.Key(name) or ""]
    if not ticked then return 0 end
    local n = 0
    for id, e in pairs(found) do
        for _, g in ipairs(ns.db.groups) do
            if ticked[g.id] and g.items[id] then
                n = n + e.stacks
                break
            end
        end
    end
    return n
end

---------------------------------------------------------------------------
-- Undo. Every change to groups goes through ns.Change(label, f); f returns false when nothing changed.
---------------------------------------------------------------------------
local MAX_UNDO = 20
local undo = {}

local function Copy(t)
    if type(t) ~= "table" then return t end
    local c = {}
    for k, v in pairs(t) do c[k] = Copy(v) end
    return c
end

function ns.Change(label, f)
    undo[#undo + 1] = { label = label, groups = Copy(ns.db.groups), active = Copy(ns.db.active) }
    local result = f()
    if result == false or result == nil then
        table.remove(undo)
    elseif #undo > MAX_UNDO then
        table.remove(undo, 1)
    end
    return result
end

function ns.CanUndo() return undo[#undo] and undo[#undo].label end

function ns.Undo()
    local u = table.remove(undo)
    if not u then return nil end
    -- names and ticks are not steps of their own: those set since then are kept
    local now, names = {}, {}
    for _, g in ipairs(ns.db.groups) do now[g.id], names[g.id] = true, g.name end
    local back = {}
    for _, g in ipairs(u.groups) do
        back[g.id] = true
        g.name = names[g.id] or g.name
    end
    for key, ticked in pairs(ns.db.active) do
        for id in pairs(ticked) do
            if not back[id] then ticked[id] = nil end
        end
        if next(ticked) == nil then ns.db.active[key] = nil end
    end
    for key, ticked in pairs(u.active) do
        for id in pairs(ticked) do
            if back[id] and not now[id] then
                ns.db.active[key] = ns.db.active[key] or {}
                ns.db.active[key][id] = true
            end
        end
    end
    ns.db.groups = u.groups
    return u.label
end

---------------------------------------------------------------------------
-- Ticks, remembered for each recipient
---------------------------------------------------------------------------
local function TickKey(name) return ns.Key(name) or "" end

function ns.IsTicked(name, id)
    local ticked = ns.db.active[TickKey(name)]
    return ticked ~= nil and ticked[id] == true
end

-- "all", "some" or "none" of a group and its subgroups. A group that only holds subgroups has no say itself.
function ns.TickState(name, g)
    local on, off = false, false
    local subs = ns.Subgroups(g)
    if #subs == 0 or next(g.items) ~= nil then
        if ns.IsTicked(name, g.id) then on = true else off = true end
    end
    for _, s in ipairs(subs) do
        if ns.IsTicked(name, s.id) then on = true else off = true end
    end
    return on and (off and "some" or "all") or "none"
end

-- A group takes its subgroups along
function ns.Tick(name, id)
    local g = ns.Group(id)
    if not g then return end
    local key = TickKey(name)
    local on = ns.TickState(name, g) ~= "all" or nil
    local ticked = ns.db.active[key] or {}
    ns.db.active[key] = ticked
    ticked[id] = on
    for _, s in ipairs(ns.Subgroups(g)) do ticked[s.id] = on end
    -- a group that only holds subgroups follows them
    local p = g.parent and ns.Group(g.parent)
    if p and next(p.items) == nil then ticked[p.id] = ns.TickState(name, p) == "all" or nil end
    if next(ticked) == nil then ns.db.active[key] = nil end
end

-- How many of the groups with items in them are ticked for a name
function ns.TickCount(name)
    local n = 0
    for _, g in ipairs(ns.db.groups) do
        if next(g.items) ~= nil and ns.IsTicked(name, g.id) then n = n + 1 end
    end
    return n
end

-- Everyone groups can be ticked for: the list of recipients, others that have ticks, and no name.
-- Rows: { header = } or { text =, name = (nil: no name), class = }
function ns.NameRows()
    local rows, seen = {}, {}
    for _, row in ipairs(ns.Rows()) do
        rows[#rows + 1] = row.header and { header = row.header } or { text = row.name, name = row.name, class = row.class }
        if row.name then seen[ns.Key(row.name)] = true end
    end
    local other = {}
    for key in pairs(ns.db.active) do
        if key ~= "" and not seen[key] then other[#other + 1] = key end
    end
    table.sort(other)
    if #other > 0 then rows[#rows + 1] = { header = "Others with groups" } end
    for _, key in ipairs(other) do
        local name = ns.Known(key)
        rows[#rows + 1] = { text = name, name = name }
    end
    rows[#rows + 1] = { header = "Other" }
    rows[#rows + 1] = { text = "When the To field is empty", none = true }
    return rows
end

-- The Fill mail button
function ns.Fill()
    local name = ns.Recipient()
    local list = {}
    for _, g in ipairs(ns.Groups()) do
        if ns.IsTicked(name, g.id) then list[#list + 1] = { group = g, label = ns.GroupPath(g) } end
    end
    if #list == 0 then
        return ns.Print(("no groups are ticked%s. Press Groups."):format(name and " for " .. name or ""))
    end
    ns.Attach(list, #list == 1 and list[1].label or "the ticked groups")
end

function ns.InGroup(g, itemID) return g.items[itemID] ~= nil end

---------------------------------------------------------------------------
-- Import and export
---------------------------------------------------------------------------
-- Reads item IDs out of any text: plain numbers, Wowhead links (item=2589), item links and TSM's i:2589.
-- Our own export also has the name ("# Leatherworking") and subgroups ("## Leather").
-- Returns { name =, items = { [id] = true }, found =, unknown =, subs = { the same for each subgroup } }
function ns.ReadItems(text)
    local r = { items = {}, found = 0, unknown = 0, subs = {} }
    text = "\n" .. (text or ""):gsub("\r", "\n")
    -- first the subgroups: each goes on until the next
    local at = text:find("\n%s*##")
    if at then
        local rest = text:sub(at)
        text = text:sub(1, at - 1)
        while rest do
            local _, stop, name = rest:find("^\n%s*##([^\n]*)")
            local following = rest:find("\n%s*##", stop + 1)
            local s = ns.ReadItems(rest:sub(stop + 1, following and following - 1 or nil))
            s.name = ns.Clean(name) or "Subgroup"
            r.subs[#r.subs + 1] = s
            r.found, r.unknown = r.found + s.found, r.unknown + s.unknown
            rest = following and rest:sub(following) or nil
        end
    end
    text = text:gsub("\n%s*#([^\n]*)", function(name)
        r.name = r.name or ns.Clean(name)
        return "\n"
    end)
    local seen = {}
    local function Take(digits)
        local id = tonumber(digits)
        if not id or seen[id] then return end
        seen[id] = true
        if id > 0 and id < 2147483648 and C_Item.GetItemInfoInstant(id) then
            r.items[id] = true
            r.found = r.found + 1
        else
            r.unknown = r.unknown + 1
        end
    end
    -- in links there are other numbers too, so only those after "item" count then
    local linked
    for digits in text:gmatch("item[=:](%d+)") do
        linked = true
        Take(digits)
    end
    for digits in text:gmatch("%f[%w]i:(%d+)") do
        linked = true
        Take(digits)
    end
    if not linked then
        for digits in text:gmatch("%f[%w](%d+)%f[%W]") do Take(digits) end
    end
    return r
end

-- Returns how many were new. Subgroups go to those with the same name, or new ones; into a subgroup
-- everything goes together.
function ns.ImportInto(g, r)
    local n = 0
    for id in pairs(r.items) do
        if not g.items[id] then
            g.items[id] = true
            n = n + 1
        end
    end
    for _, s in ipairs(r.subs) do
        local into = g
        if not g.parent then
            into = nil
            for _, old in ipairs(ns.Subgroups(g)) do
                if ns.Same(old.name, s.name) then into = old end
            end
            into = into or ns.NewGroup(s.name, g)
        end
        n = n + ns.ImportInto(into, { items = s.items, subs = {} })
    end
    return n
end

local function IdList(g)
    local items = {}
    for id in pairs(g.items) do items[#items + 1] = id end
    table.sort(items)
    return table.concat(items, ", ")
end

function ns.ExportGroup(g)
    local out = { "# " .. g.name, IdList(g) }
    for _, s in ipairs(ns.Subgroups(g)) do
        out[#out + 1] = "## " .. s.name
        out[#out + 1] = IdList(s)
    end
    return table.concat(out, "\n")
end

---------------------------------------------------------------------------
-- Up to 0.3 there were rules, and in 0.4 groups held categories. Both become lists of items.
---------------------------------------------------------------------------
-- Groups without a number or name would stop NewGroup
function ns.RepairGroupsBefore()
    for k, g in pairs(ns.db.groups) do
        if type(g) ~= "table" then
            ns.db.groups[k] = nil
        else
            g.id, g.name = tonumber(g.id) or 0, ns.Clean(g.name) or "Group"
        end
    end
    local list = {}
    for _, g in pairs(ns.db.groups) do list[#list + 1] = g end
    ns.db.groups = list
end

function ns.MoveRules()
    local rules = ns.db.rules
    ns.db.rules = nil
    ns.RepairGroupsBefore()
    for key, rule in pairs(type(rules) == "table" and rules or {}) do
        local items, kinds = rule.items or {}, rule.kinds or {}
        local kind, label = next(kinds)
        local name = key
        if next(items) == nil and kind and next(kinds, kind) == nil then name = label end
        local g = ns.NewGroup(name)
        g.items, g.kinds = items, kinds
        ns.Tick(key, g.id)
    end
    for _, g in ipairs(ns.db.groups) do
        if type(g) == "table" and type(g.items) == "table" and type(g.kinds) == "table" then
            for k in pairs(g.kinds) do
                for _, id in ipairs(ns.KIND_ITEMS[k] or {}) do ns.AddToGroup(g, id) end
            end
            g.kinds = nil
        end
    end
end

-- Saved data can be damaged or edited by hand: keep what makes sense
function ns.RepairGroups()
    local good, used = {}, {}
    for _, g in pairs(ns.db.groups) do
        if type(g) == "table" then
            local items = {}
            for id, name in pairs(type(g.items) == "table" and g.items or {}) do
                id = tonumber(id)
                if id and id > 0 and id == math.floor(id) then items[id] = type(name) == "string" and name or true end
            end
            local id = tonumber(g.id)
            good[#good + 1] = { id = id and not used[id] and id or nil, name = ns.Clean(g.name) or "Group", items = items,
                                  parent = tonumber(g.parent), folded = g.folded == true or nil }
            if good[#good].id then used[id] = true end
        end
    end
    for _, g in ipairs(good) do
        if not g.id then
            local id = 1
            while used[id] do id = id + 1 end
            g.id, used[id] = id, true
        end
    end
    ns.db.groups = good
    local parents = {}
    for _, g in ipairs(good) do parents[g.id] = g.parent or false end
    for _, g in ipairs(good) do
        -- no such group, itself, or a subgroup of something
        if g.parent and (parents[g.parent] ~= false or g.parent == g.id) then g.parent = nil end
    end
    local active = {}
    for key, ticked in pairs(ns.db.active) do
        if type(key) == "string" and type(ticked) == "table" then
            local t = {}
            for id, on in pairs(ticked) do
                if on and used[id] then t[id] = true end
            end
            if next(t) ~= nil then active[key] = t end
        end
    end
    ns.db.active = active
end
