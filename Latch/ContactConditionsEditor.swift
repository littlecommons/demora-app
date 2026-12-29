//
//  ContactConditionsEditor.swift
//  When a trusted contact can be asked (docs/release-2.2.0.md §2): Anytime,
//  or only when up to four conditions are all true, each with "not" for places
//  and countries. Reuses the When & where cards, chooser, place editor and
//  country picker. Only a draft: the add receipt or the change receipt queues
//  it, and nobody can skip that wait.
//

import SwiftUI

struct ContactConditionDraft: Identifiable, Equatable {
    let id = UUID()
    var item: ContactCondition
}

/// What the form holds; `value` is nil while it can't be saved.
struct ContactConditionsDraft: Equatable {
    var limited: Bool
    var items: [ContactConditionDraft]

    init(_ conditions: [ContactCondition] = []) {
        limited = !conditions.isEmpty
        items = conditions.map { ContactConditionDraft(item: $0) }
    }

    var value: [ContactCondition]? {
        guard limited else { return [] }
        let conditions = items.map(\.item)
        return !conditions.isEmpty && ContactCondition.areValid(conditions) ? conditions : nil
    }

    /// Why it can't be saved yet.
    var problemKey: String? {
        guard value == nil else { return nil }
        return items.isEmpty ? "Add at least one condition." : "One of the conditions isn't complete."
    }
}

enum ContactConditionText {
    /// "not in Mexico", "at Home", "on weekdays".
    static func item(_ item: ContactCondition, locale: Locale) -> String {
        var calendar = Calendar.current
        calendar.locale = locale
        guard item.negated else {
            return ConditionalText.condition(item.condition, translate: tr, locale: locale, calendar: calendar)
        }
        switch item.condition {
        case .place(let place): return String(format: tr("not at %@"), place.name)
        case .country(let code):
            return String(format: tr("not in %@"), ConditionalText.countryName(code, locale: locale))
        case .days, .time, .dates:
            return ConditionalText.condition(item.condition, translate: tr, locale: locale, calendar: calendar)
        }
    }

    /// "Anytime", or "Only when: not in Mexico, on weekdays".
    static func summary(_ conditions: [ContactCondition], locale: Locale) -> String {
        guard !conditions.isEmpty else { return tr("Anytime") }
        guard ContactCondition.areValid(conditions) else { return tr("Can't read this. Choose again.") }
        return String(format: tr("Only when: %@"),
                      conditions.map { item($0, locale: locale) }.joined(separator: ", "))
    }

    /// Why a condition isn't true now, in the check-in's words.
    static func reason(_ result: ConditionResult, item: ContactCondition, locale: Locale) -> String {
        if result.reason == .unknown(.accessory) { return tr("Location from an accessory can't be used") }
        var calendar = Calendar.current
        calendar.locale = locale
        return ConditionalCheckIn.reason(result, condition: item.condition, translate: tr,
                                         locale: locale, calendar: calendar)
    }
}

/// The form itself, inside the add page or the contact's own page.
struct ContactConditionsForm: View {
    @Binding var draft: ContactConditionsDraft
    /// Only so the place editor can offer places from When & where rules.
    let contactID: UUID
    /// Off on the contact's own page, whose title already says it.
    var showsHeader = true

    @State private var showChooser = false
    @State private var chosenKind: ConditionKind?
    @State private var placeEditing: PlaceEditRequest?
    @State private var countryEditing: CountryEditRequest?

    private var full: Bool { draft.items.count >= ConditionalRule.maximumConditions }

    var body: some View {
        Group {
            if showsHeader {
                EditorSection(tr("Can approve")) { fields }
            } else {
                VStack(alignment: .leading, spacing: DemoraSpace.s) { fields }
                    .paperCard()
            }
        }
        .sheet(isPresented: $showChooser, onDismiss: addChosen) {
            ConditionChooser(conditionCount: draft.items.count) { kind in
                chosenKind = kind
                showChooser = false
            }
        }
        .sheet(item: $placeEditing) { request in
            PlaceEditor(initial: request.place, ruleID: contactID) { place in
                set(.place(place), id: request.conditionID)
            }
        }
        .sheet(item: $countryEditing) { request in
            CountryPicker(initial: request.code) { code in
                set(.country(code), id: request.conditionID)
            }
        }
    }

