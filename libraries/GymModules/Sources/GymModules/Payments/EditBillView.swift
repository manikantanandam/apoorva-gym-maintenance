import SwiftUI
import GymModels
import ManiSwiftUIComponents

/// Corrects what one past (or current) bill charged. The plan history stays as it was; this only replaces the fees for
/// the billing cycle the tapped month belongs to, with a reason, and it can be reverted.
struct EditBillView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: PaymentsViewModel
    let member: Member
    let month: String
    let onClose: () -> Void

    @State var terms: BillTerms?
    @State var cardio = ""
    @State var strength = ""
    @State var personal = ""
    @State var reason = ""
    @State var isSaving = false
    @State var loaded = false

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "Edit bill", leading: {
                Button("Cancel", action: onClose)
            })
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    if let terms {
                        header(terms)
                        GymSection("Charge instead") {
                            ManiInputField(label: "Cardio", text: $cardio, placeholder: "0", keyboard: .number, submitKind: .next)
                            ManiInputField(label: "Strength", text: $strength, placeholder: "0", keyboard: .number, submitKind: .next)
                            ManiInputField(label: "Personal training", text: $personal, placeholder: "0", keyboard: .number, submitKind: .next)
                            HStack {
                                Text("Total").fontWeight(.semibold)
                                Spacer()
                                Text(viewModel.formatted(total)).fontWeight(.semibold)
                            }
                            .foregroundStyle(theme.base.text)
                            ManiInputField(label: "Reason", text: $reason, placeholder: "Why is this changing?")
                        }
                        if let message = viewModel.errorMessage {
                            Text(message).foregroundStyle(theme.base.error)
                        }
                        ManiButton("Save change", isLoading: isSaving, isEnabled: !isSaving) {
                            Task { await save(terms) }
                        }
                        HStack(spacing: ManiSpacing.sm) {
                            ManiChip("Waive this bill") { waive() }
                            if terms.adjustment != nil {
                                ManiChip("Revert to plan") { Task { await revert(terms) } }
                            }
                        }
                    } else if loaded {
                        ManiCard {
                            ManiEmptyState(icon: .info, title: "No bill for this month",
                                           message: "There is no bill before the member joined or after the current cycle.")
                        }
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .task {
            viewModel.errorMessage = nil
            terms = await viewModel.billTerms(memberId: member.id, month: month)
            loaded = true
            if let terms {
                let current = terms.adjustment?.fee ?? terms.planFee
                cardio = Self.text(current.cardio)
                strength = Self.text(current.strength)
                personal = Self.text(current.personal)
                reason = terms.adjustment?.reason ?? ""
            }
        }
    }

    private func header(_ terms: BillTerms) -> some View {
        ManiCard {
            VStack(alignment: .leading, spacing: ManiSpacing.xs) {
                Text(member.name).font(.headline).foregroundStyle(theme.base.text)
                Text(cycleTitle(terms)).foregroundStyle(theme.base.textSecondary)
                Text("Plan charges \(viewModel.formatted(terms.planFee.total))")
                    .font(.footnote).foregroundStyle(theme.base.textSecondary)
                if let adjustment = terms.adjustment {
                    ManiStatusBadge("Adjusted from \(viewModel.formatted(adjustment.originalTotal))", kind: .warning)
                }
                if terms.months > 1 {
                    Text("This changes the whole \(terms.months)-month cycle.")
                        .font(.footnote).foregroundStyle(theme.base.textSecondary)
                }
            }
        }
    }

    private var total: Int {
        (Int(cardio.trimmingCharacters(in: .whitespaces)) ?? 0) + (Int(strength.trimmingCharacters(in: .whitespaces)) ?? 0)
            + (Int(personal.trimmingCharacters(in: .whitespaces)) ?? 0)
    }

    private func waive() {
        cardio = "0"
        strength = "0"
        personal = "0"
        if reason.trimmingCharacters(in: .whitespaces).isEmpty { reason = "Waived" }
    }

    private func save(_ terms: BillTerms) async {
        viewModel.errorMessage = nil
        guard let c = amount(cardio), let s = amount(strength), let p = amount(personal) else {
            viewModel.errorMessage = "Enter whole-rupee amounts."
            return
        }
        isSaving = true
        let saved = await viewModel.adjustBill(memberId: member.id, month: terms.cycleStart, fee: MemberFee(cardio: c, strength: s, personal: p), reason: reason)
        isSaving = false
        if saved { onClose() }
    }

    private func revert(_ terms: BillTerms) async {
        if await viewModel.revertAdjustment(memberId: member.id, month: terms.cycleStart) { onClose() }
    }

    /// Whole rupees. Blank counts as zero; anything unreadable or negative is nil.
    private func amount(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return 0 }
        guard let value = Int(trimmed), value >= 0 else { return nil }
        return value
    }

    private static func text(_ amount: Int) -> String { amount == 0 ? "" : String(amount) }

    /// "Mar 2026", or "Jan - Mar 2026" for a longer cycle.
    private func cycleTitle(_ terms: BillTerms) -> String {
        DueReminder.label(PendingCycle(startMonth: terms.cycleStart, months: terms.months, charged: 0, paid: 0))
    }
}
