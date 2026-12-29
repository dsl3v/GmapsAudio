import SwiftUI
import AVFoundation

@main struct RouteVoiceApp: App { var body: some Scene { WindowGroup { Home() } } }

enum KeyStore {
    static let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "gkey"]
    static func load() -> String {
        var out: AnyObject?
        SecItemCopyMatching(q.merging([kSecReturnData as String: true]) { a, _ in a } as CFDictionary, &out)
        return (out as? Data).flatMap { String(data: $0, encoding: .utf8) } ?? ""
    }
    static func save(_ k: String) {
        SecItemDelete(q as CFDictionary)
        SecItemAdd(q.merging([kSecValueData as String: Data(k.utf8), kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]) { a, _ in a } as CFDictionary, nil)
    }
}

struct Response: Decodable {
    struct Route: Decodable { let legs: [Leg] }
    struct Leg: Decodable { let steps: [S] }
    struct S: Decodable { let distanceMeters: Double?; let staticDuration: String?; let navigationInstruction: N? }
    struct N: Decodable { let instructions: String? }
    let routes: [Route]?
}
struct Failure: LocalizedError { let errorDescription: String? }

func fetch(_ from: String, _ stops: [String], _ to: String, key: String) async throws -> [[Step]] {
    var r = URLRequest(url: URL(string: "https://routes.googleapis.com/directions/v2:computeRoutes")!)
    r.httpMethod = "POST"
    for (h, v) in ["Content-Type": "application/json", "X-Goog-Api-Key": key,
                   "X-Ios-Bundle-Identifier": Bundle.main.bundleIdentifier ?? "",
                   "X-Goog-FieldMask": "routes.legs.steps.distanceMeters,routes.legs.steps.staticDuration,routes.legs.steps.navigationInstruction"] {
        r.setValue(v, forHTTPHeaderField: h)
    }
    r.httpBody = try JSONSerialization.data(withJSONObject: [
        "origin": ["address": from], "destination": ["address": to],
        "intermediates": stops.map { ["address": $0] },
        "travelMode": "DRIVE", "languageCode": "en-CA", "units": "METRIC"] as [String: Any])
    let (data, resp) = try await URLSession.shared.data(for: r)
    guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw Failure(errorDescription: String(data: data, encoding: .utf8)) }
    guard let route = try JSONDecoder().decode(Response.self, from: data).routes?.first else { throw Failure(errorDescription: "No route found. Try fuller addresses.") }
    return route.legs.map { $0.steps.map {
        Step(meters: $0.distanceMeters ?? 0, seconds: Double(($0.staticDuration ?? "0s").dropLast()) ?? 0,
             text: $0.navigationInstruction?.instructions ?? "Continue")
    } }
}

final class Player: ObservableObject {
    @Published var sim: Sim
    @Published var playing = false
    @Published var started = false
    @Published var speed = 1.0
    private let voice = AVSpeechSynthesizer()
    private var silence: AVAudioPlayer?
    private var timer: Timer?
    private var last = Date()
    private var observer: NSObjectProtocol?

    init(legs: [[Step]]) {
        sim = Sim(legs: legs)
        observer = NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] _ in self?.pause() }
    }
    func play() {
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .voicePrompt, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        if silence == nil { silence = try? AVAudioPlayer(data: Self.wav()); silence?.numberOfLoops = -1 }
        silence?.play()   // keeps the app running when the screen is locked
        voice.continueSpeaking()
        playing = true; started = true; last = Date()
        timer?.invalidate()
        timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer!, forMode: .common)
    }
    func pause() { playing = false; timer?.invalidate(); voice.pauseSpeaking(at: .word); silence?.pause() }
    func stop() { pause(); voice.stopSpeaking(at: .immediate) }
    func restart() { stop(); sim.d = 0; sim.next = 0; play() }
    func skip() { voice.stopSpeaking(at: .immediate); if let t = sim.skip() { if !playing { play() }; say(t) } }
    private func tick() {
        let now = Date(); let dt = now.timeIntervalSince(last); last = now
        if let t = sim.tick(dt * speed, busy: voice.isSpeaking) { say(t) }
        if sim.done && !voice.isSpeaking { pause() }
    }
    private func say(_ t: String) {
        let u = AVSpeechUtterance(string: t)
        let all = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "en-CA" || $0.language == "en-US" }
        u.voice = all.max { $0.quality.rawValue < $1.quality.rawValue }
        voice.speak(u)
    }
    static func wav() -> Data {
        var d = Data()
        func s(_ t: String) { d.append(Data(t.utf8)) }
        func n<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        s("RIFF"); n(UInt32(16036)); s("WAVEfmt "); n(UInt32(16)); n(UInt16(1)); n(UInt16(1))
        n(UInt32(8000)); n(UInt32(16000)); n(UInt16(2)); n(UInt16(16)); s("data"); n(UInt32(16000))
        d.append(Data(count: 16000))
        return d
    }
}

