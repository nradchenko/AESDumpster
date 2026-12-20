#!/usr/bin/env bash
# AESDumpster end-to-end tests (Linux build; the mingw Windows build is
# cross-compiled always and executed under wine when available).
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "FAIL: $1" >&2; exit 1; }

# Build fresh binaries.
make clean >/dev/null
make >/dev/null
make windows >/dev/null

# Generate fixtures in a mktemp dir under /tmp (no in-script cleanup; left
# for systemd-tmpfiles to age out).
TMPDIR_FIXTURE=$(mktemp -d)
FIXTURE="$TMPDIR_FIXTURE/fixture.bin"
ZEROS="$TMPDIR_FIXTURE/zeros.bin"
head -c 256 /dev/zero > "$ZEROS"
KEY=$(python3 tests/gen_fixture.py "$FIXTURE")
echo "Expected key: 0x$KEY"

# 1. Positive: fixture yields the expected key.
out=$(./aesdumpster "$FIXTURE" </dev/null)
echo "$out" | grep -q "0x$KEY" || fail "expected key not found in positive test"
echo "PASS: positive"

# 2. Negative: all-zeros file reports no keys.
out=$(./aesdumpster "$ZEROS" </dev/null)
echo "$out" | grep -q "There were no keys to be found" || fail "negative test did not report missing keys"
echo "PASS: negative"

# 3. Multi-file: both files processed in one invocation.
out=$(./aesdumpster "$FIXTURE" "$ZEROS" </dev/null)
echo "$out" | grep -q "0x$KEY" || fail "multi-file test: key missing"
echo "$out" | grep -q "There were no keys to be found" || fail "multi-file test: zeros file not processed"
echo "PASS: multi-file"

# 4. No args: prints usage instructions.
out=$(./aesdumpster </dev/null)
echo "$out" | grep -q "Usage:" || fail "no-args test: usage not printed"
echo "PASS: no-args"

# 5. Windows binary under wine finds the same key (Z: maps to / in wine).
# The Windows build is best effort: skipped when wine is absent or when
# AESDUMPSTER_SKIP_WINE=1 (set by CI, which installs no wine).
if [ "${AESDUMPSTER_SKIP_WINE:-0}" = 1 ] || ! command -v wine >/dev/null 2>&1; then
  echo "SKIP: windows-under-wine (no wine)"
else
  out=$(wine aesdumpster.exe "Z:$FIXTURE" </dev/null 2>/dev/null)
  echo "$out" | grep -q "0x$KEY" || fail "wine test: key not found"
  echo "PASS: windows-under-wine"
fi

# 6. --help prints usage.
out=$(./aesdumpster --help </dev/null)
echo "$out" | grep -q "Usage: aesdumpster" || fail "--help test: usage not printed"
echo "PASS: help-flag"

# 7. --version prints name and a version string.
out=$(./aesdumpster --version </dev/null)
echo "$out" | grep -qE "^AESDumpster .+" || fail "--version test: version not printed"
echo "PASS: version-flag"

# 8. Unreadable file: error on stderr, remaining files still scanned, exit 1.
rc=0
out=$(./aesdumpster "$TMPDIR_FIXTURE/missing.bin" "$FIXTURE" </dev/null 2>"$TMPDIR_FIXTURE/err.txt") || rc=$?
[ "$rc" -eq 1 ] || fail "missing-file test: expected exit 1, got $rc"
grep -q "missing.bin: cannot open: No such file or directory" "$TMPDIR_FIXTURE/err.txt" || fail "missing-file test: error not on stderr"
echo "$out" | grep -q "0x$KEY" || fail "missing-file test: next file not scanned"
echo "PASS: missing-file"

# 9. Many files under a low fd limit: each file must be closed after reading.
FILES=(); for _ in $(seq 32); do FILES+=("$FIXTURE"); done
out=$( (ulimit -n 16; ./aesdumpster "${FILES[@]}" </dev/null) ) || fail "fd-limit test: non-zero exit (file descriptor leak?)"
[ "$(echo "$out" | grep -c "0x$KEY")" -eq 32 ] || fail "fd-limit test: not every file was scanned"
echo "PASS: fd-limit"

# 10. Empty file: no keys, not an error.
EMPTY="$TMPDIR_FIXTURE/empty.bin"
: > "$EMPTY"
out=$(./aesdumpster "$EMPTY" </dev/null) || fail "empty-file test: non-zero exit"
echo "$out" | grep -q "There were no keys to be found" || fail "empty-file test: no-keys message missing"
echo "PASS: empty-file"

# 11. Directory: rejected with an error instead of a bogus allocation.
rc=0
./aesdumpster "$TMPDIR_FIXTURE" </dev/null >/dev/null 2>"$TMPDIR_FIXTURE/err.txt" || rc=$?
[ "$rc" -eq 1 ] || fail "directory test: expected exit 1, got $rc"
grep -q "cannot read: Is a directory" "$TMPDIR_FIXTURE/err.txt" || fail "directory test: error not reported"
echo "PASS: directory"

# 12. Pipes: /dev/stdin and process substitution have no size up front. The
# key sits after 3 MiB of padding so the stream buffer has to grow.
out=$(cat "$FIXTURE" | ./aesdumpster /dev/stdin) || fail "stdin-pipe test: non-zero exit"
echo "$out" | grep -q "0x$KEY" || fail "stdin-pipe test: key not found"
out=$(./aesdumpster <(head -c 3145728 /dev/zero; cat "$FIXTURE") </dev/null) || fail "process-substitution test: non-zero exit"
echo "$out" | grep -q "0x$KEY" || fail "process-substitution test: key not found"
echo "PASS: pipes"

echo "All tests passed."