    @ViewBuilder private var fields: some View {
        Picker(tr("Can approve"), selection: $draft.limited) {
            Text(tr("Anytime")).tag(false)
            Text(tr("Only when…")).tag(true)
        }
        .pickerStyle(.segmented)
        if draft.limited {
            EditorNote(text: tr("All of these must be true when you ask. If Demora can't tell, you can't ask them."))
            ForEach(draft.items) { row in
                ConditionEditorCard(condition: condition(row.id), negated: negated(row.id), onEditPlace: {
                    if case .place(let place) = row.item.condition {
                        placeEditing = PlaceEditRequest(conditionID: row.id, place: place)
                    }
                }, onEditCountry: {
                    if case .country(let code) = row.item.condition {
                        countryEditing = CountryEditRequest(conditionID: row.id, code: code)
                    }
                }) {
                    draft.items.removeAll { $0.id == row.id }
                }
            }
            Button { showChooser = true } label: {
                Label(tr("Add condition"), systemImage: "plus")
                    .demoraType(.body)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .overlay(RoundedRectangle(cornerRadius: DemoraRadius.card, style: .continuous)
                        .strokeBorder(Ink.hairline, style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(full)
            .opacity(full ? 0.55 : 1)
            if full { EditorNote(text: tr("You can add up to four conditions.")) }
            if let problem = draft.problemKey { EditorNote(text: tr(problem)) }
        }
    }

    // Found by ID on every read and write, like the rule editor: a card
    // removed while its picker is still open writes nothing.
    private func condition(_ id: UUID) -> Binding<ConditionalCondition> {
        Binding(get: { draft.items.first { $0.id == id }?.item.condition ?? .days([]) },
                set: { value in
                    guard let index = draft.items.firstIndex(where: { $0.id == id }) else { return }
                    draft.items[index].item.condition = value
                })
    }

    private func negated(_ id: UUID) -> Binding<Bool> {
        Binding(get: { draft.items.first { $0.id == id }?.item.negated ?? false },
                set: { value in
                    guard let index = draft.items.firstIndex(where: { $0.id == id }) else { return }
                    draft.items[index].item.negated = value
                })
    }

    private func addChosen() {
        guard let kind = chosenKind else { return }
        chosenKind = nil
        guard !full else { return }
        switch kind {
        case .place: placeEditing = PlaceEditRequest(conditionID: nil, place: nil)
        case .country: countryEditing = CountryEditRequest(conditionID: nil, code: nil)
        case .days, .time, .dates:
            if let value = ConditionKind.defaultCondition(kind, now: Date(), calendar: .current) {
                set(value, id: nil)
            }
        }
    }

    private func set(_ condition: ConditionalCondition, id: UUID?) {
        guard condition.isValid else { return }
        if let id {
            guard let index = draft.items.firstIndex(where: { $0.id == id }) else { return }
            draft.items[index].item.condition = condition
        } else if !full {
            draft.items.append(ContactConditionDraft(item: ContactCondition(condition: condition)))
        }
    }
}

/// You → a contact → Can approve.
struct ContactConditionsPage: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let contactID: UUID
    @State private var draft = ContactConditionsDraft()
    @State private var loadedFor: [ContactCondition]?
    @State private var receipt: ChangeReceiptRequest?

    private var current: [ContactCondition]? {
        model.state.overrides.contacts.first { $0.id == contactID }?.approvalConditions
    }
    private var waiting: Bool {
        SkipWayList.pendingChange(for: contactID, kind: .contact, pending: model.state.pending) != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DemoraSpace.sectionGap) {
                if let current {
                    ContactConditionsForm(draft: $draft, contactID: contactID, showsHeader: false)
                        .disabled(waiting)
                        .opacity(waiting ? 0.6 : 1)
                    if waiting {
                        EditorNote(text: tr("A change is already waiting"))
                    } else if let value = draft.value, value != current {
                        Button(tr("Save changes")) {
                            receipt = ChangeReceiptRequest(
                                action: .setContactConditions(id: contactID, conditions: value))
                        }
                        .buttonStyle(DemoraPrimaryButtonStyle())
                    }
                } else {
                    Text(tr("This is no longer available."))
                        .demoraType(.body).foregroundStyle(Ink.inkSoft)
                }
            }
            .padding(.horizontal, DemoraSpace.pageGutter)
            .padding(.vertical, DemoraSpace.l)
            .frame(maxWidth: DemoraSpace.maxContentWidth)
            .frame(maxWidth: .infinity)
        }
        .background(Ink.paper.ignoresSafeArea())
        .casedNavigationTitle(tr("Can approve"))
        .navigationBarTitleDisplayMode(.inline)
        // Back to the contact's page, which shows the queued change.
        .changeReceipt($receipt) { dismiss() }
        .onAppear { if loadedFor == nil { reload() } }
        .onChange(of: current) { _ in reload() }
    }

    private func reload() {
        guard let current else { return }
        loadedFor = current
        draft = ContactConditionsDraft(current)
    }
}

// MARK: - The check when you ask

struct ContactConditionFailure: Identifiable, Equatable {
    let contact: TrustedContact
    let results: [ConditionResult]
    var id: UUID { contact.id }
}

/// One contact who can't be asked now, and which condition isn't true.
struct ContactConditionFailureCard: View {
    @Environment(\.locale) private var locale
    let name: String
    let failure: ContactConditionFailure

    var body: some View {
        VStack(alignment: .leading, spacing: DemoraSpace.s) {
            Text(String(format: tr("You can't ask %@ right now"), name))
                .demoraType(.cardTitle)
                .foregroundStyle(Ink.ink)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Array(zip(failure.contact.approvalConditions, failure.results).enumerated()),
                    id: \.offset) { _, row in
                ConditionRow(condition: row.0.condition, negated: row.0.negated, status: row.1.status,
                             reason: ContactConditionText.reason(row.1, item: row.0, locale: locale))
            }
        }
        .paperCard()
    }
}
