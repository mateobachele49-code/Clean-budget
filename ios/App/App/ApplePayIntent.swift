import AppIntents
import Capacitor
import UIKit
import Foundation
import WidgetKit
import UserNotifications

// MARK: - Rangement automatique d'un paiement

enum CBApplePay {
    /// Montant lu dans n'importe quel format : « 12,50 € », « €12.50 », « 1 234,56 », « -8.90 »…
    static func parse(_ text: String) -> Double? {
        var t = text.filter { "0123456789,.".contains($0) }
        guard !t.isEmpty else { return nil }
        if let c = t.lastIndex(of: ","), let d = t.lastIndex(of: ".") {
            // les deux séparateurs : le dernier est celui des centimes
            if c > d { t = t.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".") }
            else { t = t.replacingOccurrences(of: ",", with: "") }
        } else if t.contains(",") {
            let parts = t.split(separator: ",")
            t = (parts.count == 2 && parts[1].count <= 2) ? t.replacingOccurrences(of: ",", with: ".") : t.replacingOccurrences(of: ",", with: "")
        } else if t.filter({ $0 == "." }).count > 1 {
            t = t.replacingOccurrences(of: ".", with: "")
        }
        guard let v = Double(t), v > 0 else { return nil }
        return (v * 100).rounded() / 100
    }

    /// Catégorie probable d'un commerçant : ce que tu as déjà choisi pour lui, tes règles, puis des mots-clés.
    static func guess(_ merchant: String, _ ap: CBShared.AP?) -> String? {
        let k = CBShared.key(merchant)
        guard k.count >= 2 else { return nil }
        if let learned = CBShared.defaults?.dictionary(forKey: "apLearn") as? [String: String], let c = learned[k],
           ap?.cats.contains(where: { $0.id == c }) ?? false {
            return c
        }
        for pair in ap?.kw ?? [] where pair.count == 2 {
            guard let re = try? NSRegularExpression(pattern: pair[0], options: [.caseInsensitive]) else { continue }
            if re.firstMatch(in: k, range: NSRange(k.startIndex..., in: k)) != nil { return pair[1] }
        }
        return nil
    }

    /// Notification de l'app (remplace la bulle de Raccourcis, peu lisible).
    static func notify(title: String, subtitle: String, body: String, id: String, loud: Bool = false, category: String = "", info: [String: String] = [:]) async {
        let c = UNMutableNotificationContent()
        c.title = title
        if !subtitle.isEmpty { c.subtitle = subtitle }
        c.body = body
        c.threadIdentifier = "cb-applepay"
        c.categoryIdentifier = category
        c.userInfo = info
        if loud { c.sound = .default }
        if #available(iOS 15.0, *) { c.interruptionLevel = .active; c.relevanceScore = loud ? 1 : 0.5 }
        let req = UNNotificationRequest(identifier: "\(id)-\(Int(Date().timeIntervalSince1970 * 1000))", content: c, trigger: nil)
        try? await UNUserNotificationCenter.current().add(req)
    }

    static func learn(_ merchant: String, _ cat: String) {
        let k = CBShared.key(merchant)
        guard k.count >= 2 else { return }
        var d = CBShared.defaults?.dictionary(forKey: "apLearn") as? [String: String] ?? [:]
        d[k] = cat
        if d.count > 400 { d.removeValue(forKey: d.keys.first!) }
        CBShared.defaults?.set(d, forKey: "apLearn")
    }

    /// Évite d'ajouter deux fois le même paiement si l'automatisation se déclenche en double.
    static func isDuplicate(_ amount: Double, _ merchant: String) -> Bool {
        let now = Date().timeIntervalSince1970
        let sig = "\(amount)|\(CBShared.key(merchant))"
        let d = CBShared.defaults
        if let last = d?.dictionary(forKey: "apLast"), last["s"] as? String == sig,
           let at = last["at"] as? Double, now - at < 90 {
            return true
        }
        d?.set(["s": sig, "at": now], forKey: "apLast")
        return false
    }
}

// MARK: - Répondre depuis la notification (montant ou catégorie), sans ouvrir l'app

final class CBNotif: NSObject, UNUserNotificationCenterDelegate {
    static let shared = CBNotif()
    /// Gestion d'origine de Capacitor, pour toutes les autres notifications (rappels…)
    weak var router: NotificationRouter?

    private static let amt = "cb-amt"
    private static let pick = "cb-cat:"

    func start() { UNUserNotificationCenter.current().delegate = self }

    private static func register(_ c: UNNotificationCategory) async {
        let center = UNUserNotificationCenter.current()
        var all = await center.notificationCategories()
        if all.count > 40 { all = [] }
        all = all.filter { $0.identifier != c.identifier }
        all.insert(c)
        center.setNotificationCategories(all)
    }

