//
//  EmailInvites.swift
//  When Demora emails an invitation code by itself (2.2.0): as soon as an
//  email contact is added, then again with growing gaps if that failed. A
//  code counts as sent only after the server accepted it. Pure: no network,
//  no saved state; AppModel does both. In memory only, so each launch may
//  try again.
//

import Foundation

enum EmailInviteFailure: Equatable {
    /// Offline, the server or App Attest: worth trying again.
    case couldNotSend
    /// The connection dropped after the request left: the email may be on its
    /// way. Sending again would replace that code, so only "Resend code" does.
    case mayHaveArrived
    /// This user's or everyone's daily limit.
    case dailyLimit, globalLimit

    var messageKey: String {
        switch self {
        case .couldNotSend: return "Couldn't send the code. Check your connection and try again."
        case .mayHaveArrived: return "The code may have been sent. If it doesn't arrive, send it again."
        case .dailyLimit: return "You've sent too many codes today. Try again tomorrow."
        case .globalLimit: return "Daily email limit reached. Try again later."
        }
    }

    /// A timeout or a dropped connection leaves it open whether the server got
    /// the request; every other error means no email went out.
    static func forConnection(_ error: Error) -> EmailInviteFailure {
        switch (error as? URLError)?.code {
        case .timedOut?, .networkConnectionLost?, .cancelled?: return .mayHaveArrived
        default: return .couldNotSend
        }
    }
}

enum EmailInviteStatus: Equatable {
    case sending, sent, failed(EmailInviteFailure)
}

struct EmailInviteAttempts {
    /// After this many automatic failures only "Resend code" tries again, so
    /// a lasting problem can't use up the daily limit.
    static let maximumAutomatic = 5

    private var failures: [String: Int] = [:]
    private var notBefore: [String: TimeInterval] = [:]
    private(set) var status: [String: EmailInviteStatus] = [:]

    /// Whether a send may start now. Never two at once for one invitation.
    /// `uptime` is monotonic: gaps don't depend on the clock.
    mutating func begin(_ id: String, automatic: Bool, uptime: TimeInterval) -> Bool {
        guard !id.isEmpty, status[id] != .sending else { return false }
        if automatic {
            guard failures[id, default: 0] < Self.maximumAutomatic,
                  uptime >= notBefore[id, default: -.infinity] else { return false }
        }
        status[id] = .sending
        return true
    }

    mutating func succeeded(_ id: String) {
        failures[id] = nil
        notBefore[id] = nil
        status[id] = .sent
    }

    mutating func failed(_ id: String, _ failure: EmailInviteFailure, uptime: TimeInterval) {
        let count = failures[id, default: 0] + 1
        failures[id] = count
        notBefore[id] = uptime + Self.gap(after: count, failure)
        status[id] = .failed(failure)
    }

    static func gap(after count: Int, _ failure: EmailInviteFailure) -> TimeInterval {
        if failure == .mayHaveArrived { return .infinity }
        guard failure == .couldNotSend else { return 3600 }
        return min(900, 30 * pow(2, Double(max(0, count - 1))))
    }
}
