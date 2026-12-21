import SwiftUI
import GymModels
import GymRepository
import ManiSwiftUIComponents

/// Gives a member a discount for a run of months. Leave "Ends" off to keep it going until it is ended later.
struct DiscountFormView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: PaymentsViewModel
    let memberId: String
    /// An earlier discount to copy when resuming, or nil for a fresh one.
    let resuming: MemberDiscount?
    let onClose: () -> Void

    @State var kind = DiscountKind.percent
    @State var value = ""
    @State var fromDate = Date()
    @State var hasEnd = false
    @State var endDate = Date()
    @State var note = ""
    @State var isSaving = false

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: resuming == nil ? "Add discount" : "Resume discount", leading: {
                Button("Cancel", action: onClose)
            })
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    GymSection("Discount") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: ManiSpacing.sm) {
                                ForEach(DiscountKind.allCases, id: \.self) { option in
                                    ManiChip(option.title, isSelected: kind == option) { kind = option }
                                }
                            }
                        }
                        ManiInputField(
                            label: kind == .percent ? "Percent off (1 to 100)" : "Amount off each cycle (\(viewModel.currency))",
                            text: $value, placeholder: "0", keyboard: .number, submitKind: .next
                        )
                        ManiInputField(label: "Reason", text: $note, placeholder: "Optional")
                    }
                    GymSection("Months") {
                        DatePicker("Starts", selection: $fromDate, displayedComponents: .date)
                            .foregroundStyle(theme.base.text)
                        Toggle("Ends", isOn: $hasEnd).foregroundStyle(theme.base.text)
                        if hasEnd {
                            DatePicker("Last discounted month", selection: $endDate, displayedComponents: .date)
                                .foregroundStyle(theme.base.text)
                        }
                        Text(hasEnd
                             ? "Applies to every billing cycle that starts from the first month to the last month."
                             : "Applies from the first month until you end it. Months before it stay charged in full.")
                            .font(.footnote)
                            .foregroundStyle(theme.base.textSecondary)
                    }
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                    ManiButton("Save", isLoading: isSaving, isEnabled: !isSaving) {
                        Task { await save() }
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .onAppear {
            viewModel.errorMessage = nil
            if let resuming {
                kind = resuming.kind
                value = String(resuming.value)
                note = resuming.note ?? ""
            }
        }
    }

    private func save() async {
        viewModel.errorMessage = nil
        guard let amount = Int(value.trimmingCharacters(in: .whitespaces)), amount > 0 else {
            viewModel.errorMessage = "Enter a whole number above zero."
            return
        }
        isSaving = true
        let details = NewDiscount(
            kind: kind,
            value: amount,
            fromMonth: MemberDiscount.monthKey(of: fromDate),
            toMonth: hasEnd ? MemberDiscount.monthKey(of: endDate) : nil,
            note: note
        )
        let saved = await viewModel.addDiscount(memberId: memberId, details)
        isSaving = false
        if saved { onClose() }
    }
}

/// Stops a running discount from a chosen month. Earlier months keep the discount; later ones are charged in full.
struct EndDiscountView: View {
    @Environment(\.maniTheme) var theme
    let viewModel: PaymentsViewModel
    let discount: MemberDiscount
    let onClose: () -> Void

    @State var stopDate = Date()
    @State var isSaving = false

    var body: some View {
        VStack(spacing: 0) {
            ManiAppBar(title: "End discount", leading: {
                Button("Cancel", action: onClose)
            })
            ScrollView {
                VStack(alignment: .leading, spacing: ManiSpacing.lg) {
                    GymSection("Stop discount from") {
                        DatePicker("Month", selection: $stopDate, displayedComponents: .date)
                            .foregroundStyle(theme.base.text)
                        Text("The month before this is the last one with the discount. You can add a new discount later to resume it.")
                            .font(.footnote)
                            .foregroundStyle(theme.base.textSecondary)
                    }
                    if let message = viewModel.errorMessage {
                        Text(message).foregroundStyle(theme.base.error)
                    }
                    ManiButton("End discount", isLoading: isSaving, isEnabled: !isSaving) {
                        Task { await save() }
                    }
                }
                .padding(ManiSpacing.lg)
            }
        }
        .background(theme.base.background.ignoresSafeArea())
        .onAppear { viewModel.errorMessage = nil }
    }

    private func save() async {
        isSaving = true
        let last = MemberDiscount.month(before: MemberDiscount.monthKey(of: stopDate))
        let ended = await viewModel.endDiscount(id: discount.id, lastMonth: last)
        isSaving = false
        if ended { onClose() }
    }
}
