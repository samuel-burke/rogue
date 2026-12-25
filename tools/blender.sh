#!/bin/zsh
# Blender for everybody who works here at the same time: one run after another, because this
# Mac has 8 GB. Waits for its turn. Use it for bakes and renders:  tools/blender.sh -b -P build_x.py -- OUT
exec /usr/bin/lockf -k /tmp/rogue-blender.lock /Applications/Blender.app/Contents/MacOS/Blender "$@"