    /// Champ « montant » pour un paiement reçu sans montant.
    static func amountCategory() async -> String {
        let id = "cb-ap-amount"
        let a = UNTextInputNotificationAction(identifier: amt, title: tr("Ajouter le montant", "Enter the amount"), options: [],
                                              textInputButtonTitle: tr("Ajouter", "Add"), textInputPlaceholder: tr("12,50", "12.50"))
        await register(UNNotificationCategory(identifier: id, actions: [a], intentIdentifiers: [], options: []))
        return id
    }

    /// Boutons pour changer la catégorie : les 4 où tu dépenses le plus, sauf celle déjà choisie.
    static func pickCategory(excluding cid: String?) async -> String {
        guard let s = CBShared.summary(), let cats = s.ap?.cats, !cats.isEmpty else { return "" }
        var spent: [String: Double] = [:]
        for c in s.catsAll ?? [] { if let i = c.id { spent[i] = c.vr ?? 0 } }
        let top = cats.enumerated()
            .filter { $0.element.id != cid }
            .sorted { (x, y) -> Bool in
                let a = spent[x.element.id] ?? 0, b = spent[y.element.id] ?? 0
                return a == b ? x.offset < y.offset : a > b
            }
            .prefix(4).map { $0.element }
        guard !top.isEmpty else { return "" }
        let id = "cb-ap-cat-" + top.map { $0.id }.joined(separator: "-")
        let actions = top.map { UNNotificationAction(identifier: pick + $0.id, title: "\($0.ic ?? "") \($0.n)".trimmingCharacters(in: .whitespaces), options: []) }
        await register(UNNotificationCategory(identifier: id, actions: actions, intentIdentifiers: [], options: []))
        return id
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        if let r = router { r.userNotificationCenter(center, willPresent: notification, withCompletionHandler: completionHandler) }
        else { completionHandler([.banner, .list, .sound]) }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let info = response.notification.request.content.userInfo
        let pid = info["pid"] as? String ?? ""
        let shop = info["shop"] as? String ?? ""
        let cid = info["cid"] as? String ?? ""
        let action = response.actionIdentifier
        if action == CBNotif.amt, !pid.isEmpty {
            let text = (response as? UNTextInputNotificationResponse)?.userText ?? ""
            Task {
                await CBNotif.complete(pid: pid, shop: shop, cid: cid, text: text)
                await CBNotif.finish(completionHandler)
            }
        } else if action.hasPrefix(CBNotif.pick), !pid.isEmpty {
            let c = String(action.dropFirst(CBNotif.pick.count))
            CBShared.setPendingCategory(pid, c)
            if !shop.isEmpty { CBApplePay.learn(shop, c) }
            Task { await CBNotif.finish(completionHandler) }
        } else if let r = router {
            r.userNotificationCenter(center, didReceive: response, withCompletionHandler: completionHandler)
        } else {
            completionHandler()
        }
    }

    /// App au premier plan : la page récupère le changement tout de suite. Sinon elle le fera à l'ouverture.
    @MainActor private static func finish(_ done: () -> Void) {
        if UIApplication.shared.applicationState == .active {
            NotificationCenter.default.post(name: CBWatch.pendingNote, object: nil)
        }
        done()
    }

    private static func complete(pid: String, shop: String, cid: String, text: String) async {
        let info = ["pid": pid, "shop": shop, "cid": cid]
        guard let a = CBApplePay.parse(text) else {
            await CBApplePay.notify(title: tr("Montant non reconnu", "Amount not recognised"), subtitle: shop, body: tr("Garde le doigt ici et tape juste un nombre, par exemple 12,50.", "Press and hold, then type just a number, like 12.50."), id: "cb-ap-inc", loud: true, category: await amountCategory(), info: info)
            return
        }
        guard CBShared.setPendingAmount(pid, a) else { return }   // déjà complété
        CBShared.applySpend(a)
        WidgetCenter.shared.reloadAllTimelines()
        #if canImport(ActivityKit)
        if #available(iOS 16.2, *) { await CBLive.addSpent(a) }
        #endif
        let s = CBShared.summary()
        let cat = s?.ap?.cats.first(where: { $0.id == cid })
        let sub = cat.map { "\($0.ic ?? "") \($0.n)".trimmingCharacters(in: .whitespaces) } ?? tr("❓ Choisis la catégorie en gardant le doigt ici", "❓ Press and hold to pick a category")
        let hide = s?.hide ?? false
        let title = hide ? tr("Dépense enregistrée", "Expense saved") : "−\(CBShared.money(a, s?.cur))" + (shop.isEmpty ? "" : " · \(shop)")
        var body = ""
        if hide { body = tr("Montants masqués", "Amounts hidden") }
        else if let s = s, s.soldeRaw != nil { body = tr("Il te reste \(s.solde)", "\(s.solde) left") }
        await CBApplePay.notify(title: title, subtitle: sub, body: body, id: "cb-ap", category: await pickCategory(excluding: cid), info: info)
    }
}

