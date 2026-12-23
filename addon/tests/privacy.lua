-- The promise the site makes: no character name leaves the client in this file.
--
-- The client writes the player's own name into quest text before any addon can read it, so what is
-- stored has to be masked here. Every name in this file is invented.

local here = arg[0]:match("^(.*)[/\\][^/\\]*$") or "."
package.path = here .. "/?.lua;" .. package.path
local api = require("stub_api")

local failures, checks = 0, 0
local function eq(got, want, what)
  checks = checks + 1
  if got ~= want then
    failures = failures + 1
    io.write("FAIL ", what, ": got ", tostring(got), ", wanted ", tostring(want), "\n")
  end
end

--- What the three calls that name a unit answer: each entry is the list of its return values.
local answers = {}
for _, call in ipairs({ "UnitName", "UnitFullName", "GetUnitName" }) do
  local other = _G[call]
  _G[call] = function(token, ...)
    if token ~= "player" then return other and other(token, ...) end
    return unpack(answers[call] or {})
  end
end

--- Load the addon as a fresh session would: nothing remembered but the save it is given.
local function session(names, save)
  answers = names
  api.frames, GameTooltip.hooks = {}, {}
  ForeverDiffCollectorDB = save
  dofile(here .. "/../ForeverDiffCollector/ForeverDiffCollector.lua")
  api.FireEvent("ADDON_LOADED", "ForeverDiffCollector")
  return ForeverDiffCollectorDB
end

--- Store one text the way a quest frame does, and read back what was kept.
local function kept(names, text)
  local db = session(names, nil)
  api.state.quest = { id = 5, title = "A Title", description = text, objectives = "o" }
  api.FireEvent("QUEST_DETAIL")
  return db.quests[5].description, db
end

local TWO = { UnitName = { "Zephra Quillmane" } }

-- -- every text of a quest, and the marker --------------------------------------------------------

local db = session(TWO, nil)
eq(db.masked, 2, "a new save says its text is masked")
api.state.units.npc = { guid = "Creature-0-0-0-0-6-0000AAAA01", name = "Zephra's Shade" }
api.state.quest = { id = 5, title = "Zephra's Errand", description = "Hail, Zephra. Well met, Zephra Quillmane!",
                    objectives = "Quillmane must go.", progress = "Back, Zephra?", completion = "Zephra, thank you." }
api.FireEvent("QUEST_DETAIL")
api.FireEvent("QUEST_PROGRESS")
api.FireEvent("QUEST_COMPLETE")
local q = db.quests[5]
eq(q.title, "<name>'s Errand", "the title")
eq(q.description, "Hail, <name>. Well met, <name>!", "the description, the full name being one name")
eq(q.objectives, "<name> must go.", "the objectives")
eq(q.progress, "Back, <name>?", "the progress text")
eq(q.completion, "<name>, thank you.", "the completion text")
eq(q.giverName, "<name>'s Shade", "the giver's name")
eq(q.enderName, "<name>'s Shade", "the ender's name")
eq(q.old, nil, "nothing of it is from before the mask")

api.state.units.target = { guid = "Creature-0-0-0-0-7-0000AAAA01", name = "Image of Zephra", level = 3 }
api.FireEvent("PLAYER_TARGET_CHANGED")
eq(db.npcs[7].name, "Image of <name>", "a creature's name")
api.state.loot = { { link = "|cffffffff|Hitem:182::::::::60:::::|h[Zephra's Candle]|h|r", name = "Zephra's Candle",
                     quantity = 1, sources = {} } }
