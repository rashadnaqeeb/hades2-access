local text = require("core.text")

test("removes formats and keeps the words", function()
    eq(text.clean("{#BoldFormatGraft}Arcana Cards{#Prev}."), "Arcana Cards.")
    eq(text.clean("{I} {#LockedFormat}Check?"), "Check?")
end)

test("drops variables, icons and glyphs without a resolver", function()
    eq(text.clean("Spend {!Icons.Currency} {$ResourceData.Money.Name} now"), "Spend now")
    eq(text.clean("press {CF} to switch"), "press to switch")
end)

test("asks the resolver for each kind", function()
    local asked = {}
    local result = text.clean("{I} Use {$Keywords.Spell} for {!Icons.Mana} {^Inc}", function(kind, name)
        asked[#asked + 1] = kind .. ":" .. name
        if kind == "var" then
            return "Hex"
        end
        if kind == "glyph" then
            return "Interact"
        end
    end)
    eq(result, "Interact Use Hex for")
    eq(asked, { "glyph:I", "var:Keywords.Spell", "icon:Icons.Mana", "include:Inc" })
end)

test("leaves braces that are not markup", function()
    eq(text.clean("a {lowercase} b"), "a {lowercase} b")
end)

test("turns line breaks into sentence breaks", function()
    eq(text.clean("Title\\n\\n Using the Altar"), "Title. Using the Altar")
    eq(text.clean("Done.\nNext"), "Done. Next")
    eq(text.clean("region: \\n {#NameHighlightFormat}The CROSSROADS"), "region: The CROSSROADS")
end)

test("an icon the resolver names as a line break is a sentence break", function()
    eq(text.clean("From {#AwardMaxFormat}Selene{#Prev}{!Icons.ObjectiveSeparatorDark}Her light", function(kind)
        if kind == "icon" then
            return "\n"
        end
    end), "From Selene. Her light")
end)

test("removes inline images and layout codes", function()
    eq(text.clean("@GUI\\Shell\\EasyMode {#SpecialMenuSettingLightFormat}God Mode"), "God Mode")
    eq(text.clean("Name\\Column 400 Value"), "Name Value")
    eq(text.clean("progress saves whenever @GUI\\Icons\\LoadingSymbol_01 appears"), "progress saves whenever appears")
    eq(text.clean("progress saves whenever @GUI\\Icons\\LoadingSymbol_01 appears", function(kind, name)
        return kind == "image" and name == "LoadingSymbol_01" and "the saving symbol" or nil
    end), "progress saves whenever the saving symbol appears")
    eq(text.clean("\\[Locked\\]"), "[Locked]")
end)

test("keeps UTF-8 letters whole", function()
    -- Cyrillic Р is D0 A0; the A0 byte must not be taken for a space.
    eq(text.clean("\208\160\208\190\208\183\208\176"), "\208\160\208\190\208\183\208\176")
    eq(text.clean("a\194\160b"), "a b")
end)

test("returns empty text when nothing speakable is left", function()
    eq(text.clean("{!Icons.Bullet}"), "")
    eq(text.clean(" . "), "")
    eq(text.clean(nil), "")
end)

test("trims", function()
    eq(text.trim("  a b \n"), "a b")
end)

test("reads a save slot as the load screen shows it", function()
    local slot = "region: \\n {#NameHighlightFormat}EREBUS \\break 30  \\break 30 nights: \\n "
        .. "{#NameHighlightFormat}128 \\break 30  \\break 30 kudos: \\n {#NameHighlightFormat}55,567"
        .. "@Items/Resources/Alchemy/CosmeticsPointsPrestige_Text \\break 30  \\break 30 updated: \\n "
        .. "{#NameHighlightFormat}02 Oct 2026 09:05AM \\break 30  \\break 30 "
    eq(text.clean(slot), "region: EREBUS. nights: 128. kudos: 55,567. updated: 02 Oct 2026 09:05AM")
end)

test("a line ending in a full-width mark needs no sentence break", function()
    local locale = require("core.locale")
    locale.clear()
    eq(text.clean("恢复生命。\n下一次"), "恢复生命。 下一次")
    eq(text.clean("待って！\nつぎ"), "待って！ つぎ")
    eq(text.clean("Wait…\nNext"), "Wait… Next")
    locale.set_language_tables("zh-CN", { punctuation = { words = "", sentence = "。" } })
    locale.set_language("zh-CN")
    eq(text.clean("恢复生命。\n下一次"), "恢复生命。下一次")
    eq(text.clean("恢复生命\n下一次"), "恢复生命。下一次")
    locale.clear()
end)

test("an icon's words inside brackets leave no space at the bracket", function()
    local result = text.clean("{CF} INSIGHTS {#StatFormat}\\[{$TempTextData.Amount}{!Icons.CardUpgradePoints}\\]",
        function(kind, name)
            if kind == "var" then
                return "11"
            elseif kind == "icon" then
                return "Moon Dust"
            end
        end)
    eq(result, "INSIGHTS [11 Moon Dust]")
end)

test("an icon drawn before its own name is not named twice", function()
    local function resolve(kind, name)
        if kind == "icon" then
            return ({ ["Icons.ManaCrystal"] = "Grasp", ["Icons.Health"] = "Life" })[name]
        end
    end
    eq(text.clean("100% of your {!Icons.ManaCrystal}{#MemFormatBold}Grasp {#Prev}for Arcana.", resolve),
        "100% of your Grasp for Arcana.")
    eq(text.clean("Restore 10{!Icons.Health}, Lifelong.", resolve), "Restore 10 Life, Lifelong.")
    eq(text.clean("{!Icons.Health} Lifeless", resolve), "Life Lifeless")
end)

test("an icon's name may follow as a variable, in the plural, or longer in its last word", function()
    local function resolve(kind, name)
        if kind == "icon" then
            return ({ ["Icons.ToolRodIcon"] = "Rod of Fishing", ["Icons.PlantQFang"] = "Fangs",
                ["Icons.Moon_Full"] = "Full Moon" })[name]
        elseif kind == "var" then
            return ({ ["Tools.Rod.Name"] = "Rod of Fishing" })[name]
        end
    end
    eq(text.clean("Use the {!Icons.ToolRodIcon} {$Tools.Rod.Name} here.", resolve), "Use the Rod of Fishing here.")
    eq(text.clean("{!Icons.PlantQFang} Fang", resolve), "Fang")
    eq(text.clean("{!Icons.Moon_Full} Full Moonglow", resolve), "Full Moonglow")
    eq(text.clean("{!Icons.Moon_Full} Fullness", resolve), "Full Moon Fullness")
end)

test("icons in a row are a list", function()
    local function resolve(kind, name)
        if kind == "icon" then
            return ({ ["Icons.Earth"] = "Earth", ["Icons.Water"] = "Water", ["Icons.Fire"] = "Fire" })[name]
        end
    end
    eq(text.clean("The more {!Icons.Earth} {!Icons.Water} {!Icons.Unknown} {!Icons.Fire} you have.", resolve),
        "The more Earth, Water Fire you have.")
    eq(text.clean("{!Icons.Earth} {!Icons.Water} {!Icons.Fire} Elements", resolve), "Earth, Water, Fire Elements")
end)

test("a break wrapping a sentence, written after a lowercase word and a space, is a space", function()
    eq(text.clean("Influences your \\n {$Keywords.Dash}."), "Influences your.")
    eq(text.clean("Strongly influences your \\n Dash."), "Strongly influences your Dash.")
    eq(text.clean("Talk\\n Salute"), "Talk. Salute")
    eq(text.clean("Pass 12{!Icons.Clock}\n\n· Obtained here", function(kind)
        return kind == "icon" and "Whiles" or nil
    end), "Pass 12 Whiles. Obtained here")
    eq(text.clean("Line one \\n\\n Line two"), "Line one. Line two")
end)

test("a word's optional ending follows the number before it, else is joined on", function()
    local locale = require("core.locale")
    locale.clear()
    locale.set_language("en")
    eq(text.clean("You have 1 chance(s) and 3 chance(s)."), "You have 1 chance and 3 chances.")
    eq(text.clean("{$TooltipData.N}{!Icons.Clock} While(s)", function(kind)
        return kind == "var" and "8" or nil
    end), "8 Whiles")
    eq(text.clean("The first 0 Boon(s)"), "The first 0 Boons")
    eq(text.clean("a God(dess) of the hunt"), "a Goddess of the hunt")
    eq(text.clean("Location(s) (if there is one)"), "Locations (if there is one)")
    locale.set_language("fr")
    eq(text.clean("1 chance(s), 2 rencontre(s)"), "1 chance, 2 rencontres")
    locale.clear()
end)

test("a picture before a keyword label ends a part, so a comma stands for it", function()
    local result = text.clean("{$T.N}{!Icons.Clock} {$Keywords.RecipeSpell}: Brew +6.", function(kind, name)
        if kind == "icon" then
            return "Whiles"
        elseif name == "Keywords.RecipeSpell" then
            return "Recipe"
        end
        return "8"
    end)
    eq(result, "8 Whiles, Recipe: Brew +6.")
    eq(text.clean("In 4{!Icons.Clock}, grow.", function()
        return "Whiles"
    end), "In 4 Whiles, grow.", "no second comma where the game has one")
end)
