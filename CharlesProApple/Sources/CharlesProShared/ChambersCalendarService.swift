import Foundation
#if canImport(EventKit)
import EventKit
#endif

// MARK: - Native Apple Calendar Integration (EventKit)
// Writes exam dates, assignments, class sessions, and argument/appearance deadlines directly
// to Apple Calendar so iOS/iPadOS/macOS delivers one unified notification without duplicates.

public enum ChambersDeadlineCategory: String, CaseIterable, Codable, Identifiable, Sendable {
    case lsatBar = "LSAT / Bar Exam"
    case assignment = "Assignment / Brief"
    case classSession = "Class Session"
    case appearance = "Oral Argument / Hearing"

    public var id: String { rawValue }

    public var tagPrefix: String {
        switch self {
        case .lsatBar: return "[Chambers Exam]"
        case .assignment: return "[Chambers Assignment]"
        case .classSession: return "[Chambers Class]"
        case .appearance: return "[Chambers Argument]"
        }
    }
}

public struct ChambersCalendarEntry: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let startDate: Date
    public let endDate: Date
    public let location: String
    public let notes: String

    public init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        location: String = "",
        notes: String = ""
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.location = location
        self.notes = notes
    }
}

@MainActor
public final class ChambersCalendarService: ObservableObject {
    @Published public var isAuthorized: Bool = false
    @Published public var upcomingEvents: [ChambersCalendarEntry] = []
    @Published public var statusMessage: String?
    @Published public var errorMessage: String?

    #if canImport(EventKit)
    private let eventStore = EKEventStore()
    #endif

    public init() {
        refreshAuthorizationState()
    }

    public func refreshAuthorizationState() {
        #if canImport(EventKit)
        let status = EKEventStore.authorizationStatus(for: .event)
        if #available(iOS 17.0, macOS 14.0, watchOS 10.0, *) {
            isAuthorized = (status == .fullAccess || status == .writeOnly)
        } else {
            isAuthorized = (status == .authorized)
        }
        if status == .fullAccess {
            loadUpcomingChambersEvents()
        }
        #else
        isAuthorized = false
        #endif
    }

    public func requestAccess() async -> Bool {
        #if canImport(EventKit)
        errorMessage = nil
        do {
            let granted: Bool
            if #available(iOS 17.0, macOS 14.0, watchOS 10.0, *) {
                granted = try await eventStore.requestFullAccessToEvents()
            } else {
                granted = try await eventStore.requestAccess(to: .event)
            }
            isAuthorized = granted
            if granted {
                statusMessage = "Connected to Apple Calendar."
                loadUpcomingChambersEvents()
            } else {
                errorMessage = "Calendar access was not granted. Enable Calendars for Chambers in Settings to sync deadlines without duplicate alerts."
            }
            return granted
        } catch {
            errorMessage = "Could not request Calendar access: \(error.localizedDescription)"
            return false
        }
        #else
        return false
        #endif
    }

    @discardableResult
    public func saveDeadlineToAppleCalendar(
        title: String,
        category: ChambersDeadlineCategory,
        startDate: Date,
        durationMinutes: Int = 60,
        location: String = "",
        notes: String = "",
        reminderMinutesBefore: Int? = 60
    ) async -> Bool {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else {
            errorMessage = "Enter a title for the deadline or event."
            return false
        }

        #if canImport(EventKit)
        if !isAuthorized {
            let granted = await requestAccess()
            guard granted else { return false }
        }

        guard let calendar = eventStore.defaultCalendarForNewEvents else {
            errorMessage = "No writable Apple Calendar found on this device."
            return false
        }

        let event = EKEvent(eventStore: eventStore)
        event.calendar = calendar
        event.title = "\(category.tagPrefix) \(trimmedTitle)"
        event.startDate = startDate
        event.endDate = startDate.addingTimeInterval(TimeInterval(max(15, durationMinutes) * 60))
        if !location.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            event.location = location.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        event.notes = cleanNotes.isEmpty
            ? "Created by Chambers (\(category.rawValue))."
            : "\(cleanNotes)\n\nCreated by Chambers (\(category.rawValue))."

        if let reminderMinutesBefore {
            event.addAlarm(EKAlarm(relativeOffset: TimeInterval(-reminderMinutesBefore * 60)))
        }

        do {
            try eventStore.save(event, span: .thisEvent, commit: true)
            errorMessage = nil
            statusMessage = "Saved “\(trimmedTitle)” to Apple Calendar."
            loadUpcomingChambersEvents()
            return true
        } catch {
            errorMessage = "Could not save to Apple Calendar: \(error.localizedDescription)"
            return false
        }
        #else
        errorMessage = "Apple Calendar is unavailable on this platform."
        return false
        #endif
    }

    public func loadUpcomingChambersEvents() {
        #if canImport(EventKit)
        let status = EKEventStore.authorizationStatus(for: .event)
        let canRead: Bool
        if #available(iOS 17.0, macOS 14.0, watchOS 10.0, *) {
            canRead = (status == .fullAccess)
        } else {
            canRead = (status == .authorized)
        }
        guard canRead else { return }

        let now = Date()
        let end = Calendar.current.date(byAdding: .day, value: 90, to: now) ?? now.addingTimeInterval(90 * 86400)
        let predicate = eventStore.predicateForEvents(withStart: now, end: end, calendars: nil)
        let matches = eventStore.events(matching: predicate)
            .filter { ($0.title ?? "").contains("[Chambers") || ($0.notes ?? "").contains("Created by Chambers") }
            .sorted { $0.startDate < $1.startDate }

        upcomingEvents = matches.prefix(20).map { ev in
            ChambersCalendarEntry(
                id: ev.eventIdentifier ?? UUID().uuidString,
                title: ev.title ?? "Deadline",
                startDate: ev.startDate,
                endDate: ev.endDate,
                location: ev.location ?? "",
                notes: ev.notes ?? ""
            )
        }
        #endif
    }
}
