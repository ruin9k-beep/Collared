-- Collared: what a master can do to a slave, as both the main window and
-- the control bar offer it. Every action says "That didn't work: ..." in chat when
-- Collared won't do it (the collar is off, too fast...).

local ns = Collared
local UI = ns.UI
local A = {}
ns.MasterActions = A

A.EMOTE_TIP = "Shift-click an emote to make them aim it at you."

function A.Try(ok, why)
    if ok == false and why then ns:Print("That didn't work: " .. why .. ".") end
    return ok, why   -- (windows can show the why too; everyone else ignores it)
end

function A.Tug(b) A.Try(ns.Leash:Tug(b)) end
function A.ToggleLeash(b) ns.Leash:SetClipped(b, not (b.leash and b.leash.on)) end
function A.ToggleGag(b) ns.Gag:Set(b, not (b.gag and b.gag.on)) end
function A.Command(b, name) A.Try(ns.Control:Command(b, name)) end
function A.MakeMutual(b) A.Try(ns.Mutual:Make(b)) end
function A.Settings(b) ns.BondSettings:Open(b) end
function A.EmoteText(b) ns.EmotesWindow:Open(b) end
function A.Spank(b) ns.SpankWindow:Open(b) end
function A.Weights(b) ns.WeightsWindow:Open(b) end
function A.Message(b) ns.PopupWindow:Open(b) end
function A.Dress(b) ns.DressWindow:Open(b) end
function A.Rules(b) ns.RulesWindow:Open(b) end
-- Praise, Scold, or the Rules panel (the control bar's Rules button)
function A.RulesMenu(anchor, b)
    local R = ns.Rules
    local n = R:Names(b)
    UI:Menu(anchor, {
        { label = "|cff9fd98a" .. n.praise .. "|r", fn = function() A.Try(R:Praise(b)) end },
        { label = "|cfff2a898" .. n.scold .. "|r", fn = function() A.Try(R:Praise(b, true)) end },
        { label = R:Say(b, "rulesopen"), fn = function() A.Rules(b) end },
    })
end
-- The Rules button's label: their favor level while rules are on
function A.RulesLabel(b)
    local R = ns.Rules
    local n = R:Names(b)
    if not R:On(b) then return R.Cap(n.rules) .. " " .. UI.ICON.down end
    local r, g, bl = R:Color(R:Favor(b))
    return R.Cap(n.rules) .. ": " .. string.format("|cff%02x%02x%02x", math.floor(r * 255), math.floor(g * 255), math.floor(bl * 255)) .. R:Word(R:Favor(b), b) .. "|r " .. UI.ICON.down
end

function A.Inspect(b)
    if A.Try(ns.Control:Inspect(b)) then ns.InspectWindow:Open(b) end
end

-- Take opens the inspect window (asking for their bags if it hasn't yet).
function A.Take(b)
    ns.InspectWindow:Open(b)
    if not ns.Control.inspect[b.id] then ns.Control:Inspect(b) end
end

function A.CommandMenu(anchor, b)
    local items = {}
    for _, c in ipairs(ns.Control:CommandList(b)) do local c = c
        table.insert(items, { label = c.name, fn = function() A.Command(b, c.name) end })
    end
    -- walk, run, or whatever they like (the standing order is checked)
    local n = ns.Orders:Names(b)
    for _, mode in ipairs(ns.Orders.MODES) do local mode = mode
        local on = (ns.Orders:InForce(b) or "free") == mode
        table.insert(items, { label = "|cff9fd98a" .. n[mode == "free" and "pacefree" or mode] .. "|r" .. (on and (" " .. UI.ICON.check) or ""),
            fn = function() A.Try(ns.Orders:Pace(b, mode)) end })
    end
    UI:Menu(anchor, items)
end

-- Buffs: all of them, or one. The list is asked for as the menu opens, and
-- the menu is filled in when it comes.
local buffMenu
local function ShowBuffs(anchor, b)
    local Or = ns.Orders
    local state, list = Or.buffState[b.id], Or.buffs[b.id] or {}
    local head = state == "asking" and Or:Say(b, "buffsasking") or state == "silent" and Or:Say(b, "buffsnoanswer")
        or type(state) == "table" and (Or:Say(b, "buffsrefused") .. ": " .. state.why)
        or Or:Say(b, list[1] and "buffslist" or "buffsnone")
    -- the first line only says how it stands, so the list can come in under the mouse
    local items = { { label = "|cffa89f8d" .. head .. "|r", note = true } }
    if not state and list[1] then
        table.insert(items, { label = "|cff9fd98a" .. Or:Say(b, "buffsall") .. "|r", fn = function() A.Try(Or:Dismiss(b)) end })
        for i, name in ipairs(list) do local name = name
            if i > 28 then break end
            table.insert(items, { label = name, fn = function() A.Try(Or:Dismiss(b, name)) end })
        end
    end
    buffMenu = { menu = UI:Menu(anchor, items), items = items, anchor = anchor, bond = b.id }
end
function A.BuffMenu(anchor, b)
    if A.Try(ns.Orders:AskBuffs(b)) then ShowBuffs(anchor, b) end
end
ns:Listen("BUFFS", function(id)
    local m = buffMenu
    local b = ns.Bonds:Get(id)
    if m and b and m.bond == id and m.menu:IsShown() and m.menu.items == m.items then ShowBuffs(m.anchor, b) end
end)

function A.EmoteMenu(anchor, b)
    local items = {}
    for _, e in ipairs(ns.Control.EMOTES) do local e = e
        table.insert(items, { label = e[2], fn = function() A.Try(ns.Control:ForceEmote(b, e[1], IsShiftKeyDown())) end })
    end
    UI:Menu(anchor, items)
end

-- Strip: everything visible, or one piece (named from the last Inspect,
-- when there was one; pieces it showed empty aren't offered). Then
-- dressing: everything back on, or the Dress panel for any piece.
function A.StripMenu(anchor, b)
    local items = { { label = "Everything visible", fn = function() A.Try(ns.Strip:Order(b, "all")) end } }
    local seen = ns.Control.inspect[b.id]
    local worn
    if seen and seen.gear then
        worn = {}
        for _, g in ipairs(seen.gear) do worn[g.s] = g.id end
    end
    for _, s in ipairs(ns.Strip.SLOTS) do local s = s
        if not worn or worn[s[1]] then
            local item = worn and worn[s[1]]
            local name = item and ns.ItemName(item)
            table.insert(items, { label = s[2] .. (name and ("  |cffa89f8d" .. name .. "|r") or ""),
                fn = function() A.Try(ns.Strip:Order(b, { s[1] })) end })
        end
    end
    table.insert(items, { label = "|cff9fd98aPut it all back on|r", fn = function() A.Try(ns.Strip:Dress(b)) end })
    table.insert(items, { label = "|cff9fd98aDress from their bags...|r", fn = function() A.Dress(b) end })
    UI:Menu(anchor, items)
end

-- Button labels that follow the bond's state.
function A.LeashLabel(b, on, off) return (b.leash and b.leash.on) and on or off end
function A.GagLabel(b) return (b.gag and b.gag.on) and "Ungag" or "Gag" end

-- Enables the buttons that need the collar on, and Tug only when a tug can
-- happen (its tooltip says why not).
function A.UpdateButtons(b, needCollar, tug)
    local active = ns.Bonds:Active(b)
    for _, btn in ipairs(needCollar) do if active then btn:Enable() else btn:Disable() end end
    local canTug, why = ns.Leash:CanTug(b)
    if canTug then tug:Enable() else tug:Disable() end
    tug.tip = (not canTug) and ("You can't tug right now: " .. tostring(why) .. ".") or nil
end
