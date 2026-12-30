import Foundation

/// How far this phone's clock is from the server's. Cloud replies carry the server's time in the Date header
/// (whole seconds); deletions and progress resets are stamped with server time, so a phone with a wrong clock
/// still orders them correctly. Until a reply has been seen the offset is zero, the same as before.
enum ServerClock {
    /// server time − phone time, in seconds
    private(set) static var offset: TimeInterval = 0

    private static let httpDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f
    }()

    /// Updates the offset from a Date header; a missing or malformed header leaves it alone.
    static func observe(_ dateHeader: String?) {
        guard let dateHeader, let server = httpDate.date(from: dateHeader) else { return }
        offset = server.timeIntervalSince(Date())
    }

    /// Now, on the server's clock.
    static func now() -> Date { Date().addingTimeInterval(offset) }
}
