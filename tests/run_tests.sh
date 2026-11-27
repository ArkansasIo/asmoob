#!/bin/sh
# run_tests.sh - assembler + emulator + interpreter regression tests
set -u
cd "$(dirname "$0")/.."
ALT=build/altair; ROM=build/oscript.bin; fail=0
check() { if [ "$2" = "$3" ]; then echo "PASS  $1"; else echo "FAIL  $1"; fail=1; fi; }

out=$($ALT -q -t scripts/basics.os $ROM); check "basics.os output" "$out" "$(cat tests/expected/basics.out)"

printf 'print 1 / 0\n' > /tmp/oscript_err.os
$ALT -q -t /tmp/oscript_err.os $ROM >/dev/null; check "error stop code (A=EEH)" "$?" "1"

out=$(printf 'let x = 20\nprint x * 2 + 2\nprint nope\nprint "ok"\n' | $ALT -q -s 01 $ROM | tr -d '\n')
case "$out" in *42*"undefined variable 'nope'"*ok*) r=1;; *) r=0;; esac
check "immediate mode survives errors" "$r" "1"

# game console API: VRAM round trip, patterns, sprites, random range, pad
cat > /tmp/oscript_vid.os <<'EOF'
Video.cls()
Video.tile(3, 4, 65, 2)
Video.text(10, 7, "HI" + 5)
Video.pattern(200, "0102040810204080")
Video.tile(31, 29, 200)
Video.sprite(5, 100, 50, 135, 1).hide(5)
print Video.get(3, 4) + " " + Video.get(10, 7) + Video.get(12, 7) + " " + Video.get(31, 29)
let i = 0
let ok = 1
while i < 50
  let r = 6.random()
  if r < 0 or r > 5
    ok = 0
  end
  i = i + 1
end
print "random " + ok + " pad " + Pad.state() + " " + Pad.left() + " " + 0.random()
print Video.className() + " " + Pad.isA("Object")
Video.frame()
EOF
out=$($ALT -q -t /tmp/oscript_vid.os $ROM | tail -4 | tr '\n' '|')
check "console Video/Pad API" "$out" "65 7253 200|random 1 pad 0 0 0|Video 1|OK|"

out=$($ALT -q -t tests/lang.os $ROM); check "language: elif/for/functions/List/strings" "$out" "$(cat tests/expected/lang.out)"

# runtime errors of the newer statements
errs=""
for prog in 'def r(n)\n  return r(n + 1)\nend\nprint r(0)\n' 'break\n' 'return 1\n' 'print nope(1)\n' \
            'let l = List.new(2)\nprint l.get(5)\n' 'for i = 1 to 3 step 0\nend\n'; do
  printf "$prog" > /tmp/oscript_e.os
  errs="$errs$($ALT -q -t /tmp/oscript_e.os $ROM | grep ERROR | sed 's/.*: //')|"
done
check "language errors" "$errs" "function calls nested too deeply|'break' or 'continue' outside a loop|'return' outside a function|undefined function 'nope'|list index out of range|step must not be 0|"

# sound chip registers (notes don't time out without a display)
printf 'Sound.tone(0, 440, 10)\nSound.noise(5)\nprint "" + Sound.playing(0) + Sound.playing(1) + Sound.playing(2)\nSound.off(0)\nprint "" + Sound.playing(0) + Sound.playing(2)\nSound.off()\nprint Sound.playing(2)\n' > /tmp/oscript_snd.os
out=$($ALT -q -t /tmp/oscript_snd.os $ROM | tail -4 | tr '\n' '|')
check "console Sound API" "$out" "101|01|0|OK|"

# system board: without a console there are no games and the clocks read 0
printf 'let g = List.new(0, 4)\nprint "" + System.games(g) + g.length() + System.frames() + System.seconds() + " " + System.version()\nSystem.boot(0)\nSystem.home()\nprint "still here"\n' > /tmp/oscript_sys.os
out=$($ALT -q -t /tmp/oscript_sys.os $ROM | tail -3 | tr '\n' '|')
check "console System API (no console)" "$out" "0000 1.0|still here|OK|"

if [ -f tests/cputests/TST8080.COM ]; then
  ${CC:-cc} -O2 -o build/cpm_harness tests/cpm_harness.c emu/cpu8080.c
  for t in TST8080 8080PRE CPUTEST; do
    out=$(build/cpm_harness tests/cputests/$t.COM)
    case "$out" in *OPERATIONAL*|*complete*|*"CPU TESTS OK"*) r=1;; *) r=0;; esac
    check "CPU diagnostic $t" "$r" "1"
  done
else
  echo "SKIP  CPU diagnostics (put TST8080.COM, 8080PRE.COM, CPUTEST.COM in tests/cputests/)"
fi

if [ -n "${OSCRIPT_DB_TEST:-}" ]; then
  out=$($ALT -q -t scripts/library.os $ROM | tail -1)
  check "MySQL library.os" "$out" "OK"
fi
exit $fail
