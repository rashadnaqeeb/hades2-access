# Translating Hades 2 Access

Instructions for Claude, which translates every string the mod speaks. Read all of this before translating, and follow it for each language.

## What to translate

- The mod speaks two kinds of text. The game's own text (boon names, descriptions, menu labels) comes from the game's files in the player's language and is never translated here. The mod's own words are in `locale/en/*.json`; those are what you translate.
- Translate into each of the game's languages, using its code as the folder name: `de`, `el`, `es`, `fr`, `it`, `ja`, `ko`, `pl`, `pt-BR`, `ru`, `tr`, `uk`, `zh-CN`, `zh-TW`. Each folder gets every file in `locale/en/`, with every key.
- When English gains or changes a key, update every language in the same change. `scripts/locale-status.sh` lists the keys each language lacks.

## Files and keys

- A file is a flat JSON object of key and text: `"role.button": "button"`. Keep every key exactly as it is, and the files' key order. Translate only the text on the right.
- Never add a key English lacks. Never translate a key.
- Write UTF-8 with real characters, not `\u` escapes, so the files can be read and reviewed.

## Use the game's words

The players already know the game in their language. Wherever a mod string names something the game also names, use the game's word for it, not your own translation.

- The game's text is in `~/Library/Application Support/Steam/steamapps/common/Hades II/Hades II.app/Contents/Resources/Content/Game/Text/<lang>/*.sjson`. Find the English term in `en/`, note its `Id`, and read the same `Id` in the target language. For example, the game calls health "Life": `Id = "Health"` is "Lebenskraft" in German and "Здоровье" in Russian.
- Match the game's terms for its menus and settings too ("on", "off", "Slot", "unbound", "Press any key"), and for controller buttons where the game shows them in text.
- Never copy game text into this repository beyond the single words and short terms a string needs; the mod reads the game's text on the player's machine instead.

## Style

- The text is spoken by a screen reader, often many times a minute. Be as short as the English, and shorter if the language allows; never pad with politeness or articles a screen reader would drop.
- Role words (`role.*`), states (`state.*`) and values (`value.*`) are spoken right after a name ("Dash, button", "Divine Strike, owned"). Use the form a screen reader in that language uses for the same thing: the word NVDA, JAWS or VoiceOver says for a button, a slider, a toggle. Lowercase as English does unless the language capitalizes nouns.
- Address the player as the game does in that language (formal or informal). Check a few of the game's help texts, such as the settings descriptions in `HelpText.<lang>.sjson`.

## Placeholders

- Words in braces are filled in by the mod: in `"{index} of {count}"`, `{index}` and `{count}` become numbers or names. Keep each one exactly (same name, same braces) and move it where the language needs it: `"{index} sur {count}"`, `"{count}件中{index}件目"`.
- Use every placeholder the English uses, and no others.

## Plurals

- A word that depends on a number is the number's placeholder followed by one form per plural category of the language, separated by `|`: `"{count} {count|boon|boons}"`. The placeholder with forms speaks only the chosen form, so keep `{count}` beside it if the number should be heard.
- Forms, in the order to write them (`lua/core/plural.lua` has the rules):
  - de, el, es, it, tr: one, other. Turkish may repeat the same word, since nouns after numbers stay singular.
  - fr, pt-BR: one (0 and 1), other.
  - ru, uk: one (1, 21, 31...), few (2 to 4, 22 to 24...), many (5 to 20, 25...): `{n|дар|дара|даров}`.
  - pl: one (only 1), few (2 to 4, 22 to 24...), many (the rest).
  - ja, ko, zh-CN, zh-TW: one form: `{n|個}`, or a counter word if the language uses one.
- The game's own text writes some counts with an optional ending, `3 Boon(s)`, and the mod settles these when it speaks them (`core.text`): after a number, the "one" form is the word alone and any other form takes the ending; with no number, the ending is joined on. That is right where the ending is added to the word (English, French, Spanish, German, Polish, Turkish, Russian's feminine "(а)"), not where it replaces the word's own: Portuguese `região(ões)` becomes "regiãoões". Check this when translating into Portuguese.

## Punctuation

`punctuation.json` says how the language joins pieces of speech. Each value includes its spaces.

- `list`: between facts read one after another ("Divine Strike, Rare, 1 of 3"). Use the language's list separator: `", "` for European languages and Korean, `"，"` for Chinese, `"、"` for Japanese.
- `words`: between words the mod joins ("Rare with Zeus"), and after a line that already ends in punctuation. `" "` for languages written with spaces, including Korean; `""` for Chinese and Japanese.
- `sentence`: put where the game breaks a line that has no punctuation. `". "` for European languages and Korean; `"。"` for Chinese and Japanese.

## Notes on some keys

- `ui.json`
  - `item.keyword`: a game term and its definition, read after a boon's description: "Blitz: hits again after 2 seconds". French puts a space before the colon.
  - `item.with`: after a duo boon's rarity, naming its other god or gods: "Duo with Hera". `{names}` is already a list. Use the preposition the game's own duo texts use.
  - `ui.position`: where the focused item sits in its list: "2 of 5".
  - `state.owned`: after a boon in a list of requirements when the player already has it.
  - `value.percent`: a percentage; follow the language's convention (`"{value} %"` in French and German).
  - `menu.save_slot`, `menu.delete_slot`: the main menu's save slots and their delete buttons, by number; use the game's word for a save slot.
- `input.json`: keyboard keys (`key.*`), mouse buttons (`mouse.*`) and controller buttons (`pad.*`). A key ending in `.macos` is used on the Mac in place of the plain one (Option for Alt, Command for the Windows key). Use the names printed on keyboards sold in that language's market (German Strg for Control, Entf for Delete). Controller button letters and symbols printed on the controller (A, B, X, Y, L1, ZR) stay as they are; translate only the descriptive ones (D-pad Left, Left Stick Press, Touchpad).
- `icons.json`: words for small pictures inside game text. A value beginning `game:` speaks the game's own text for that id, and a line break (`\n`) is a separator the game draws between two lines, read as a sentence break; copy both unchanged. Translate only plain words (`RightArrow`, "to", as in "level 1 to level 2").
- `settings.json`: the mod's own commands (`keys.*`), as listed in its settings. Use the imperative or noun form the game's own control names use in that language.

## Checking

- Run `scripts/locale-status.sh`. It must report no problems: none of a file that does not parse, a key English lacks, a placeholder set that differs from English, a plural with the wrong number of forms, or a folder that is not a game language. Then `scripts/test.sh`, which fails on the same problems.
- Ask the player to set the game to the language and listen to a menu and a boon choice. The player is the final check, as with everything the mod speaks.
