#!/bin/bash
# Capture App Store screenshots on the 6.9" iPhone simulator.
#
# App Store Connect only requires the 6.9" iPhone set (1320x2868); the smaller
# sizes are scaled from it. Uses the app's own debug launch arguments so each
# gameplay shot lands mid-run instead of on an empty first frame.
#
# Usage: tools/screenshots.sh [output-dir]
set -euo pipefail

DEVICE="iPhone 17 Pro Max"
BUNDLE_ID="com.zeyanlin.smallgame"
APP="build/Build/Products/Debug-iphonesimulator/SmallGame.app"
OUT="${1:-build/screenshots}"

# Seconds of autoplay before the shutter — long enough for the scene to fill
# with platforms / fish / enemies and for a score to appear.
SETTLE=12

[ -d "$APP" ] || { echo "Build first: make build" >&2; exit 1; }
mkdir -p "$OUT"

xcrun simctl boot "$DEVICE" 2>/dev/null || true
xcrun simctl bootstatus "$DEVICE" >/dev/null
xcrun simctl install "$DEVICE" "$APP"

shoot() {
    local name="$1"; shift
    xcrun simctl terminate "$DEVICE" "$BUNDLE_ID" 2>/dev/null || true
    xcrun simctl launch "$DEVICE" "$BUNDLE_ID" "$@" >/dev/null
    sleep "$SETTLE"
    xcrun simctl io "$DEVICE" screenshot --type=png "$OUT/$name.png" 2>/dev/null
    echo "  $name.png"
}

echo "Capturing to $OUT ..."
shoot 01-menu
shoot 02-tower    -autoplay tower    -tutorial.seen.tower YES
shoot 03-shaft    -autoplay shaft    -tutorial.seen.shaft YES
shoot 04-fishing  -autoplay fishing  -tutorial.seen.fishing YES
shoot 05-snowball -autoplay snowball -tutorial.seen.snowball YES
shoot 06-defense  -autoplay defense  -tutorial.seen.defense YES
shoot 07-swarm    -autoplay swarm    -tutorial.seen.swarm YES
shoot 08-raid     -autoplay raid     -tutorial.seen.raid YES
shoot 09-lab      -autoplay lab      -tutorial.seen.lab YES -lab.level 13 -lab.demo YES
shoot 10-train    -autoplay train    -tutorial.seen.train YES -train.demo YES
shoot 11-sweets   -autoplay sweets   -tutorial.seen.sweets YES -sweets.demo YES
shoot 12-fruit    -autoplay fruit    -tutorial.seen.fruit YES -fruit.demo YES
shoot 13-dash     -autoplay dash     -tutorial.seen.dash YES -dash.demo YES
shoot 14-boxes    -autoplay boxes    -tutorial.seen.boxes YES -boxes.demo YES -boxes.opponent 1
shoot 15-words    -autoplay words    -tutorial.seen.words YES -words.level 45 -words.demo YES
shoot 16-idioms   -autoplay idioms   -tutorial.seen.idioms YES -idioms.level 45 -idioms.demo YES
shoot 17-sudoku   -autoplay sudoku   -tutorial.seen.sudoku YES -sudoku.level 130 -sudoku.demo YES
shoot 18-envelopes -autoplay envelopes -tutorial.seen.envelopes YES -envelopes.demo YES
shoot 19-gomoku   -autoplay gomoku   -tutorial.seen.gomoku YES -gomoku.demo YES -gomoku.opponent 1
shoot 20-camp     -autoplay camp     -tutorial.seen.camp YES -camp.demo YES
shoot 21-flood    -autoplay flood    -tutorial.seen.flood YES -flood.demo YES
shoot 22-beetles  -autoplay beetles  -tutorial.seen.beetles YES -beetles.demo YES -beetles.stage 25
shoot 23-puppets  -autoplay puppets  -tutorial.seen.puppets YES -puppets.demo YES
shoot 24-island   -autoplay island   -tutorial.seen.island YES -island.demo YES
shoot 25-pet      -autoplay pet      -tutorial.seen.pet YES -pet.demo YES -pet.clock 120
shoot 26-quest    -autoplay quest    -tutorial.seen.quest YES -quest.demo YES
shoot 27-prism    -autoplay prism    -tutorial.seen.prism YES -prism.level 70 -prism.demo YES
shoot 28-paddy    -autoplay paddy    -tutorial.seen.paddy YES -paddy.demo YES -paddy.wave 12
shoot 29-alley    -autoplay alley    -tutorial.seen.alley YES -alley.demo YES
shoot 30-gallery  -autoplay gallery  -tutorial.seen.gallery YES -gallery.demo YES
shoot 31-marbles  -autoplay marbles  -tutorial.seen.marbles YES -marbles.mode pyramid -marbles.level 40 -marbles.demo YES
shoot 32-rails    -autoplay rails    -tutorial.seen.rails YES -rails.level 40 -rails.demo YES
shoot 33-magnets  -autoplay magnets  -tutorial.seen.magnets YES -magnets.level 60 -magnets.demo YES
shoot 34-rooftop  -autoplay rooftop  -tutorial.seen.rooftop YES -rooftop.demo YES
shoot 35-machine  -autoplay machine  -tutorial.seen.machine YES -machine.level 60 -machine.demo YES
shoot 36-pipes    -autoplay pipes    -tutorial.seen.pipes YES -pipes.mode puzzle -pipes.level 131 -pipes.demo YES
shoot 37-settings -showSettings YES

echo "Done. Review every shot before uploading — autoplay is a bot, not a demo."
