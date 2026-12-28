#!/opt/homebrew/bin/bash
# Shrinks the bundled sprites with pngquant (256-colour palette, alpha kept).
# Run after any make_*.py that writes into SmallGame/Resources/Sprites.
# Already-palette PNGs are skipped, so reruns only touch new or redrawn files;
# a file pngquant can't keep at quality 85+ stays as it is.
#
#   tools/squash_png.sh [file.png ...]     # default: every sprite
#
# Needs: brew install pngquant
cd "$(dirname "$0")/.." || exit 1
command -v pngquant >/dev/null || { echo "pngquant missing: brew install pngquant"; exit 1; }
(($#)) || set -- SmallGame/Resources/Sprites/*.png
done=0 kept=0 skipped=0 before=0 after=0
for f in "$@"; do
  if [[ $(xxd -s 25 -l 1 -p "$f") == 03 ]]; then skipped=$((skipped + 1)); continue; fi
  size=$(stat -f%z "$f")
  pngquant --quality 85-100 --speed 1 --strip --skip-if-larger -f --ext .png "$f"
  case $? in
    0) done=$((done + 1)); before=$((before + size)); after=$((after + $(stat -f%z "$f"))) ;;
    98|99) kept=$((kept + 1)) ;;
    *) echo "pngquant failed: $f"; exit 1 ;;
  esac
done
echo "squashed $done ($((before / 1024)) KB -> $((after / 1024)) KB), kept $kept, already palette $skipped"
