// Testo: il testo della canzone di Spotify, riga per riga, da un'icona nella barra dei menu.
import Cocoa
import WebKit
import Carbon.HIToolbox
import ServiceManagement
import CoreAudio

let SPOTIFY = "com.spotify.client"
let D = UserDefaults.standard

/// Nome dell'uscita audio attuale (casse del Mac, cuffie, cassa Bluetooth...).
func uscitaAudio() -> String {
    var id = AudioDeviceID(0)
    var size = UInt32(MemoryLayout<AudioDeviceID>.size)
    var a = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                                       mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr else { return "" }
    var nome: Unmanaged<CFString>?
    size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    a.mSelector = kAudioObjectPropertyName
    guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &nome) == noErr, let n = nome else { return "" }
    return n.takeRetainedValue() as String
}

/// Testi già trovati, salvati sul Mac: si caricano subito e anche senza internet.
final class Archivio: NSObject, WKScriptMessageHandlerWithReply {
    let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Testo/testi")
    override init() { super.init(); try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
    func file(_ id: String) -> URL {
        dir.appendingPathComponent(id.replacingOccurrences(of: "[^A-Za-z0-9]", with: "_", options: .regularExpression) + ".json")
    }
    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage,
                               replyHandler: @escaping (Any?, String?) -> Void) {
        guard let d = m.body as? [String: Any], let id = d["id"] as? String, !id.isEmpty else { return replyHandler(nil, nil) }
        if let v = d["v"] as? String { try? v.write(to: file(id), atomically: true, encoding: .utf8); return replyHandler(nil, nil) }
        replyHandler(try? String(contentsOf: file(id), encoding: .utf8), nil)
    }
}

