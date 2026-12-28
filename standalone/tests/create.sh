#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
root="$PWD"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
"$root/standalone/plasma" create firstapp
test -f firstapp/src/main.blood
test -f firstapp/src/package.blood
BLOOD_APP="$tmp/firstapp"
source "$root/standalone/identity.sh"
test "$android_id" = dev.bloodnative.plasma.firstapp
test "$ios_id" = "$android_id"
test "$scheme" = plasmafirstapp
echo existing > firstapp/src/main.blood
for name in firstapp 'first app' 123 ../outside 'bad&name'; do
  if "$root/standalone/plasma" create "$name" 2>/dev/null; then exit 1; fi
done
test "$(cat firstapp/src/main.blood)" = existing
echo 'bad&name' > firstapp/plasma.name
if (source "$root/standalone/identity.sh") 2>/dev/null; then exit 1; fi
BLOOD_APP="$root/examples/tour"
source "$root/standalone/identity.sh"
test "$android_id" = dev.bloodnative.tour
test "$ios_id" = dev.bloodnative.tour.standalone
test "$scheme" = bloodtour
mkdir -p "$tmp/standalone/ios"
cp "$root"/standalone/{build,run} "$tmp/standalone/"
printf '%s\n' '#!/bin/bash' 'exit 0' > "$tmp/standalone/ios/run.sh"
chmod +x "$tmp/standalone/ios/run.sh"
for entry in build run; do
  if "$tmp/standalone/$entry" ios "$tmp/not-an-app" 2>/dev/null; then exit 1; fi
done
echo "Passed creation, validation, app identity and Tour defaults"
