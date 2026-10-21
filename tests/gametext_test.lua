local gametext = require("core.gametext")

local ENTRIES = {
    Echo = { "Blitz", "Strikes {$TooltipData.ExtractData.EchoThreshold} times." },
    NewTotal1 = { "{#UpgradeFormat}{$TooltipData.NewTotal[1]}{#Prev}" },
    Increase1 = { "{$TooltipData.OldTotal1:P}{!Icons.RightArrow}{$TooltipData.NewTotal1:P}" },
    StrikeStat = { "{!Icons.Bullet}{#PropertyFormat}{$Keywords.Echo} Damage:", "{#UpgradeFormat}{$TooltipData.StatDisplay1}" },
    Rare = { "Rare" },
    RarityLine = { "Rarity: {$TooltipData.RarityValue}" },
    Bare = { "At least {$TraitData.Ares.Requirements.1.Value}" },
    Offer = { "Bring {!TempTextData.ResourceIcon}." },
    Odd = { "Deal {$TraitData.Ares.Requirements.[1].Value:F} damage {$TooltipData.Fraction} {I}" },
}

local GLOBALS = {
    Keywords = { Echo = "Echo", Rare = "Rare" },
    TraitData = { Ares = { Requirements = { { Value = 200 } } } },
}

local function resolver(glyph)
    return gametext.new({
        entry = function(id)
            local entry = ENTRIES[id]
            if entry then
                return entry[1], entry[2]
            end
        end,
        global = function(name)
            return GLOBALS[name]
        end,
        icon = function(name)
            return ({ RightArrow = "to", GiftDrop_Text = "Nectar" })[name]
        end,
        glyph = glyph,
    })
end

test("fills placeholders from the data and indexes arrays", function()
    local r = resolver()
    eq(r:text("NewTotal1", { data = { TooltipData = { NewTotal = { 30 } } } }), "30")
    eq(r:text("Increase1", { data = { TooltipData = { OldTotal1 = 20, NewTotal1 = 30 } } }), "+20% to +30%")
end)

test("a value naming a text id is replaced by that entry, filled in", function()
    local r = resolver()
    local data = { TooltipData = { StatDisplay1 = "NewTotal1", NewTotal = { 45.5 } } }
    eq(r:text("StrikeStat", { data = data }), "Blitz Damage:")
    eq(r:text("StrikeStat", { description = true, data = data }), "45.5")
end)

test("collects keywords met on the way", function()
    local r = resolver()
    local keywords = {}
    r:text("StrikeStat", { keywords = keywords })
    eq(keywords, { "Echo" })
    eq(r:text("Echo", { description = true, data = { TooltipData = { ExtractData = { EchoThreshold = 3 } } } }),
        "Strikes 3 times.")
end)

test("globals, dotted indexes, percent formats and glyphs", function()
    local r = resolver()
    eq(r:text("Odd", { data = { TooltipData = { Fraction = 1 / 3 } } }), "Deal 200% damage 0.33")
end)

test("a control glyph is spoken as its binding", function()
    local r = resolver(function(code)
        return ({ I = "E" })[code]
    end)
    eq(r:text("Odd", { data = { TooltipData = { Fraction = 1 } } }), "Deal 200% damage 1 E")
end)

test("a bare number in a path is an index", function()
    eq(resolver():text("Bare"), "At least 200")
end)

test("a markup value is expanded", function()
    local r = resolver()
    eq(r:text("RarityLine", { data = { TooltipData = { RarityValue = "{$Keywords.Rare}" } } }), "Rarity: Rare")
end)

test("unknown ids are empty unless literal", function()
    local r = resolver()
    eq(r:text("Nope"), "")
    eq(r:text("120 {!Icons.Currency}", { literal = true }), "120")
end)

test("an icon naming the entry being read is dropped, as a keyword's own name shows it", function()
    local entries = {
        ExtraChance = { "{!Icons.ExtraChance} Death Defiance" },
        LastStand = { "Death", "You have {$TooltipData.N} {$Keywords.ExtraChance}." },
        Restore = { "Restore +1{!Icons.ExtraChance}" },
    }
    local r
    r = gametext.new({
        entry = function(id)
            local entry = entries[id]
            if entry then
                return entry[1], entry[2]
            end
        end,
        global = function(name)
            return ({ Keywords = { ExtraChance = "ExtraChance" } })[name]
        end,
        icon = function(name, reading)
            if name == "ExtraChance" and not reading.ExtraChance then
                return r:text("ExtraChance")
            end
        end,
    })
    eq(r:text("LastStand", { description = true, data = { TooltipData = { N = "+3" } } }), "You have +3 Death Defiance.")
    eq(r:text("Restore"), "Restore +1 Death Defiance")
    eq(r:text("ExtraChance"), "Death Defiance")
end)

test("an icon named by a variable is the image its value names", function()
    local r = resolver()
    eq(r:text("Offer", { data = { TempTextData = { ResourceIcon = "Items\\Resources\\Other\\GiftDrop_Text" } } }),
        "Bring Nectar.")
    eq(r:text("Offer"), "Bring.")
end)
