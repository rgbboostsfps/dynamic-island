import Foundation

/// Decides what the island shows. No UI code and no clock of its own: callers pass the time in,
/// so every rule can be tested without waiting.
nonisolated struct IslandState: Equatable, Sendable {
    static let maximumShown = 3

    enum Presentation: Equatable, Sendable {
        case idle
        case compact(String)
        /// One activity attached to the island, the others detached as bubbles.
        case minimal(attached: String, bubbles: [String])
        /// The second alert is a level shown inside the larger layout, so nothing has to close for it.
        case expanded(String, accessory: IslandAlert?)
        case alert(IslandAlert, accessory: IslandAlert?)
        case timerPicker(accessory: IslandAlert?)
    }

    enum HoverTarget: Equatable, Sendable {
        case body
        case bubble(String)
    }

    private struct PendingAlert: Equatable, Sendable {
        var alert: IslandAlert
        /// Time left once shown. Nil stays until dismissed.
        var remaining: TimeInterval?
        /// Set while the countdown is running.
        var deadline: Date?
    }

    /// Most recently started or used first.
    private(set) var activities: [IslandActivity] = []
    private(set) var hiddenIDs: Set<String> = []
    private(set) var openID: String?
    private(set) var isPickerOpen = false
    private var alerts: [PendingAlert] = []
    var hover: HoverTarget?

    /// Something the user opened, which alerts must not close.
    var isOpen: Bool { openID != nil || isPickerOpen }

    // MARK: What to show

    var visibleActivities: [IslandActivity] {
        Array(activities.filter { !hiddenIDs.contains($0.id) }.prefix(Self.maximumShown))
    }

    var presentation: Presentation {
        let shown = shownAlerts
        if let openID { return .expanded(openID, accessory: shown.main) }
        if isPickerOpen { return .timerPicker(accessory: shown.main) }
        if let main = shown.main { return .alert(main, accessory: shown.accessory) }
        let visible = visibleActivities
        guard let first = visible.first else { return .idle }
        if visible.count == 1 { return .compact(first.id) }
        return .minimal(attached: first.id, bubbles: visible.dropFirst().map(\.id))
    }

    private var shownAlerts: (main: IslandAlert?, accessory: IslandAlert?) {
        let level = alerts.first { $0.alert.slot == .level }?.alert
        // An open activity has room for one alert. Key presses need feedback right away, so levels win there.
        if isOpen { return (level ?? alerts.first?.alert, nil) }
        let top = alerts.first?.alert
        return (top, top?.slot == .timerFinished ? level : nil)
    }

    func activity(_ id: String) -> IslandActivity? { activities.first { $0.id == id } }

    // MARK: Activities

    /// Starting also brings back an activity that was swiped away.
    mutating func start(_ activity: IslandActivity) {
        activities.removeAll { $0.id == activity.id }
        activities.insert(activity, at: 0)
        hiddenIDs.remove(activity.id)
    }

    mutating func end(_ id: String, now: Date = .now) {
        activities.removeAll { $0.id == id }
        hiddenIDs.remove(id)
        if openID == id { close(now: now) }
    }

    /// Hidden until the activity ends or restarts.
    mutating func hide(_ id: String, now: Date = .now) {
        guard activity(id) != nil else { return }
        hiddenIDs.insert(id)
        if openID == id { close(now: now) }
    }

    /// Opening counts as using, so the activity is the attached one after closing.
    mutating func open(_ id: String, now: Date = .now) {
        guard visibleActivities.contains(where: { $0.id == id }) else { return }
        markUsed(id)
        openID = id
        isPickerOpen = false
        settle(now: now)
    }

    mutating func openPicker(now: Date = .now) {
        openID = nil
        isPickerOpen = true
        settle(now: now)
    }

    mutating func close(now: Date = .now) {
        openID = nil
        isPickerOpen = false
        settle(now: now)
    }

    /// Updates an activity in place. It keeps its order and stays hidden if it was, unless the user just used it.
    mutating func change(_ id: String, countsAsUse: Bool = false, _ edit: (inout IslandActivity) -> Void) {
        guard let index = activities.firstIndex(where: { $0.id == id }) else { return }
        edit(&activities[index])
        if countsAsUse { markUsed(id) }
    }

    private mutating func markUsed(_ id: String) {
        guard let index = activities.firstIndex(where: { $0.id == id }) else { return }
        activities.insert(activities.remove(at: index), at: 0)
    }

    // MARK: Alerts

    /// An alert in a slot that is already in use updates it and restarts its countdown.
    mutating func fire(_ alert: IslandAlert, now: Date = .now) {
        alerts.removeAll { $0.alert.slot == alert.slot }
        alerts.append(PendingAlert(alert: alert, remaining: alert.duration))
        alerts.sort { $0.alert.slot.rawValue < $1.alert.slot.rawValue }
        settle(now: now)
    }

    mutating func dismiss(_ slot: IslandAlert.Slot, now: Date = .now) {
        alerts.removeAll { $0.alert.slot == slot }
        settle(now: now)
    }

    /// Call when `nextDeadline` passes.
    mutating func advance(to now: Date) { settle(now: now) }

    func hasAlert(_ slot: IslandAlert.Slot) -> Bool { alerts.contains { $0.alert.slot == slot } }

    var nextDeadline: Date? { alerts.compactMap(\.deadline).min() }

    /// Drops finished alerts, then runs the countdown only for those on screen.
    /// Levels always count down, because an old key press is not worth showing later.
    private mutating func settle(now: Date) {
        alerts.removeAll { $0.deadline.map { $0 <= now } ?? false }
        let shown = shownAlerts
        let slots = [shown.main?.slot, shown.accessory?.slot, .level]
        for index in alerts.indices {
            let runs = slots.contains(alerts[index].alert.slot)
            if runs, alerts[index].deadline == nil, let remaining = alerts[index].remaining {
                alerts[index].deadline = now.addingTimeInterval(remaining)
            } else if !runs, let deadline = alerts[index].deadline {
                // Interrupted: keep the rest for later, but long enough to read.
                alerts[index].remaining = max(deadline.timeIntervalSince(now), 1)
                alerts[index].deadline = nil
            }
        }
    }
}
