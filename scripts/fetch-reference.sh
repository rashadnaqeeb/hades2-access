#!/bin/bash
# Recreates reference/ (gitignored): third-party sources kept for study, at
# the exact commits the docs were written against. Safe to rerun; existing
# folders are left alone.
#
# Hell2Modding and its base are kept only as a record of Windows offsets and
# symbol names; the mod does not use or depend on them (see CLAUDE.md).
set -euo pipefail

cd "$(dirname "$0")/.."
mkdir -p reference

fetch() {
	local name="$1" url="$2" commit="$3"
	if [ -d "reference/$name" ]; then
		echo "reference/$name exists, skipped"
		return
	fi
	git clone --quiet "$url" "reference/$name"
	if [ -n "$commit" ]; then
		git -C "reference/$name" checkout --quiet "$commit"
	fi
	echo "reference/$name at ${commit:-latest}"
}

fetch Hell2Modding https://github.com/SGG-Modding/Hell2Modding.git d0fd25ceec6ab614f33f9506568908b76e39d944
fetch ReturnOfModdingBase https://github.com/xiaoxiao921/ReturnOfModdingBase.git 693360501a0b5309e302956fca1c5aaf528da441
fetch lua-fork-hades2 https://github.com/xiaoxiao921/lua-fork-hades2.git e2f0a33c52c18516c61b6fedfd6b518c5f0fbdb5
fetch ModUtil https://github.com/SGG-Modding/ModUtil.git 3ee4392d6580fe3cbc45b7d8eeba67d978511552
fetch ENVY https://github.com/SGG-Modding/ENVY.git 93ca793f6845f2811110202bb2e80d26374a783c
fetch Hades2ModTemplate https://github.com/SGG-Modding/Hades2ModTemplate.git 6c5ab52f004f844c9bd07203597bbc5fa151b4d4
fetch hades2-mac-mods https://github.com/Artlyn-dev/hades2-mac-mods.git e5ebbd3b2a3351557dbcee245d4af9964b3f1ad3
# The Mac copy came from a release package (0.2.1); the source repository is
# fetched at its latest commit instead.
fetch hades2-mod-extension https://github.com/Hades2-coop-project/hades2-mod-extension.git ""
