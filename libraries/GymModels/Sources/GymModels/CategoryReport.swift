import Foundation

/// The three things a member's fee is split into.
public enum FeeCategory: String, Codable, Sendable, CaseIterable, Hashable {
    case cardio
    case strength
    case personal

    public var title: String {
        switch self {
        case .cardio: "Cardio"
        case .strength: "Strength"
        case .personal: "Personal training"
        }
    }
}

public extension MemberFee {
    func amount(for category: FeeCategory) -> Int {
        switch category {
        case .cardio: cardio
        case .strength: strength
        case .personal: personal
        }
    }
}

/// What was billed for a service, and how much of it has been paid.
public struct CategoryFigures: Hashable, Sendable {
    public var charged: Int
    public var paid: Int

    public init(charged: Int = 0, paid: Int = 0) {
        self.charged = charged
        self.paid = paid
    }

    public var balance: Int { charged - paid }
}

/// One month of a service's figures. A billing cycle is counted in the month it starts.
public struct CategoryMonthFigures: Identifiable, Hashable, Sendable {
    public var month: String
    public var figures: CategoryFigures

    public var id: String { month }
}

/// Cardio, strength and personal training reported separately for one year.
///
/// Charges follow each member's plan history, so a price change never alters past figures. Payments aren't recorded
/// per service, so each is split in the proportion of the member's fees (see `DuesCalculator.settleByCategory`).
/// Every figure belongs to the billing cycle it is for, counted in the month the cycle starts.
public struct CategoryReport: Sendable {
    public var totals: [FeeCategory: CategoryFigures]
    public var monthly: [FeeCategory: [CategoryMonthFigures]]
    /// Members whose current fees include the service.
    public var memberCounts: [FeeCategory: Int]

    public func figures(_ category: FeeCategory) -> CategoryFigures { totals[category] ?? CategoryFigures() }
    public func months(_ category: FeeCategory) -> [CategoryMonthFigures] { monthly[category] ?? [] }

    public static func make(members: [Member], history: [MemberPlanHistory], discounts: [MemberDiscount] = [], adjustments: [MemberBillAdjustment] = [], payments: [Payment], year: Int, now: Double) -> CategoryReport {
        var totals: [FeeCategory: CategoryFigures] = [:]
        var monthly: [FeeCategory: [Int: CategoryFigures]] = [:]
        let live = members.filter { !$0.isDeleted }

        for member in live {
            let cycles = DuesCalculator.settleByCategory(
                member: member,
                history: history.filter { $0.memberId == member.id },
                discounts: discounts.filter { $0.memberId == member.id },
                adjustments: adjustments.filter { $0.memberId == member.id },
                payments: payments.filter { $0.memberId == member.id },
                now: now
            )
            for cycle in cycles where cycle.start / 12 == year {
                let month = cycle.start % 12 + 1
                for category in FeeCategory.allCases {
                    let charged = cycle.charged.amount(for: category)
                    let paid = cycle.paid.amount(for: category)
                    totals[category, default: CategoryFigures()].charged += charged
                    totals[category, default: CategoryFigures()].paid += paid
                    monthly[category, default: [:]][month, default: CategoryFigures()].charged += charged
                    monthly[category, default: [:]][month, default: CategoryFigures()].paid += paid
                }
            }
        }

        var byMonth: [FeeCategory: [CategoryMonthFigures]] = [:]
        for category in FeeCategory.allCases {
            byMonth[category] = (1...12).map { month in
                let key = String(year) + "-" + (month < 10 ? "0" : "") + String(month)
                return CategoryMonthFigures(month: key, figures: monthly[category]?[month] ?? CategoryFigures())
            }
        }
        var counts: [FeeCategory: Int] = [:]
        for category in FeeCategory.allCases {
            counts[category] = live.filter { $0.status == .active && $0.fee.amount(for: category) > 0 }.count
        }
        return CategoryReport(totals: totals, monthly: byMonth, memberCounts: counts)
    }
}
