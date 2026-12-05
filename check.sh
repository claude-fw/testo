#!/bin/sh
# Builds Testo without installing it and runs quick checks. Prints one "OK name" / "FAIL name" line per check.
cd "$(dirname "$0")"
t() { if eval "$2" >/dev/null 2>&1; then echo "OK $1"; else echo "FAIL $1"; FAILED=1; fi; }
FAILED=0
t build          "NO_INSTALL=1 ./build.sh"
t bundle         "test -x build/Testo.app/Contents/MacOS/Testo && test -f build/Testo.app/Contents/Resources/index.html"
t plist          "plutil -lint Info.plist"
t url-scheme     "plutil -extract CFBundleURLTypes.0.CFBundleURLSchemes.0 raw Info.plist | grep -qx testo"
t signature      "codesign --verify build/Testo.app"
if command -v node >/dev/null 2>&1; then
  JS=$(mktemp -d)/page.mjs
  python3 -c "import re;print('\n'.join(re.findall(r'<script>(.*?)</script>',open('index.html').read(),re.S)))" > "$JS"
  t page-syntax  "node --check '$JS'"
  # the lyrics helpers, run on their own: LRC parsing, title cleaning, artist splitting
  python3 -c "import re;s=open('$JS').read();a=s.index('const norm=');b=s.index('async function cercaTesto');print(s[a:b])" > "$JS.lib.mjs"
  cat >> "$JS.lib.mjs" <<'EOF'
const r=leggiLrc("[00:01.50]one\n[00:03.00]two\n[01:00.25][01:10.00]chorus");
if(r.length!==4||r[0][0]!==1.5||r[2][1]!=="chorus"||r[3][0]!==70)throw 1;
if(pulisci2("Song (feat. Someone) - Slowed")!=="Song")throw 2;
if(pulisci2("Track - Remastered 2011")!=="Track")throw 3;
if(artisti("A, B & C feat. D").length!==4)throw 4;
if(!VELOCE.test("Name - Sped Up"))throw 5;
EOF
  t lyrics-helpers "node '$JS.lib.mjs'"
else
  echo "SKIP page checks (Node.js not installed)"
fi
exit $FAILED
