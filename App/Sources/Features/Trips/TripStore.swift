import Foundation
import Observation
import AVFoundation
import MetroDomain

@MainActor @Observable
final class TripStore {
    /// One store for the app and for the Lock Screen "next station" intent, which runs in the app process.
    static let shared = TripStore()
    /// Called after every change to the active trip (used to update the Live Activity).
    var onChange: ((TripSession?) -> Void)?
    private(set) var active: TripSession?
    private(set) var history: [CompletedTrip] = []
    /// The view that owns the trip cover/replacement dialog; it must be the one on top when the user tapped.
    var presenter: String?
    var replacementPresenter: String?
    var showTrip: Bool { presenter != nil }
    var showReplacement: Bool { replacementPresenter != nil }
    var voiceEnabled: Bool { didSet { defaults.set(voiceEnabled, forKey: "trips.voice"); if !voiceEnabled { speaker.stopSpeaking(at: .immediate) } } }
    /// Notify the rider about one stop before they change trains or get off.
    var stopAlerts: Bool { didSet { defaults.set(stopAlerts, forKey: "trips.stopAlerts"); onChange?(active) } }
    private var replacement: JourneyPlan?
    private let defaults: UserDefaults
    private let speaker = AVSpeechSynthesizer()
    private struct Snapshot: Codable { var active: TripSession?; var history: [CompletedTrip] }
    private let key = "trips.snapshot.v1"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        voiceEnabled = defaults.bool(forKey: "trips.voice")
        stopAlerts = defaults.bool(forKey: "trips.stopAlerts")
        if let data = defaults.data(forKey: key), let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data) {
            active = snapshot.active
            history = Array(snapshot.history.sorted { $0.completedAt > $1.completedAt }.prefix(100))
        }
    }
    func requestStart(_ plan: JourneyPlan, from owner: String = "app") {
        guard TripSession(plan: plan) != nil else { return }
        if let active, active.isAtDestination { record(active); self.active = nil }   // arrived, but never tapped Finish
        if let active {
            if active.plan == plan { presenter = owner }
            else { replacement = plan; replacementPresenter = owner }
        } else { start(plan, from: owner) }
    }
    func replaceTrip(from owner: String = "app") {
        replacementPresenter = nil
        if let replacement { start(replacement, from: owner) }; replacement = nil
    }
    func cancelReplacement() { replacement = nil; replacementPresenter = nil }
    private func start(_ plan: JourneyPlan, from owner: String) {
        active = TripSession(plan: plan); persist(); presenter = owner
    }
    func advance() { active?.advance(); persist() }
    func move(toStop index: Int) { active?.move(toStop: index); persist() }
    func goBack() { active?.goBack(); persist() }
    func finish() {
        guard let active, active.isAtDestination else { return }
        record(active); self.active = nil; presenter = nil; persist()
        speaker.stopSpeaking(at: .immediate)
    }
    private func record(_ session: TripSession) {
        if !history.contains(where: { $0.id == session.id }) { history.insert(CompletedTrip(session: session), at: 0) }
        history = Array(history.prefix(100))
    }
    /// Closes a trip the rider forgot about, so it doesn't ask to be resumed the next day. One that arrived goes to the history.
    func closeStale(now: Date = .now) {
        guard let active, active.isStale(now: now) else { return }
        if active.isAtDestination { finish() } else { discard() }
    }
    func discard() { active = nil; presenter = nil; persist(); speaker.stopSpeaking(at: .immediate) }
    func deleteHistory(_ ids: Set<UUID>) { history.removeAll { ids.contains($0.id) }; persist() }
    func clearHistory() { history = []; persist() }
    func speak(_ text: String, language: AppLanguage) {
        guard voiceEnabled else { return }
        speaker.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: language == .farsi ? "fa-IR" : "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.9
        speaker.speak(utterance)
    }
    func silence() { speaker.stopSpeaking(at: .immediate) }
    private func persist() {
        onChange?(active)
        if let data = try? JSONEncoder().encode(Snapshot(active: active, history: history)) { defaults.set(data, forKey: key) }
    }
}