// MARK: - Action « Enregistrer un paiement Apple Pay »

@available(iOS 17.0, *)
struct ApplePayIntent: AppIntent {
    static var title: LocalizedStringResource = "Enregistrer une transaction"
    static var description = IntentDescription("À mettre dans l’automatisation « Transaction » de Raccourcis : ajoute chaque paiement sans contact (téléphone ou montre) dans Clean Budget, rangé dans la bonne catégorie.")
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Montant", description: "Le Montant de la transaction")
    var amount: String       // même forme qu’avant la v9.18 : ton automatisation Raccourcis reste branchée

    @Parameter(title: "Commerçant", description: "Le Commerçant de la transaction")
    var merchant: String?

    @Parameter(title: "Carte", description: "La Carte de la transaction (pour choisir le compte)")
    var card: String?

    @Parameter(title: "Catégorie", description: "Laisse vide pour que Clean Budget la trouve tout seul")
    var category: CBCategory?

    @Parameter(title: "Commentaire", description: "Un petit mot ajouté à la dépense (facultatif)")
    var comment: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Enregistrer \(\.$amount) chez \(\.$merchant)") {
            \.$card
            \.$category
            \.$comment
        }
    }

    func perform() async throws -> some IntentResult {
        let shop = (merchant ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let pid = UUID().uuidString
        CBShared.logRun(tr("Reçu de Raccourcis", "Received from Shortcuts") + " · « \(amount) »" + (shop.isEmpty ? "" : " · \(shop)"))
        guard let a = CBApplePay.parse(amount) else {
            // Réseau faible : le détail du paiement n'est pas arrivé. On garde le paiement, l'app demandera le montant.
            if CBApplePay.isDuplicate(0, shop) { return .result() }
            var inc: [String: Any] = ["t": "e", "a": 0.0, "inc": 1, "pid": pid, "at": Date().timeIntervalSince1970, "src": "ap"]
            if !shop.isEmpty { inc["n"] = shop }
            if let c = comment?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty { inc["cm"] = c }
            if let c = category?.id ?? CBApplePay.guess(shop, CBShared.summary()?.ap) { inc["cid"] = c }
            if let c = card?.trimmingCharacters(in: .whitespaces), !c.isEmpty { inc["card"] = c }
            CBShared.addPending(inc)
            CBShared.logRun(tr("Montant absent : gardé « à compléter »", "No amount: kept as “to complete”"))
            await CBApplePay.notify(title: tr("Paiement à compléter", "Payment to complete"), subtitle: shop, body: tr("Le montant n’est pas arrivé (réseau faible ?). Garde le doigt ici pour le noter, ou ouvre l’app.", "The amount didn’t come through (weak signal?). Press and hold to enter it, or open the app."), id: "cb-ap-inc", loud: true, category: await CBNotif.amountCategory(), info: ["pid": pid, "shop": shop, "cid": inc["cid"] as? String ?? ""])
            return .result()
        }
        if CBApplePay.isDuplicate(a, shop) {
            CBShared.logRun(tr("Ignoré : déjà reçu il y a moins de 90 s", "Skipped: already received under 90 s ago"))
            return .result()
        }
        var s = CBShared.summary()
        let ap = s?.ap
        let ask = ap?.ask ?? 1

        // 1. catégorie choisie dans le raccourci, 2. devinée, 3. demandée si besoin
        var catId = category?.id
        let guessed = catId == nil ? CBApplePay.guess(shop, ap) : nil

        // Le paiement est enregistré AVANT de poser la question : sans réponse, il n'est pas perdu
        var op: [String: Any] = ["t": "e", "a": a, "pid": pid, "at": Date().timeIntervalSince1970, "src": "ap"]
        if !shop.isEmpty { op["n"] = shop }
        if let c = comment?.trimmingCharacters(in: .whitespacesAndNewlines), !c.isEmpty { op["cm"] = c }
        if let c = catId ?? guessed { op["cid"] = c }
        if let c = card?.trimmingCharacters(in: .whitespaces), !c.isEmpty { op["card"] = c }
        CBShared.addPending(op)
        CBShared.logRun(tr("Dépense ajoutée : \(CBShared.money(a, s?.cur))", "Expense added: \(CBShared.money(a, s?.cur))"))

        // Widgets à jour tout de suite, sans attendre l'ouverture de l'app
        if var cur = s, let raw = cur.soldeRaw {
            let nv = raw - a
            cur.soldeRaw = nv
            cur.solde = CBShared.money(nv, cur.cur)
            cur.soldeNeg = nv < 0
            if let d = cur.depRaw {
                cur.depRaw = d + a
                cur.dep = CBShared.money(d + a, cur.cur)
            }
            if let ls = cur.liveS { cur.liveS = ls + a }
            CBShared.save(cur)
            s = cur
            WidgetCenter.shared.reloadAllTimelines()
        }

        if catId == nil, ask == 2 || (ask == 1 && guessed == nil), !(ap?.cats.isEmpty ?? true) {
            let question = shop.isEmpty ? tr("Dans quelle catégorie ranger \(CBShared.money(a, s?.cur)) ?", "Which category should \(CBShared.money(a, s?.cur)) go in?")
                                        : tr("Dans quelle catégorie ranger \(shop) ?", "Which category should \(shop) go in?")
            let prompt = IntentDialog(stringLiteral: question)
            if let picked = try? await $category.requestValue(prompt) {
                catId = picked.id
                CBShared.setPendingCategory(pid, picked.id)
                if !shop.isEmpty { CBApplePay.learn(shop, picked.id) }
            }
        }
        if catId == nil { catId = guessed }
        s = CBShared.summary() ?? s   // l'app a pu être ouverte pendant la question

        // Alerte de plafond : la catégorie vient de passer le seuil (80 % par défaut) ou son plafond
        var alert: String? = nil
        var limLine: String? = nil
        if var cur = s, let id = catId, var all = cur.catsAll, let i = all.firstIndex(where: { $0.id == id }) {
            let before = all[i].vr ?? 0
            let after = before + a
            all[i].vr = after
            if let lim = all[i].lr, lim > 0 {
                let w = cur.warn ?? 0.8
                all[i].pct = min(after / lim, 1.5)
                all[i].v = CBShared.money(after, cur.cur)
                limLine = after > lim
                    ? tr("Plafond dépassé de \(CBShared.money(after - lim, cur.cur))", "Over your limit by \(CBShared.money(after - lim, cur.cur))")
                    : tr("\(Int((after / lim * 100).rounded())) % du plafond · reste \(CBShared.money(lim - after, cur.cur))", "\(Int((after / lim * 100).rounded()))% of your limit · \(CBShared.money(lim - after, cur.cur)) left")
                let name = "\(all[i].ic ?? "") \(all[i].n)".trimmingCharacters(in: .whitespaces)
                if before <= lim && after > lim {
                    alert = tr("🚨 \(name) : plafond dépassé (\(CBShared.money(after, cur.cur)) sur \(CBShared.money(lim, cur.cur)))", "🚨 \(name): limit exceeded (\(CBShared.money(after, cur.cur)) of \(CBShared.money(lim, cur.cur)))")
                } else if before / lim < w && after / lim >= w && after <= lim {
                    alert = tr("⚠️ \(name) : \(Int((after / lim * 100).rounded())) % du plafond (\(CBShared.money(after, cur.cur)) sur \(CBShared.money(lim, cur.cur)))", "⚠️ \(name): \(Int((after / lim * 100).rounded()))% of your limit (\(CBShared.money(after, cur.cur)) of \(CBShared.money(lim, cur.cur)))")
                }
            }
            cur.catsAll = all
            CBShared.save(cur)
            s = cur
            WidgetCenter.shared.reloadAllTimelines()
        }
        #if canImport(ActivityKit)
        if #available(iOS 16.2, *) { await CBLive.addSpent(a) }
        #endif
        // Une seule notification, claire : montant et commerçant, catégorie, puis ce qu'il reste
        let cat = ap?.cats.first(where: { $0.id == catId })
        let act = await CBNotif.pickCategory(excluding: catId)
        let info = ["pid": pid, "shop": shop, "cid": catId ?? ""]
        let hide = s?.hide ?? false
        if hide {
            await CBApplePay.notify(title: tr("Dépense enregistrée", "Expense saved"), subtitle: cat.map { "\($0.ic ?? "") \($0.n)".trimmingCharacters(in: .whitespaces) } ?? "", body: tr("Montants masqués", "Amounts hidden"), id: "cb-ap", category: act, info: info)
        } else {
            let title = shop.isEmpty ? "−\(CBShared.money(a, s?.cur))" : "−\(CBShared.money(a, s?.cur)) · \(shop)"
            let sub = cat.map { "\($0.ic ?? "") \($0.n)".trimmingCharacters(in: .whitespaces) } ?? tr("❓ Catégorie à vérifier dans l’app", "❓ Check the category in the app")
            var lines: [String] = []
            if let m = alert { lines.append(m) } else if let l = limLine { lines.append(l) }
            if let s = s, s.soldeRaw != nil { lines.append(tr("Il te reste \(s.solde)", "\(s.solde) left")) }
            await CBApplePay.notify(title: title, subtitle: sub, body: lines.joined(separator: "\n"), id: "cb-ap", loud: alert != nil, category: act, info: info)
        }
        return .result()
    }
}
