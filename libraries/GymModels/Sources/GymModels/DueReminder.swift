import Foundation

/// Builds the message and link for reminding a member about their dues. The owner sends it from their own WhatsApp
/// or messages app, so nothing here talks to a server.
public enum DueReminder {

    /// Lists each pending month with what is still owed, then the total. Money is shown as "₹500" for INR and
    /// "500 USD" for other currencies, like the rest of the app.
    public static func message(memberName: String, pending: [PendingCycle], currency: String, gymName: String) -> String {
        let first = memberName.split(separator: " ").first.map(String.init) ?? memberName
        let sender = gymName.isEmpty ? "the gym" : gymName
        var lines = ["Hi \(first), your gym fee is pending at \(sender):"]
        for cycle in pending {
            var line = "- \(label(cycle)): \(money(cycle.balance, currency))"
            if cycle.paid > 0 { line += " (\(money(cycle.paid, currency)) paid of \(money(cycle.charged, currency)))" }
            lines.append(line)
        }
        let total = pending.reduce(0) { $0 + $1.balance }
        lines.append("Total: \(money(total, currency)). Please pay when you can. Thank you!")
        return lines.joined(separator: "\n")
    }

    /// "Mar 2026", or "Jan - Mar 2026" for a quarterly cycle.
    public static func label(_ cycle: PendingCycle) -> String {
        let names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let parts = cycle.startMonth.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]), month >= 1, month <= 12 else {
            return cycle.startMonth
        }
        guard cycle.months > 1 else { return "\(names[month - 1]) \(year)" }
        let end = year * 12 + (month - 1) + cycle.months - 1
        let endName = names[end % 12]
        let endYear = end / 12
        return endYear == year ? "\(names[month - 1]) - \(endName) \(year)" : "\(names[month - 1]) \(year) - \(endName) \(endYear)"
    }

    /// "1 Jul 2026 - 31 Jul 2026": the cycle's first and last day, in full.
    public static func fullLabel(_ cycle: PendingCycle) -> String {
        let names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        if let first = cycle.startDate, let last = cycle.endDate { return day(first, names) + " - " + day(last, names) }
        let parts = cycle.startMonth.split(separator: "-")
        guard parts.count == 2, let year = Int(parts[0]), let month = Int(parts[1]), month >= 1, month <= 12 else {
            return cycle.startMonth
        }
        let end = year * 12 + (month - 1) + max(cycle.months, 1) - 1
        let endYear = end / 12
        let endMonth = end % 12
        let leap = endYear % 4 == 0 && (endYear % 100 != 0 || endYear % 400 == 0)
        let lastDay = [31, leap ? 29 : 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][endMonth]
        return "1 \(names[month - 1]) \(year) - \(lastDay) \(names[endMonth]) \(endYear)"
    }

    private static func day(_ epoch: Double, _ names: [String]) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        let parts = calendar.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: epoch))
        return "\(parts.day ?? 1) \(names[((parts.month ?? 1) - 1) % 12]) \(parts.year ?? 1970)"
    }

    private static func money(_ amount: Int, _ currency: String) -> String {
        currency == "INR" ? "₹\(amount)" : "\(amount) \(currency)"
    }

    /// Digits only, with a leading 0 dropped. A bare 10-digit number gets the India code (91) when the gym bills in INR.
    /// Returns nil when there is no usable number.
    public static func normalizedPhone(_ phone: String, currency: String) -> String? {
        var digits = String(phone.filter { $0.isNumber })
        while digits.hasPrefix("0") { digits.removeFirst() }
        if digits.count == 10 && currency == "INR" { digits = "91" + digits }
        return digits.count >= 8 ? digits : nil
    }

    public static func whatsAppURL(phone: String, currency: String, message: String) -> URL? {
        guard let number = normalizedPhone(phone, currency: currency),
              let text = message.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: "https://wa.me/\(number)?text=\(text)")
    }

    public static func smsURL(phone: String, currency: String, message: String) -> URL? {
        guard let number = normalizedPhone(phone, currency: currency),
              let text = message.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: "sms:+\(number)?body=\(text)")
    }
}
