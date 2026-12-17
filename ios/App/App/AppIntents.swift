import AppIntents
import Foundation
import WidgetKit

private func euros(_ v: Double) -> String {
    let f = NumberFormatter()
    f.numberStyle = .currency
    f.locale = CBShared.locale
    f.currencyCode = "EUR"
    return f.string(from: NSNumber(value: v)) ?? String(format: "%.2f €", v)
}

/// « Dis Siri, ajoute une dépense dans Clean Budget » — aussi utilisable dans Raccourcis
/// (par exemple l'automatisation « Transaction » d'Apple Pay : montant + nom du commerçant).
@available(iOS 17.0, *)
struct AddExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "Ajouter une dépense"
    static var description = IntentDescription("Ajoute une dépense dans Clean Budget, sans ouvrir l'app.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Montant", description: "Montant en euros", requestValueDialog: "Quel est le montant ?")
    var amount: Double

    @Parameter(title: "Libellé", description: "Magasin ou description (facultatif)")
    var note: String?

    @Parameter(title: "Catégorie", description: "Nom d'une de tes catégories (facultatif)")
    var category: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Ajouter \(\.$amount) € \(\.$note)") {
            \.$category
        }
    }

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let a = (abs(amount) * 100).rounded() / 100
        var op: [String: Any] = ["t": "e", "a": a, "at": Date().timeIntervalSince1970]
        if let n = note?.trimmingCharacters(in: .whitespaces), !n.isEmpty { op["n"] = n }
        if let c = category?.trimmingCharacters(in: .whitespaces), !c.isEmpty { op["c"] = c }
        CBShared.addPending(op)
        CBShared.applySpend(a)
        WidgetCenter.shared.reloadAllTimelines()
        var text = tr("Dépense de \(euros(a))", "Expense of \(euros(a))")
        if let n = op["n"] as? String { text += " (\(n))" }
        text += tr(" ajoutée à Clean Budget.", " added to Clean Budget.")
        return .result(dialog: "\(text)")
    }
}

@available(iOS 17.0, *)
struct AddIncomeIntent: AppIntent {
    static var title: LocalizedStringResource = "Ajouter un revenu"
    static var description = IntentDescription("Ajoute un revenu dans Clean Budget, sans ouvrir l'app.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Montant", description: "Montant en euros", requestValueDialog: "Quel est le montant ?")
    var amount: Double

    @Parameter(title: "Libellé", description: "Origine du revenu (facultatif)")
    var note: String?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let a = (abs(amount) * 100).rounded() / 100
        var op: [String: Any] = ["t": "r", "a": a, "at": Date().timeIntervalSince1970]
        if let n = note?.trimmingCharacters(in: .whitespaces), !n.isEmpty { op["n"] = n }
        CBShared.addPending(op)
        let text = tr("Revenu de \(euros(a)) ajouté à Clean Budget.", "Income of \(euros(a)) added to Clean Budget.")
        return .result(dialog: "\(text)")
    }
}

/// « Dis Siri, annule ma dernière dépense dans Clean Budget »
@available(iOS 17.0, *)
struct UndoExpenseIntent: AppIntent {
    static var title: LocalizedStringResource = "Annuler ma dernière dépense"
    static var description = IntentDescription("Retire la dernière dépense ajoutée, après confirmation. Elle reste 30 jours dans la corbeille de l'app.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Confirmer", description: "Laisse vide pour que Siri te demande avant d'annuler")
    var confirm: Bool?

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let o = CBShared.lastExpense() else {
            return .result(dialog: "\(tr("Je ne trouve pas de dépense à annuler.", "I can’t find an expense to undo."))")
        }
        let s = CBShared.summary()
        var what = o.n
        if !(s?.hide ?? false) {
            let m = CBShared.money(o.a, s?.cur)
            what = o.n.isEmpty ? m : "\(o.n), \(m)"
        } else if what.isEmpty {
            what = tr("montant masqué", "amount hidden")
        }
        var yes = confirm ?? false
        if confirm == nil {
            let prompt = IntentDialog(stringLiteral: tr("Annuler ta dernière dépense : \(what) ?", "Undo your last expense: \(what)?"))
            if let r = try? await $confirm.requestValue(prompt) { yes = r }
        }
        guard yes else {
            return .result(dialog: "\(tr("D’accord, je n’ai rien changé.", "OK, I haven’t changed anything."))")
        }
        CBShared.undoExpense(o)
        WidgetCenter.shared.reloadAllTimelines()
        return .result(dialog: "\(tr("C’est annulé : \(what).", "Done, undone: \(what)."))")
    }
}

/// « Dis Siri, mon solde dans Clean Budget »
@available(iOS 17.0, *)
struct BalanceIntent: AppIntent {
    static var title: LocalizedStringResource = "Mon solde"
    static var description = IntentDescription("Te dit ce qu'il te reste à dépenser ce mois-ci.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let s = CBShared.summary() else {
            return .result(dialog: "\(tr("Ouvre Clean Budget une fois pour que je connaisse ton solde.", "Open Clean Budget once so I can find out your balance."))")
        }
        if s.hide {
            return .result(dialog: "\(tr("Tes montants sont masqués dans Clean Budget.", "Your amounts are hidden in Clean Budget."))")
        }
        let text = tr("Il te reste \(s.solde). Tu as dépensé \(s.dep) en \(s.month).", "You have \(s.solde) left. You’ve spent \(s.dep) in \(s.month).")
        return .result(dialog: "\(text)")
    }
}

