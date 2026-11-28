import Foundation

/// pages.4 sends these only on its authenticated notification channel.
/// A lost U,1 must not leave the phone waiting forever while capabilities arrive.
enum BleAuthenticatedReply {
    static func accepts(_ message: String) -> Bool {
        ["U,1","CAP,HID,1","CAP,LYR,1","CAP,BLD,1"].contains(message)
    }
}

/// Only connection setup is timed. A ready link is never cancelled by this clock.
struct BleHandshakeClock {
    enum Stage { case idle, connecting, services, notifications, ready }
    private(set) var stage: Stage = .idle
    private var deadline=Double.infinity
    mutating func begin(_ stage: Stage, now: Double) {
        self.stage=stage
        switch stage {
        case .connecting: deadline=now+45
        case .services,.notifications: deadline=now+20
        case .idle,.ready: deadline = .infinity
        }
    }
    mutating func expired(now: Double) -> Bool {
        guard now>=deadline else { return false }
        deadline = .infinity
        return true
    }
}

/// V,percentage,charging[,externalPower,voltage]. -1 means no valid gauge reading.
struct ScreenPowerReading {
    let percentage: Int?
    let charging: Bool
    let externalPower: Bool?
    static func parse(_ message: String) -> ScreenPowerReading? {
        let parts = message.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 3, parts[0] == "V", let percentage = Int(parts[1]), (-1...100).contains(percentage),
              ["0", "1"].contains(parts[2]) else { return nil }
        let usb = parts.count >= 4 && ["0", "1"].contains(parts[3]) ? parts[3] == "1" : nil
        return ScreenPowerReading(percentage: percentage >= 0 ? percentage : nil, charging: parts[2] == "1", externalPower: usb)
    }
}