/// Voce di menu che esegue una funzione.
final class Voce: NSMenuItem {
    let fa: () -> Void
    init(_ titolo: String, segno: Bool? = nil, tasto: String = "", _ fa: @escaping () -> Void) {
        self.fa = fa
        super.init(title: titolo, action: #selector(vai), keyEquivalent: tasto)
        target = self
        if let segno { state = segno ? .on : .off }
    }
    required init(coder: NSCoder) { fatalError() }
    @objc func vai() { fa() }
}

final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, WKScriptMessageHandler {
    var item: NSStatusItem!
    var win: NSWindow!
    var web: WKWebView!
    var timer: Timer?
    var hotKey: EventHotKeyRef?
    var nascondiDopoSchermoIntero = false
    /// Spotify si interroga su una coda a parte: così mouse e tasti non aspettano mai la sua risposta.
    let coda = DispatchQueue(label: "spotify", qos: .userInitiated)
    var leggi: NSAppleScript?
    var inLettura = false
    let SCRIPT = """
        tell application id "com.spotify.client"
            set t to current track
            return {player state as text, name of t, artist of t, album of t, duration of t, player position, artwork url of t, id of t, shuffling, repeating, sound volume}
        end tell
        """

    var spotifyAperto: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: SPOTIFY).isEmpty }
    func opzione(_ k: String, _ base: Bool = false) -> Bool { D.object(forKey: k) as? Bool ?? base }
    func cambia(_ k: String, _ base: Bool = false) { D.set(!opzione(k, base), forKey: k) }

    /// Finestra e icona servono già qui: se Testo è chiuso, testo://… arriva prima di didFinishLaunching.
    func applicationWillFinishLaunching(_ n: Notification) { creaFinestra(); creaIcona() }

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.accessory)  // niente icona nel Dock
        creaScorciatoia()
        let ws = NSWorkspace.shared.notificationCenter
        let eSpotify = { (n: Notification) in
            (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == SPOTIFY
        }
        ws.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [unowned self] n in
            guard eSpotify(n) else { return }
            if opzione("apriConSpotify", true) { mostra(attiva: false) }
            aggiornaTimer()
        }
        ws.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [unowned self] n in
            guard eSpotify(n) else { return }
            nascondi(); item.button?.title = ""; manda(["chiuso": true])
        }
        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.spotify.client.PlaybackStateChanged"), object: nil, queue: .main) { [unowned self] _ in
            if timer != nil { leggiSpotify() }
        }
        if spotifyAperto && opzione("apriConSpotify", true) { mostra(attiva: false) }
    }

    /// testo://mostra (apre), testo://nascondi, testo://cambia: così altre app e script possono aprire Testo.
    func application(_ application: NSApplication, open urls: [URL]) {
        for u in urls {
            switch u.host {
            case "nascondi": nascondi()
            case "cambia": toggle()
            case "standby": mostra(attiva: true); standbyQuandoPronta()
            default: mostra(attiva: true)
            }
        }
    }

    /// All'avvio la pagina può non essere ancora caricata: riprova finché è pronta.
    func standbyQuandoPronta(_ tentativi: Int = 30) {
        web.evaluateJavaScript("!!(window.standby&&(standby(true),1))") { [weak self] ok, _ in
            if ok as? Bool != true && tentativi > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self?.standbyQuandoPronta(tentativi - 1) }
            }
        }
    }

    // MARK: finestra

    func creaFinestra() {
        win = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1100, height: 660),
                       styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                       backing: .buffered, defer: false)
        win.title = "Testo"; win.titleVisibility = .hidden; win.titlebarAppearsTransparent = true
        win.isReleasedWhenClosed = false; win.isOpaque = false; win.backgroundColor = .clear
        win.isMovableByWindowBackground = true
        win.collectionBehavior = [.fullScreenPrimary]
        win.minSize = NSSize(width: 380, height: 240)
        win.level = opzione("davanti") ? .floating : .normal
        win.delegate = self
        if !win.setFrameUsingName("Testo") { win.center() }
        win.setFrameAutosaveName("Testo")
        NotificationCenter.default.addObserver(forName: NSWindow.didExitFullScreenNotification, object: win, queue: .main) { [unowned self] _ in
            web.evaluateJavaScript("window.standby&&standby(false,true)")
        }
        if !NSScreen.screens.contains(where: { $0.visibleFrame.contains(win.frame) }) { win.center() }

        let vetro = NSVisualEffectView()  // sfoca il vero desktop dietro la finestra
        vetro.material = .hudWindow; vetro.blendingMode = .behindWindow; vetro.state = .active
        win.contentView = vetro

        var imp = D.string(forKey: "imp") ?? "{}"
        if (try? JSONSerialization.jsonObject(with: Data(imp.utf8))) == nil { imp = "{}" }
        let cfg = WKWebViewConfiguration()
        cfg.userContentController.add(self, name: "app")
        cfg.userContentController.addScriptMessageHandler(Archivio(), contentWorld: .page, name: "archivio")
        cfg.userContentController.addUserScript(WKUserScript(source: "window.IMP=\(imp)", injectionTime: .atDocumentStart, forMainFrameOnly: true))
        cfg.preferences.inactiveSchedulingPolicy = .none
        web = WKWebView(frame: vetro.bounds, configuration: cfg)
        web.autoresizingMask = [.width, .height]
        web.setValue(false, forKey: "drawsBackground")
        vetro.addSubview(web)

        // striscia in alto per trascinare la finestra (lascia liberi i tasti a destra)
        let b = vetro.bounds
        let presa = NSView(frame: NSRect(x: 0, y: b.height - 34, width: b.width - 170, height: 34))
        presa.autoresizingMask = [.width, .minYMargin]
        vetro.addSubview(presa)

        let html = Bundle.main.url(forResource: "index", withExtension: "html")!
        web.loadFileURL(html, allowingReadAccessTo: html.deletingLastPathComponent())
        stile(imp)
    }

    func stile(_ imp: String) {
        let d = (try? JSONSerialization.jsonObject(with: Data(imp.utf8))) as? [String: Any]
        win.appearance = NSAppearance(named: d?["stile"] as? String == "chiaro" ? .aqua : .darkAqua)
    }

    func toggle() { win.isVisible && NSApp.isActive && !win.isMiniaturized ? nascondi() : mostra(attiva: true) }

    func mostra(attiva: Bool) {
        if win.isMiniaturized { win.deminiaturize(nil) }
        if attiva { NSApp.activate(); win.makeKeyAndOrderFront(nil) } else { win.orderFrontRegardless() }
        aggiornaTimer(); leggiSpotify()
    }

    func nascondi() {
        if win.styleMask.contains(.fullScreen) { nascondiDopoSchermoIntero = true; win.toggleFullScreen(nil); return }
        win.orderOut(nil); aggiornaTimer()
    }

    func windowDidExitFullScreen(_ n: Notification) {
        if nascondiDopoSchermoIntero { nascondiDopoSchermoIntero = false; win.orderOut(nil); aggiornaTimer() }
    }
    func windowWillClose(_ n: Notification) { DispatchQueue.main.async { self.aggiornaTimer() } }
    func windowDidMiniaturize(_ n: Notification) { aggiornaTimer() }
    func windowDidDeminiaturize(_ n: Notification) { aggiornaTimer() }

    // MARK: icona, menu, scorciatoia

    func creaIcona() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName: "music.note", accessibilityDescription: "Testo")
        item.button?.imagePosition = .imageLeading
        item.button?.target = self
        item.button?.action = #selector(clicIcona)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
    }

    @objc func clicIcona() {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.control) == true {
            item.menu = menu(); item.button?.performClick(nil); item.menu = nil
        } else { toggle() }
    }

    func menu() -> NSMenu {
        let m = NSMenu()
        m.addItem(Voce(win.isVisible ? "Nascondi il testo" : "Mostra il testo") { [unowned self] in toggle() })
        m.addItem(.separator())
        m.addItem(Voce("Apri quando parte Spotify", segno: opzione("apriConSpotify", true)) { [unowned self] in
            cambia("apriConSpotify", true); mandaOpzioni()
        })
        m.addItem(Voce("Riga del testo qui nella barra", segno: opzione("rigaMenu")) { [unowned self] in
            cambia("rigaMenu"); item.button?.title = ""
            web.evaluateJavaScript("ultimaMenu=null"); aggiornaTimer()
        })
        m.addItem(Voce("Sempre davanti alle altre finestre", segno: opzione("davanti")) { [unowned self] in
            cambia("davanti"); win.level = opzione("davanti") ? .floating : .normal; mandaOpzioni()
        })
        m.addItem(Voce("Avvia con il Mac", segno: SMAppService.mainApp.status == .enabled) { [unowned self] in avvioMac() })
        m.addItem(.separator())
        let info = NSMenuItem(title: "Apri e chiudi con ⌃⌥T", action: nil, keyEquivalent: "")
        info.isEnabled = false
        m.addItem(info)
        m.addItem(Voce("Esci da Testo", tasto: "q") { NSApp.terminate(nil) })
        return m
    }

    func avvioMac() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let a = NSAlert()
            a.messageText = "Non riesco a cambiare l'avvio automatico"
            a.informativeText = error.localizedDescription
            a.runModal()
        }
    }

    /// ⌃⌥T apre e chiude la finestra da qualsiasi app.
    func creaScorciatoia() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, dati in
            let app = Unmanaged<App>.fromOpaque(dati!).takeUnretainedValue()
            DispatchQueue.main.async { app.toggle() }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
        RegisterEventHotKey(UInt32(kVK_ANSI_T), UInt32(controlKey | optionKey),
                            EventHotKeyID(signature: 0x54455354, id: 1), GetApplicationEventTarget(), 0, &hotKey)
    }

    // MARK: Spotify

    /// Legge Spotify solo quando serve: finestra visibile o riga nella barra accesa.
    func aggiornaTimer() {
        timer?.invalidate(); timer = nil
        let visibile = win.isVisible && !win.isMiniaturized
        guard spotifyAperto, visibile || opzione("rigaMenu") else { return }
        timer = Timer.scheduledTimer(withTimeInterval: visibile ? 0.5 : 1, repeats: true) { [unowned self] _ in leggiSpotify() }
    }

    func leggiSpotify() {
        guard spotifyAperto else { return manda(["chiuso": true]) }
        guard !inLettura else { return }
        inLettura = true
        coda.async { [self] in
            if leggi == nil { leggi = NSAppleScript(source: SCRIPT) }
            var err: NSDictionary?
            let r = leggi!.executeAndReturnError(&err)
            var d: [String: Any] = [:]
            if let err {
                let n = err[NSAppleScript.errorNumber] as? Int ?? 0
                if n == -1743 || n == -1744 { d = ["errore": "permesso"] }
            } else {
                let s = { (i: Int) in r.atIndex(i)?.stringValue ?? "" }
                d = ["stato": s(1), "titolo": s(2), "artista": s(3), "album": s(4),
                     "durata": Double(r.atIndex(5)?.int32Value ?? 0) / 1000,
                     "posizione": r.atIndex(6)?.doubleValue ?? 0, "copertina": s(7), "id": s(8), "uscita": uscitaAudio(),
                     "casuale": r.atIndex(9)?.booleanValue ?? false, "ripeti": r.atIndex(10)?.booleanValue ?? false,
                     "volume": Int(r.atIndex(11)?.int32Value ?? 0)]
            }
            DispatchQueue.main.async { [self] in inLettura = false; manda(d) }
        }
    }

    func manda(_ d: [String: Any]) {
        guard let j = try? JSONSerialization.data(withJSONObject: d), let t = String(data: j, encoding: .utf8) else { return }
        web.evaluateJavaScript("window.ricevi&&ricevi(\(t))")
    }

    func mandaOpzioni() {
        let o: [String: Bool] = ["apriConSpotify": opzione("apriConSpotify", true), "rigaMenu": opzione("rigaMenu"),
                                 "davanti": opzione("davanti"), "avvio": SMAppService.mainApp.status == .enabled]
        guard let j = try? JSONSerialization.data(withJSONObject: o), let t = String(data: j, encoding: .utf8) else { return }
        web.evaluateJavaScript("window.opzioni&&opzioni(\(t))")
    }

    func comando(_ c: String) {
        guard spotifyAperto else { return }
        coda.async {
            var e: NSDictionary?
            NSAppleScript(source: "tell application id \"\(SPOTIFY)\" to \(c)")?.executeAndReturnError(&e)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { self.leggiSpotify() }
        }
    }

    // MARK: messaggi dalla pagina

    func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
        guard let d = m.body as? [String: Any], let t = d["t"] as? String else { return }
        switch t {
        case "cmd":
            if let c = ["play": "playpause", "next": "next track", "prev": "previous track",
                        "casuale": "set shuffling to not shuffling", "ripeti": "set repeating to not repeating"][d["c"] as? String ?? ""] { comando(c) }
        case "vol":
            if let v = d["v"] as? Int { comando("set sound volume to \(min(100, max(0, v)))") }
        case "opz":
            guard let k = d["k"] as? String else { return }
            if k == "avvio" { avvioMac() } else { cambia(k, k == "apriConSpotify") }
            if k == "rigaMenu" { item.button?.title = ""; web.evaluateJavaScript("ultimaMenu=null"); aggiornaTimer() }
            if k == "davanti" { win.level = opzione("davanti") ? .floating : .normal }
            mandaOpzioni()
        case "opzioni?": mandaOpzioni()
        case "seek":
            if let s = d["s"] as? Double { comando(String(format: "set player position to %.2f", max(0, s))) }
        case "imp":
            if let v = d["v"] as? String { D.set(v, forKey: "imp"); stile(v) }
        case "riga":
            guard opzione("rigaMenu") else { return }
            let v = d["v"] as? String ?? ""
            item.button?.title = v.isEmpty ? "" : " " + (v.count > 45 ? v.prefix(44) + "…" : v)
        case "chiudi": nascondi()
        case "schermo": win.toggleFullScreen(nil)
        case "standby":   // StandBy = schermo intero + orologio grande
            if (d["v"] as? Bool ?? false) != win.styleMask.contains(.fullScreen) { win.toggleFullScreen(nil) }
        default: break
        }
    }
}

let app = App()
NSApplication.shared.delegate = app
NSApplication.shared.run()
