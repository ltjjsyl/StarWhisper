import Foundation

public struct ThemeScheduler: Sendable {
    public static func parseMinutes(_ hhmm: String) -> Int? {
        let parts = hhmm.split(separator: ":")
        guard parts.count == 2,
              let h = Int(parts[0]),
              let m = Int(parts[1]),
              (0..<24).contains(h),
              (0..<60).contains(m) else {
            return nil
        }
        return h * 60 + m
    }

    public static func isNightWindow(now: Date, startHHMM: String, calendar: Calendar = .current) -> Bool {
        guard let start = parseMinutes(startHHMM) else { return false }
        let comps = calendar.dateComponents([.hour, .minute], from: now)
        let cur = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        // Night window runs from startHHMM through 06:00 next morning
        let morningEnd = 6 * 60
        if start > morningEnd {
            return cur >= start || cur < morningEnd
        } else {
            return cur >= start && cur < morningEnd
        }
    }

    public static func effectiveTheme(
        now: Date,
        controls: ParentControls,
        inBedtimeView: Bool,
        calendar: Calendar = .current
    ) -> AppThemeId {
        if inBedtimeView {
            return .moonlit
        }
        if controls.eyeProtection && isNightWindow(now: now, startHHMM: controls.bedtimeStart, calendar: calendar) {
            return .moonlit
        }
        return controls.dayTheme
    }

    public static func isSleepLocked(
        now: Date,
        controls: ParentControls,
        calendar: Calendar = .current
    ) -> Bool {
        isNightWindow(now: now, startHHMM: controls.sleepLockTime, calendar: calendar)
    }
}
