#!/bin/sh
# Prepara Testo da regalare: app per Mac nuovi e vecchi (Apple e Intel) + istruzioni, in uno zip sulla Scrivania.
set -e
cd "$(dirname "$0")"
P=build/pacchetto; APP="$P/Testo.app"
rm -rf "$P"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
for a in arm64 x86_64; do swiftc -O -swift-version 5 -target $a-apple-macos14 main.swift -o "$P/Testo-$a"; done
lipo -create "$P/Testo-arm64" "$P/Testo-x86_64" -output "$APP/Contents/MacOS/Testo"
cp Info.plist "$APP/Contents/"; cp index.html "$APP/Contents/Resources/"
codesign --force --sign - "$APP"
cat > "$P/Leggimi.txt" <<'TXT'
TESTO — i testi di Spotify sul Mac, riga per riga

1. Trascina «Testo» nella cartella Applicazioni.
2. La prima volta: clic DESTRO su Testo → Apri → Apri.
   (Il Mac avvisa perché l'app non viene dall'App Store. Se non compare «Apri»:
   Impostazioni di Sistema → Privacy e sicurezza → in fondo «Apri comunque».)
3. Quando chiede di controllare Spotify, premi OK.
4. Fai partire una canzone su Spotify: Testo si apre da solo.
   Icona a forma di nota musicale in alto nella barra; ⌃⌥T la apre e la chiude.
   Impostazioni: il tasto con le levette in alto a destra.

Serve macOS 14 o più recente e l'app Spotify per Mac.

I TESTI
- Quando una canzone parte, Testo cerca il testo in un archivio gratuito (LRCLIB)
  e lo salva sul Mac: la prima volta ci mette un secondo, poi è istantaneo.
- Circa 95 canzoni su 100 (con parole) hanno il testo a tempo, riga per riga.
- Se in basso a destra c'è un avviso piccolo:
  «altra versione» = testo di una versione un po' diversa, può andare un po' fuori tempo;
  «adattato alla velocità» = versione slowed/sped up, tempi adattati;
  «scorrimento stimato» = testo giusto ma senza tempi, le righe scorrono a stima.
- Mancano soprattutto rap di nicchia e remix: lì compare «non ho trovato il testo».
- Clic su una riga = la canzone va a quel punto. Con mouse o trackpad scorri tutto il testo.
- Con casse o cuffie Bluetooth il testo può arrivare un filo prima:
  Impostazioni → Sincronia → + o −. Viene ricordato per ogni cassa/cuffia.

COSE BELLE DA PROVARE
- Clic sulla copertina: grande al centro ↔ copertina a sinistra e testo a destra.
- Luna in alto a destra (o tasto S): StandBy, ora grande e schermo intero.
- Impostazioni → Sfondo «Colore»: sfondo che si muove con i colori della copertina.
- Impostazioni → Copertina → «Copertina viva»: la copertina ondeggia piano come l'acqua.
- Tasti: spazio pausa · ← → canzone · ↑ ↓ volume · V vista · F schermo intero · esc chiudi.
TXT
rm -f ~/Desktop/Testo.zip
(cd "$P" && ditto -c -k --sequesterRsrc Testo.app Leggimi.txt ~/Desktop/Testo.zip 2>/dev/null || zip -qry ~/Desktop/Testo.zip Testo.app Leggimi.txt)
echo "Pronto: ~/Desktop/Testo.zip"
