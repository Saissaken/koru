#!/bin/bash
# Rehearses the move from ad-hoc to Developer ID signing without an Apple account, on a CI Mac:
# setup.sh with a stand-in for Apple's pages, release.sh with the throwaway certificate it made,
# then upgrade-test.sh from the published ad-hoc build, by hand and through Sparkle itself.
# Expects the published Koru.zip and Koru.dmg in the current folder.
#
# What it can't show, because only Apple's certificate has it: the Team ID, library validation,
# notarization and Gatekeeper. The trial run of developer-id.yml covers those.
set -euo pipefail
[[ -n "${GITHUB_ACTIONS:-}" ]] || { echo "Only for CI: it trusts a throwaway certificate."; exit 1; }
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"
export REHEARSAL=1
ssl() { /usr/bin/openssl "$@"; }

echo "::group::setup.sh, with a stand-in for Apple's pages"
mkdir -p fake/bin && FAKE="$PWD/fake"
ssl req -x509 -newkey rsa:2048 -nodes -days 2 -subj "/CN=Rehearsal Authority/OU=G2" \
  -keyout fake/ca.key -out fake/ca.pem 2>/dev/null
sudo security add-trusted-cert -d -r trustRoot -k /Library/Keychains/System.keychain fake/ca.pem
printf 'keyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\n' > fake/leaf.ext
cat > fake/bin/open <<STUB
#!/bin/bash
mkdir -p "\$HOME/Downloads"
case "\$1" in
  *certificates/add)
    /usr/bin/openssl req -in "\$HOME/Desktop/Koru.certSigningRequest" -noout -verify 2>/dev/null
    /usr/bin/openssl req -in "\$HOME/Desktop/Koru.certSigningRequest" -noout -pubkey > "$FAKE/pub.pem"
    /usr/bin/openssl req -new -key "\$HOME/.koru-signing/key.pem" -subj "/CN=Developer ID Application: Koru Rehearsal" -out "$FAKE/leaf.csr"
    /usr/bin/openssl x509 -req -in "$FAKE/leaf.csr" -CA "$FAKE/ca.pem" -CAkey "$FAKE/ca.key" -set_serial 7 -days 2 \\
      -extfile "$FAKE/leaf.ext" -outform DER -out "\$HOME/Downloads/developerID_application.cer" 2>/dev/null ;;
  *integrations/api) echo rehearsal > "\$HOME/Downloads/AuthKey_REHEARSAL0.p8" ;;
esac
STUB
# setup.sh copies the secret, then empties the clipboard.
printf '#!/bin/bash\nvalue=$(cat)\nif [[ -n "$value" ]]; then printf %%s "$value" > "%s/secret"; fi\n' "$FAKE" > fake/bin/pbcopy
chmod +x fake/bin/*
mkdir -p "$HOME/Desktop"
printf '\n\nnot-an-issuer\n00000000-0000-0000-0000-000000000000\n\n' | PATH="$FAKE/bin:$PATH" "$SCRIPTS/setup.sh"
DEVELOPER_ID_KEYS=$(cat fake/secret)
export DEVELOPER_ID_KEYS
echo "::endgroup::"

echo "::group::An ad-hoc Koru that updates from this Mac, with a throwaway update key"
rm -rf old && mkdir old && ditto -x -k Koru.zip old
SEED=$(ssl rand -base64 32)
PUBLIC=$(SEED="$SEED" SCRIPTS="$SCRIPTS" python3 -c '
import base64, os, sys
sys.dont_write_bytecode = True
sys.path.insert(0, os.environ["SCRIPTS"] + "/..")
import sparkle_sign
print(base64.b64encode(sparkle_sign.secret_from_export(os.environ["SEED"])[2]).decode())')
point_here() {
  local plist="$1/Contents/Info.plist"
  /usr/libexec/PlistBuddy -c "Set :SUPublicEDKey $PUBLIC" -c "Set :SUFeedURL http://127.0.0.1:8765/appcast.xml" \
    -c "Add :NSAppTransportSecurity dict" -c "Add :NSAppTransportSecurity:NSAllowsArbitraryLoads bool true" "$plist"
}
point_here old/Koru.app
# The new build: the same one, still ad hoc here, signed below as the release would.
rm -rf next && mkdir next && ditto old/Koru.app next/Koru.app
BUILD=$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' old/Koru.app/Contents/Info.plist)
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $((BUILD - 1))" old/Koru.app/Contents/Info.plist
"$SCRIPTS/../sign-adhoc.sh" old/Koru.app
"$SCRIPTS/../sign-adhoc.sh" next/Koru.app
rm Koru.zip && ditto -c -k --keepParent next/Koru.app Koru.zip
echo "::endgroup::"

echo "::group::release.sh"
"$SCRIPTS/release.sh"
[[ -s Koru.zip && -s Koru.dmg ]]
hdiutil verify Koru.dmg -quiet
echo "::endgroup::"
rm -rf new && mkdir new && ditto -x -k Koru.zip new
codesign -dvv new/Koru.app 2>&1 | grep -E "Authority|Identifier|flags"

mkdir -p feed && cp Koru.zip feed/
printf 'SUPublicEDKey: %s\n' "$PUBLIC" > fake/key.yml
SIGNATURE=$(SPARKLE_KEY="$SEED" python3 -I "$SCRIPTS/../sparkle_sign.py" sign Koru.zip fake/key.yml)
cat > feed/appcast.xml <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel><title>Koru</title><item>
<title>Koru $BUILD</title><sparkle:version>$BUILD</sparkle:version><sparkle:shortVersionString>$BUILD</sparkle:shortVersionString>
<enclosure url="http://127.0.0.1:8765/Koru.zip" length="$(stat -f%z Koru.zip)" type="application/octet-stream" sparkle:edSignature="$SIGNATURE"/>
</item></channel></rss>
XML
(cd feed && exec python3 -m http.server 8765 --bind 127.0.0.1) > feed.log 2>&1 &
SERVER=$!
trap 'kill $SERVER 2>/dev/null; cat feed.log' EXIT

"$SCRIPTS/upgrade-test.sh" sparkle old/Koru.app new/Koru.app
"$SCRIPTS/upgrade-test.sh" swap old/Koru.app new/Koru.app
