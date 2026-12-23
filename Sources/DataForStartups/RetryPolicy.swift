import Foundation

enum RetryAfterParser {
    /// Parses an HTTP `Retry-After` header value in either delta-seconds or HTTP-date format
    /// (IMF-fixdate, RFC 850, or ANSI C asctime).
    static func parse(_ headerValue: String?, now: Date = Date()) -> TimeInterval? {
        guard let raw = headerValue?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }

        if let seconds = Double(raw), seconds.isFinite, seconds >= 0 {
            return seconds
        }

        let formats = [
            "EEE, dd MMM yyyy HH:mm:ss zzz", // IMF-fixdate (RFC 9110 / RFC 7231)
            "EEEE, dd-MMM-yy HH:mm:ss zzz",  // obsolete RFC 850
            "EEE MMM d HH:mm:ss yyyy",       // ANSI C asctime()
            "EEE MMM  d HH:mm:ss yyyy",
        ]

        for format in formats {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(secondsFromGMT: 0)
            formatter.dateFormat = format
            if let date = formatter.date(from: raw) {
                return max(0, date.timeIntervalSince(now))
            }
        }

        return nil
    }
}
