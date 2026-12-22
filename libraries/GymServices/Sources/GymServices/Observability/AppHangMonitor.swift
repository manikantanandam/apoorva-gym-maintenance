//
//  AppHangMonitor.swift
//  GymServices
//

#if !os(Android)
import Foundation
import ManiLogger

private let logger = AppLogger(category: .app)

/// Error recorded to Crashlytics when the main thread stops responding.
public struct AppHangError: Error, CustomStringConvertible {
    public let thresholdMs: Int
    public var description: String { "Main thread unresponsive for more than \(thresholdMs) ms" }
}

/// Watchdog for main-thread hangs. Crashlytics only reports crashes (and ANRs on Android 11+, which is why this
/// is compiled out on Android), so a frozen iOS UI that the user eventually force-quits would leave no trace.
///
/// A background thread posts a ping to the main queue and checks, after `threshold`, whether it was handled. A hang
/// is recorded as a non-fatal as soon as it is detected (the app may be killed before it recovers); the total
/// duration goes to analytics once the main thread responds again.
public final class AppHangMonitor: @unchecked Sendable {
    private let threshold: TimeInterval
    private let pollInterval: TimeInterval
    private let crashReporting: CrashReportingServicing
    private let analytics: AnalyticsServicing
    private let lock = NSLock()
    private var running = false
    private var pongCount = 0

    public init(threshold: TimeInterval = 2,
                pollInterval: TimeInterval = 0.5,
                crashReporting: CrashReportingServicing,
                analytics: AnalyticsServicing) {
        self.threshold = threshold
        self.pollInterval = pollInterval
        self.crashReporting = crashReporting
        self.analytics = analytics
    }

    public func start() {
        lock.lock()
        defer { lock.unlock() }
        guard !running else { return }
        running = true
        let thread = Thread { [self] in watch() }
        thread.name = "app-hang-monitor"
        thread.qualityOfService = .utility
        thread.start()
    }

    public func stop() {
        lock.lock()
        running = false
        lock.unlock()
    }

    private var isRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return running
    }

    private func pongs() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return pongCount
    }

    private func ping() {
        DispatchQueue.main.async { [self] in
            lock.lock()
            pongCount += 1
            lock.unlock()
        }
    }

    private func watch() {
        while isRunning {
            let before = pongs()
            ping()
            Thread.sleep(forTimeInterval: threshold)
            guard isRunning else { return }
            if pongs() == before {
                // A suspended app wakes the watchdog and the main queue together; give the main queue a beat.
                Thread.sleep(forTimeInterval: 0.2)
                if pongs() == before { reportHang(waitingFor: before) }
            }
            Thread.sleep(forTimeInterval: pollInterval)
        }
    }

    private func reportHang(waitingFor count: Int) {
        let started = Date()
        let thresholdMs = Int(threshold * 1000)
        logger.error("Main thread hang detected (>\(thresholdMs) ms)")
        crashReporting.recordNonFatal(AppHangError(thresholdMs: thresholdMs), context: "hang")
        while isRunning, pongs() == count {
            Thread.sleep(forTimeInterval: 0.1)
        }
        let totalMs = Int(Date().timeIntervalSince(started) * 1000) + thresholdMs
        analytics.log(.appHang(durationMs: totalMs))
    }
}
#endif
