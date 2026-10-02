#!/bin/bash
# Reports on the mod's string tables (locale/<language>/*.json): every
# problem in any language (the same checks as tests/translations_test.lua),
# then, for each language or the ones given, the English keys it still
# lacks.
#
#   scripts/locale-status.sh            every language
#   scripts/locale-status.sh de ru      the given languages
set -euo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
lua="$repo/target/lua52"
if [ ! -x "$lua" ]; then
	"$repo/scripts/test.sh" tests/json_test.lua >/dev/null
fi

cd "$repo"
"$lua" - "$@" <<'LUA'
package.path = "lua/?.lua;" .. package.path
local translations = dofile("tests/translations.lua")(require)
local problems = translations.problems()
if #problems == 0 then
    print("No problems.")
else
    print(#problems .. " problems:")
    for _, line in ipairs(problems) do
        print("  " .. line)
    end
end
local languages = { ... }
if #languages == 0 then
    for _, language in ipairs(translations.languages()) do
        if language ~= "en" then
            languages[#languages + 1] = language
        end
    end
end
for _, language in ipairs(languages) do
    local missing = translations.missing(language)
    print(string.format("%s: %d keys missing", language, #missing))
    for _, key in ipairs(missing) do
        print("  " .. key)
    end
end
LUA