api.FireEvent("LOOT_OPENED")
eq(db.items[182], "<name>'s Candle", "an item's name")
api.state.player = { map = 1440, x = 0.7, y = 0.6 }
api.state.units.target = nil
api.state.tooltip = { text = "Zephra's Strongbox", owner = UIParent }
GameTooltip:Show()
eq(db.objects["Zephra's Strongbox"], nil, "an object is not keyed by the name")
eq(#(db.objects["<name>'s Strongbox"] or { sightings = {} }).sightings, Enum and 1 or 0, "but by what is left of it")

-- -- what counts as the name -----------------------------------------------------------------------

local CASES = {
  { { UnitName = { "Zephra", "Quillmane" } }, "Zephra Quillmane, Zephra, Quillmane", "<name>, <name>, <name>",
    "a surname in the second return value" },
  { { UnitFullName = { "Zephra", "Quillmane" } }, "Zephra Quillmane", "<name>", "UnitFullName alone" },
  { { GetUnitName = { "Zephra-Quillmane" } }, "Zephra-Quillmane, Zephra Quillmane, Zephra", "<name>, <name>, <name>",
    "GetUnitName alone, with a hyphen" },
  { { UnitName = { "Zephra Quillmane" }, UnitFullName = { "Zephra Quillmane", "Nostalgia" } },
    "Nostalgia took Zephra.", "Nostalgia took <name>.", "the realm is not a name" },
  { { GetUnitName = { "Zephra-Nostalgia" } }, "Nostalgia took Zephra.", "Nostalgia took <name>.",
    "nor is it one after a hyphen" },
  { TWO, "Zephras and Zephrahold, xZephra, Zephra2.", "Zephras and Zephrahold, xZephra, Zephra2.", "whole words only" },
  { { UnitName = { "Rage Quillmane" } }, "Rage! The rage of an outrage.", "<name>! The rage of an outrage.",
    "a word of ordinary prose is not the name" },
  { { UnitName = { "Zo Quillmane" } }, "Zo Quillmane met Zo. Quillmane left.", "<name> met <name>. <name> left.",
    "a part of two letters as well", true },
  { { UnitName = { "Zé Quillmane" } }, "Zé Quillmane met Zé.", "<name> met <name>.", "two letters, one of them two bytes", true },
  { { UnitName = { "Zo", "Nostalgia" } }, "Zo went.", "<name> went.", "and one that is the whole name", true },
  { { UnitName = { "Bo Underhill" } }, "Hail, Bo. Ann sent you, Bo!", "Hail, <name>. Ann sent you, <name>!",
    "whoever is called Bo", true },
  { { UnitName = { "Bo Underhill" } }, "Bob, boBo, bo, Bo2 and Hobo.", "Bob, boBo, bo, Bo2 and Hobo.",
    "as a whole word, written as the name is", false },
  { { UnitName = { "Bo Underhill" } }, "Hail, Bo Underhill of Underhill.", "Hail, <name> of <name>.",
    "inside the full name it is no word of its own", false },
  { { UnitName = { "An Vane" } }, "An axe for you, Vane.", "<name> axe for you, <name>.",
    "a word of ordinary prose goes with it", true },
  { { UnitName = { "X Vane" } }, "X marks it.", "<name> marks it.", "a name of one letter", true },
  { { UnitName = { "Zoë Éclairé" } }, "Zoë! Éclairé, Zoëline, Éclairés, Zoë Éclairé",
    "<name>! <name>, Zoëline, Éclairés, <name>", "accented letters are letters" },
  { { UnitName = { "Éclair Vane" } }, "Éclaire, XÉclair, éÉclair", "Éclaire, XÉclair, éÉclair", "on both sides" },
  { TWO, "“Zephra”—Zephra’s…Zephra…", "“<name>”—<name>’s…<name>…", "typographic marks are not letters" },
  { TWO, "|cff00ff00Zephra|r|nZephra", "|cff00ff00<name>|r|n<name>", "nor are the client's own codes" },
  { { UnitName = { "Z.+%a (Qu[i]ll) M-n" } }, "Z.+%a then (Qu[i]ll)", "<name> then <name>",
    "characters Lua patterns would read" },
  { TWO, "ZephraZephra Zephra Zephra", "ZephraZephra <name> <name>", "one after another" },
  { { UnitName = { "Unknown" }, UnitFullName = { "Zephra" } }, "Unknown to Zephra", "Unknown to <name>",
    "a client that does not know yet" },
}
for _, case in ipairs(CASES) do
  local text, d = kept(case[1], case[2])
  eq(text, case[3], case[4])
  -- a short part may have been an ordinary word, and then the text has lost it: such a text is `old`
  if case[5] ~= nil then eq((d.quests[5].old or {}).description or false, case[5], case[4] .. ": marked") end
end

-- it is marked for as long as it reads that way, and not a moment longer, wherever the word is
db = session({ UnitName = { "Bo Underhill" } }, nil)
api.state.units.npc = { guid = "Creature-0-0-0-0-6-0000AAAA01", name = "Shade of Bo" }
api.state.quest = { id = 5, title = "Bo's Errand", description = "Go.", objectives = "Go, Bo.", progress = "Bo?",
                    completion = "Bo!" }
for _, event in ipairs({ "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE" }) do api.FireEvent(event) end
for _, field in ipairs({ "title", "objectives", "progress", "completion", "giverName", "enderName" }) do
  eq(db.quests[5].old[field], true, field .. " with a short name in it")
end
eq(db.quests[5].old.description, nil, "but not the one without")
api.state.quest.objectives = "Go, traveller."
api.FireEvent("QUEST_DETAIL")
eq(db.quests[5].old.objectives, nil, "a text that is read again without it is not marked any more")
api.state.units.npc = nil

-- the same when the name is learned after the text was kept
text, db = kept({}, "Hail, Bo.")
answers = { UnitName = { "Bo Underhill" } }
api.FireEvent("PLAYER_ENTERING_WORLD")
eq(db.quests[5].description, "Hail, <name>.", "a short name learned late is masked in what is there")
eq(db.quests[5].old.description, true, "which is marked")

-- one call that fails does not lose what the others say
local name = UnitFullName
UnitFullName = function() error("not on this client") end
eq(kept(TWO, "Hail, Zephra."), "Hail, <name>.", "a call that raises")
UnitFullName = name

-- -- a save from before the mask ------------------------------------------------------------------

local function before()
  return { version = 1, items = { [182] = "Zephra's Candle" }, npcs = { [7] = { name = "Zephra's Shade",
             type = "Humanoid", sightings = {} } },
           objects = { ["Zephra's Strongbox"] = { sightings = { { map = 1, x = 0.1, y = 0.1 } } },
                       ["Corpse of Somebody"] = { sightings = {} } },
           quests = { [7] = { title = "Old", description = "Hail, Zephra Quillmane.", progress = "Other, back?",
                              giver = { type = "Creature", id = 6 }, giverName = "Zephra's Shade" } } }
end
db = session(TWO, before())
eq(db.masked, 2, "an older save is stamped")
eq(db.quests[7].description, "Hail, <name>.", "after its text is masked")
eq(db.quests[7].giverName, "<name>'s Shade", "all of it")
eq(db.npcs[7].name, "<name>'s Shade", "with its creatures")
eq(db.npcs[7].type, "Humanoid", "and not what the client calls them")
eq(db.items[182], "<name>'s Candle", "its items")
eq(db.objects["Zephra's Strongbox"], nil, "and its objects")
eq((db.objects["<name>'s Strongbox"] or {}).old, true, "which are marked as from before")
eq(db.objects["Corpse of Somebody"], nil, "another player's corpse is not kept at all")

-- so is one of the version that left short names standing: nobody can say whose it is that is in it
local left = before()
left.masked, left.quests[7].description = 1, "Hail, Bo."
db = session(TWO, left)
eq(db.masked, 2, "a save of the first masking version is stamped again")
eq(db.quests[7].old.description, true, "and its texts are marked until they are read again")
db = session(TWO, before())

-- The save is shared by every character of the account, and only the one playing is known. What an
-- older version wrote may still hold another's name, so each text says so until it is read again.
eq(db.quests[7].old.description, true, "an old text is marked: another character may have read it")
eq(db.quests[7].old.progress, true, "each one")
eq(db.quests[7].old.completion, nil, "that is there")
api.state.quest = { id = 7, title = "Old", description = "Hail, Zephra.", objectives = "o", progress = "Back?" }
api.state.units.npc = nil
api.FireEvent("QUEST_DETAIL")
eq(db.quests[7].old.description, nil, "and not once it has been read again")
eq(db.quests[7].old.progress, true, "which says nothing of the others")
api.FireEvent("QUEST_PROGRESS")
eq(db.quests[7].old.giverName, true, "a giver nobody was asked for is still old")
api.state.units.npc = { guid = "Creature-0-0-0-0-6-0000AAAA01", name = "Shade" }
api.FireEvent("QUEST_DETAIL")
eq(db.quests[7].old, nil, "and the mark goes with the last of them")

-- the other character of the account logs in: what they are called goes from everything stored
db = session({ UnitName = { "Other Vane" } }, before())
eq(db.quests[7].progress, "<name>, back?", "a second character's name goes when they log in")
answers = TWO
api.FireEvent("PLAYER_ENTERING_WORLD")
eq(db.quests[7].description, "Hail, <name>.", "and so does a name the client gives late")

-- -- a client that will not say who is playing ----------------------------------------------------

local text
text, db = kept({}, "Hail, Zephra.")
eq(db.quests[5].old and db.quests[5].old.description, true, "a text nobody could mask is marked")
answers = TWO
api.FireEvent("PLAYER_ENTERING_WORLD")
eq(db.quests[5].description, "Hail, <name>.", "and masked as soon as the name is known")

-- a player's pet is a creature with a name of its own, which its owner may have given it
db = session(TWO, nil)
api.state.units.target = { guid = "Creature-0-0-0-0-8-0000AAAA01", name = "Somebody's Idea", controlled = true }
api.FireEvent("PLAYER_TARGET_CHANGED")
eq(db.npcs[8], nil, "a creature a player controls is not recorded")

-- nor is what stands where its owner is: a totem, a companion, another player's pet. The word for the type
-- is the client's language, the number is not, and an old client gives the word alone
for name, what in pairs({
  ["a totem"] = { creatureType = "Totem" }, ["a totem on a German client"] = { creatureType = "Totem!", creatureTypeID = 11 },
  ["a companion"] = { creatureType = "Non-combat Pet" }, ["a companion by its number"] = { creatureType = "Haustier", creatureTypeID = 12 },
  ["another player's pet"] = { creatureType = "Beast", othersPet = true },
}) do
  what.guid, what.name = "Creature-0-0-0-0-9-0000AAAA02", "Something"
  api.state.units.mouseover = what
  api.FireEvent("UPDATE_MOUSEOVER_UNIT")
  eq(db.npcs[9], nil, name .. " is not recorded")
end
api.state.units.mouseover = { guid = "Creature-0-0-0-0-10-0000AAAA03", name = "Angela Ward", creatureType = "Humanoid", creatureTypeID = 7 }
api.FireEvent("UPDATE_MOUSEOVER_UNIT")
eq(db.npcs[10] ~= nil, true, "somebody whose name says Ward is recorded")
api.state.units.mouseover = nil
api.state.units.target = nil

-- -- other players --------------------------------------------------------------------------------

db = session(TWO, nil)
api.state.units.mouseover = { guid = "Player-1-0000001", name = "Somebody Else" }
api.state.tooltip = { text = "Somebody Else", owner = UIParent }
GameTooltip:Show()
api.state.units.mouseover = nil
api.state.tooltip = { text = "Corpse of Somebody Else", owner = UIParent }
GameTooltip:Show()
eq(next(db.objects), nil, "another player is not an object, and nor is a corpse")
-- whatever the client does not call an object is not one: a player whose tooltip answers no unit, and a
-- tooltip an addon wrote itself, which has no type at all
for _, kind in ipairs({ "Unit", "Corpse", "Item", "Nothing the client lists", false }) do
  api.state.tooltip = { text = "Somebody Else", owner = UIParent, kind = kind }
  GameTooltip:Show()
  eq(next(db.objects), nil, "a tooltip that is " .. tostring(kind) .. " is not an object")
end
api.state.tooltip = { text = "Unknown", owner = UIParent }
GameTooltip:Show()
eq(next(db.objects), nil, "nor is anything the client has no name for yet")
api.state.tooltip = { text = "Copper Vein", owner = UIParent }
GameTooltip:Show()
eq(next(db.objects), Enum and "Copper Vein" or nil, "a mining node still is, and is the only one")
if Enum then eq(next(db.objects, "Copper Vein"), nil, "with nobody beside it") end

eq(ForeverDiffDebug.eventErrors + ForeverDiffDebug.tooltipErrors, 0, "nothing raised")
io.write(string.format("privacy: %d checks, %d failures\n", checks, failures))
os.exit(failures == 0 and 0 or 1)
