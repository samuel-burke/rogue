#!/bin/sh
# The plugs were HANDS, EYES and VOICE. Samuel, Dec 24: "Let's go with strike radar
# comms." Run this once in a branch that still has the old names, after merging:
#
#   sh tools/rename_plugs.sh
#
# It changes the ids in code, tests and tools. It leaves alone what only looks like
# one ("ALL HANDS", "STEADY VOICE"). Safe to run twice.
set -e
cd "$(dirname "$0")/.."
FILES=$(git ls-files 'src/*.luau' 'tests_pure/*.luau' 'tools/*.luau')
for pair in HANDS:STRIKE EYES:RADAR VOICE:COMMS; do
	old=${pair%%:*}
	new=${pair##*:}
	# shellcheck disable=SC2086
	perl -pi -e "s/\"$old\"/\"$new\"/g; s/(?<![A-Z_])$old( = (?!VOICES))/$new\$1/g; s/pull $old\b/pull $new/g; s/Strike$old\b/Strike$new/g; s/\.$old\b/.$new/g" $FILES
done