struct Trip: Identifiable { let id = UUID(); let legs: [[Step]] }

struct Home: View {
    @State private var from = ""
    @State private var to = ""
    @State private var stops: [String] = []
    @State private var key = KeyStore.load()
    @State private var busy = false
    @State private var error = ""
    @State private var trip: Trip?
    @State private var settings = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Starting address", text: $from)
                    ForEach(stops.indices, id: \.self) { i in TextField("Stop \(i + 1)", text: $stops[i]) }
                    TextField("Destination", text: $to)
                    if stops.count < 10 { Button("Add stop") { stops.append("") } }
                    if !stops.isEmpty { Button("Remove last stop", role: .destructive) { stops.removeLast() } }
                }
                Button(busy ? "Finding route…" : "Start simulation") { go() }
                    .disabled(busy || from.isEmpty || to.isEmpty || key.isEmpty)
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                if key.isEmpty || settings {
                    Section("Google API key (stored only on this iPhone)") {
                        SecureField("Paste key", text: $key).onChange(of: key) { _, k in settings = true; KeyStore.save(k.trimmingCharacters(in: .whitespacesAndNewlines)) }
                    }
                }
            }
            .navigationTitle("RouteVoice")
            .toolbar { Button { settings.toggle() } label: { Image(systemName: "key") } }
            .fullScreenCover(item: $trip) { Drive(p: Player(legs: $0.legs)) }
        }
    }
    func go() {
        busy = true; error = ""
        Task { @MainActor in
            do { trip = Trip(legs: try await fetch(from, stops.filter { !$0.isEmpty }, to, key: key.trimmingCharacters(in: .whitespacesAndNewlines))) }
            catch { self.error = error.localizedDescription }
            busy = false
        }
    }
}

struct Drive: View {
    @StateObject var p: Player
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 18) {
            HStack { Button("End") { p.stop(); dismiss() }; Spacer(); Text("SIMULATION").font(.caption).foregroundStyle(.secondary) }
            Spacer()
            Text(distanceText(p.sim.position.left)).font(.system(size: 52, weight: .bold))
            Text(p.sim.turn).font(.title2).multilineTextAlignment(.center)
            Label(p.sim.road, systemImage: "road.lanes").foregroundStyle(.secondary)
            Text("\(Int((p.sim.secondsLeft / 60).rounded(.up))) min remaining · \(p.speed.formatted())x")
            Spacer()
            Picker("Speed", selection: $p.speed) { ForEach([1.0, 1.5, 2.0], id: \.self) { Text("\($0.formatted())x").tag($0) } }.pickerStyle(.segmented)
            HStack(spacing: 44) {
                Button { p.restart() } label: { Image(systemName: "arrow.counterclockwise") }.accessibilityLabel("Restart")
                Button { p.playing ? p.pause() : p.play() } label: { Image(systemName: p.playing ? "pause.circle.fill" : "play.circle.fill").font(.system(size: 72)) }
                    .accessibilityLabel(p.playing ? "Pause" : p.started ? "Resume" : "Play")
                Button { p.skip() } label: { Image(systemName: "forward.end") }.accessibilityLabel("Next instruction")
            }.font(.title)
            Text("Route data: Google Maps").font(.caption2).foregroundStyle(.secondary)
        }.padding().onAppear { p.play() }
    }
}