/// « Dis Siri, résumé de ma semaine dans Clean Budget »
@available(iOS 17.0, *)
struct WeekSummaryIntent: AppIntent {
    static var title: LocalizedStringResource = "Résumé de ma semaine"
    static var description = IntentDescription("Te dit ce que tu as dépensé cette semaine, ta plus grosse catégorie et ce qu'il te reste.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let s = CBShared.summary() else {
            return .result(dialog: "\(tr("Ouvre Clean Budget une fois pour que je connaisse ta semaine.", "Open Clean Budget once so I can find out about your week."))")
        }
        if s.hide {
            return .result(dialog: "\(tr("Tes montants sont masqués dans Clean Budget.", "Your amounts are hidden in Clean Budget."))")
        }
        let text = s.wkSay ?? tr("Cette semaine, tu as dépensé \(s.weekTotal ?? s.dep). Il te reste \(s.solde).", "This week you’ve spent \(s.weekTotal ?? s.dep). You have \(s.solde) left.")
        return .result(dialog: "\(text)")
    }
}

/// « Dis Siri, combien j'ai dépensé en courses dans Clean Budget ? »
@available(iOS 17.0, *)
struct CategorySpentIntent: AppIntent {
    static var title: LocalizedStringResource = "Dépenses d'une catégorie"
    static var description = IntentDescription("Te dit combien tu as dépensé dans une catégorie ce mois-ci, et ce qu'il te reste sur sa limite.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Catégorie", requestValueDialog: "Quelle catégorie ?")
    var category: CBCategory

    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let s = CBShared.summary() else {
            return .result(dialog: "\(tr("Ouvre Clean Budget une fois pour que je connaisse tes dépenses.", "Open Clean Budget once so I can find out about your spending."))")
        }
        if s.hide { return .result(dialog: "\(tr("Tes montants sont masqués dans Clean Budget.", "Your amounts are hidden in Clean Budget."))") }
        let all = s.catsAll ?? []
        let key = CBShared.key(category.name)
        guard let c = all.first(where: { $0.id == category.id }) ?? all.first(where: { CBShared.key($0.n) == key }) else {
            return .result(dialog: "\(tr("Je ne trouve pas la catégorie \(category.name).", "I can’t find the category \(category.name)."))")
        }
        var text = tr("Tu as dépensé \(c.v) en \(c.n) ce mois-ci.", "You’ve spent \(c.v) on \(c.n) this month.")
        if let l = c.l, let lr = c.lr, let vr = c.vr {
            let left = lr - vr
            text += left >= 0
                ? tr(" Il te reste \(CBShared.money(left, s.cur)) sur ta limite de \(l).", " You have \(CBShared.money(left, s.cur)) left of your \(l) limit.")
                : tr(" Tu as dépassé ta limite de \(l) de \(CBShared.money(-left, s.cur)).", " You’re \(CBShared.money(-left, s.cur)) over your \(l) limit.")
        }
        return .result(dialog: "\(text)")
    }
}

@available(iOS 17.0, *)
struct CleanBudgetShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenAddExpenseIntent(), phrases: [
            "Ouvre la saisie dans \(.applicationName)",
            "Saisir une dépense dans \(.applicationName)"
        ], shortTitle: "Nouvelle dépense", systemImageName: "square.and.pencil")
        AppShortcut(intent: AddExpenseIntent(), phrases: [
            "Ajoute une dépense dans \(.applicationName)",
            "Nouvelle dépense dans \(.applicationName)",
            "Note une dépense dans \(.applicationName)"
        ], shortTitle: "Ajouter une dépense", systemImageName: "minus.circle")
        AppShortcut(intent: AddIncomeIntent(), phrases: [
            "Ajoute un revenu dans \(.applicationName)",
            "Nouveau revenu dans \(.applicationName)"
        ], shortTitle: "Ajouter un revenu", systemImageName: "plus.circle")
        AppShortcut(intent: UndoExpenseIntent(), phrases: [
            "Annule ma dernière dépense dans \(.applicationName)",
            "Supprime ma dernière dépense dans \(.applicationName)"
        ], shortTitle: "Annuler ma dernière dépense", systemImageName: "arrow.uturn.backward.circle")
        AppShortcut(intent: WeekSummaryIntent(), phrases: [
            "Résumé de ma semaine dans \(.applicationName)",
            "Ma semaine dans \(.applicationName)",
            "Combien j'ai dépensé cette semaine dans \(.applicationName)"
        ], shortTitle: "Résumé de ma semaine", systemImageName: "calendar")
        AppShortcut(intent: BalanceIntent(), phrases: [
            "Mon solde dans \(.applicationName)",
            "Combien il me reste dans \(.applicationName)"
        ], shortTitle: "Mon solde", systemImageName: "eurosign.circle")
        AppShortcut(intent: CategorySpentIntent(), phrases: [
            "Combien j'ai dépensé en \(\.$category) dans \(.applicationName)",
            "Combien il me reste en \(\.$category) dans \(.applicationName)",
            "Mes dépenses \(\.$category) dans \(.applicationName)",
            "Combien j'ai dépensé par catégorie dans \(.applicationName)"
        ], shortTitle: "Dépenses d'une catégorie", systemImageName: "chart.pie")
    }
}
