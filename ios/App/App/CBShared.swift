import Foundation

/// Texte dans la langue choisie dans l'app : tr("français", "english").
/// La langue est écrite par la page dans le groupe partagé ; sans elle, celle de l'iPhone (français, sinon anglais).
func tr(_ fr: String, _ en: String) -> String { CBShared.en ? en : fr }

/// Données partagées entre l'app, Siri / Raccourcis et les widgets (App Group).
enum CBShared {
    static let group = "group.com.mateobachele.cleanbudget"
    static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

    /// "fr" ou "en" : la langue de l'app, sinon celle de l'iPhone.
    static var lang: String {
        if let l = defaults?.string(forKey: "lang"), l == "fr" || l == "en" { return l }
        return (Locale.preferredLanguages.first ?? "fr").hasPrefix("fr") ? "fr" : "en"
    }
    static var en: Bool { lang == "en" }
    /// Format des nombres et des dates : « fr_FR » ou « en_GB ».
    static var locale: Locale { Locale(identifier: en ? "en_GB" : "fr_FR") }

    struct Cat: Codable, Hashable {
        var id: String?
        var n: String            // nom
        var ic: String?          // emoji
        var v: String            // dépensé ce mois
        var l: String?           // plafond (vide si aucun)
        var pct: Double?         // dépensé / plafond (peut dépasser 1)
        var col: String          // couleur (hex)
        var vr: Double?          // dépensé (nombre)
        var lr: Double?          // plafond (nombre)
    }

    struct Bill: Codable, Hashable {
        var n: String            // « Loyer »
        var a: String            // « 650,00 € »
        var w: String            // « Demain », « le 3 déc »
    }

    struct Quick: Codable, Hashable {
        var n: String            // nom de la catégorie
        var c: String            // identifiant de la catégorie
        var a: Double?           // montant fixe (nil = demander)
        var al: String           // montant affiché
        var ic: String           // symbole SF
        var col: String          // couleur (hex)
    }

    struct APCat: Codable, Hashable {
        var id: String
        var n: String
        var ic: String?
    }

    struct GoalT: Codable, Hashable { var t: String; var v: String; var of: String; var rest: String; var p: Double; var eta: String; var rate: String }
    struct Recent: Codable, Hashable { var n: String; var c: String; var ic: String; var a: String; var w: String; var col: String }
    struct Cmp: Codable, Hashable { var d: String; var less: Bool; var prev: String; var cur: String; var pv: String; var cr: Double; var pr: Double; var cm: String }
    struct Acct: Codable, Hashable { var id: String; var n: String; var v: String; var raw: Double; var col: String }
    struct Chal: Codable, Hashable { var tg: String; var left: String; var p: Double; var ok: Bool; var msg: String }
    struct Tip: Codable, Hashable { var t: String; var s: String }
    struct Pay: Codable, Hashable { var d: Int; var p: Double; var paie: Bool }

    /// Dernières dépenses ajoutées, pour « annule ma dernière dépense ».
    struct LastOp: Codable, Hashable { var id: String; var n: String; var a: Double; var t: Bool; var m: Bool }   // t : aujourd'hui, m : compte dans le mois

    /// Ce qu'il faut pour ranger un paiement Apple Pay sans ouvrir l'app.
    struct AP: Codable {
        var cats: [APCat]
        var kw: [[String]]       // [expression régulière, identifiant de catégorie], dans l'ordre de priorité
        var ask: Int?            // 0 : jamais demander, 1 : si inconnue, 2 : toujours
        var other: String?       // catégorie « Autre »
    }

    /// Résumé calculé par l'app à chaque enregistrement, affiché par les widgets et Siri.
    /// Les champs ajoutés après la première version sont optionnels : un ancien résumé reste lisible.
    struct Summary: Codable {
        var solde: String        // « 342,50 € »
        var soldeNeg: Bool
        var dep: String          // dépenses du mois
        var sav: String          // épargne du mois
        var goalPct: Double?     // 0…1, nil si pas d'objectif
        var pet: String          // emoji de la mascotte
        var month: String        // « novembre »
        var hide: Bool           // montants masqués
        var bg1: String          // couleurs de fond (hex)
        var bg2: String
        var goalLabel: String?
        var perDay: String?      // reste par jour
        var perNote: String?
        var budgetPct: Double?   // dépenses / revenus du mois
        var cats: [Cat]?
        var watch: Cat?
        var curve: [Double]?     // solde jour par jour
        var curveDays: Int?
        var week: [Double]?      // 7 valeurs 0…1, lundi → dimanche
        var weekToday: Int?
        var weekTotal: String?
        var cal: [Int]?          // niveau 0…4 par jour, -1 = à venir
        var calFirst: Int?       // décalage du 1er (0 = lundi)
        var calToday: Int?
        var calMonth: String?
        var upcoming: [Bill]?
        var quick: [Quick]?
        var soldeRaw: Double?
        var depRaw: Double?
        var cur: String?
        var ap: AP?
        var goalT: GoalT?
        var recent: [Recent]?
        var cmp: Cmp?
        var accts: [Acct]?
        var acctTotal: String?
        var chal: Chal?
        var tip: Tip?
        var pay: Pay?
        var todaySp: String?
        var catsAll: [Cat]?
        var warn: Double?        // seuil d'alerte des plafonds (0,8 = 80 %)
        var sleepA: Int?         // heure où la mascotte s'endort (22)
        var sleepB: Int?         // heure où elle se réveille (7) ; égales = ne dort jamais
        var liveB: Double?       // budget du jour (activité en direct)
        var liveS: Double?       // dépensé aujourd'hui
        var live: Bool?          // activité en direct activée
        var wst: String?         // style des widgets : "app" (noir / blanc) ou "pet" (couleurs de la mascotte)
        var wkSay: String?       // phrase « Résumé de ma semaine » lue par Siri
        var lang: String?        // langue de l'app : "fr" ou "en"
        var lasts: [LastOp]?     // dernières dépenses, la plus récente en premier
    }

    /// Exemple affiché dans la galerie des widgets et pendant le chargement.
    static var sample: Summary {
        Summary(
        solde: tr("342,50 €", "€342.50"), soldeNeg: false, dep: tr("518,20 €", "€518.20"), sav: tr("120,00 €", "€120.00"),
        goalPct: 0.6, pet: "🐷", month: tr("novembre", "November"), hide: false, bg1: "#dbe9ff", bg2: "#c3d9ff",
        goalLabel: tr("120 € sur 200 €", "€120 of €200"), perDay: tr("24,00 €", "€24.00"), perNote: tr("jusqu’à la fin du mois", "until the end of the month"), budgetPct: 0.62,
        cats: [Cat(n: tr("Courses", "Groceries"), ic: "🛒", v: tr("212 €", "€212"), l: tr("250 €", "€250"), pct: 0.85, col: "#ef4444"),
               Cat(n: tr("Restaurants", "Eating out"), ic: "🍽️", v: tr("86 €", "€86"), l: tr("120 €", "€120"), pct: 0.72, col: "#f59e0b"),
               Cat(n: tr("Transport", "Transport"), ic: "🚗", v: tr("64 €", "€64"), l: tr("150 €", "€150"), pct: 0.43, col: "#06b6d4"),
               Cat(n: tr("Loisirs", "Leisure"), ic: "🎮", v: tr("40 €", "€40"), l: nil, pct: nil, col: "#8b5cf6")],
        watch: Cat(n: tr("Courses", "Groceries"), ic: "🛒", v: tr("212 €", "€212"), l: tr("250 €", "€250"), pct: 0.85, col: "#ef4444"),
        curve: [900, 860, 820, 1500, 1420, 1380, 1300, 1240, 1180, 1100, 1020, 960, 900, 860], curveDays: 30,
        week: [0.4, 0.7, 0.2, 1, 0.5, 0, 0], weekToday: 4, weekTotal: tr("86,40 €", "€86.40"),
        cal: [0, 1, 2, 0, 3, 1, 0, 2, 4, 1, 0, 2, 1, 3, 2, 0, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1, -1],
        calFirst: 6, calToday: 16, calMonth: tr("novembre", "November"),
        upcoming: [Bill(n: "Netflix", a: tr("13,49 €", "€13.49"), w: tr("Demain", "Tomorrow")), Bill(n: tr("Loyer", "Rent"), a: tr("650,00 €", "€650.00"), w: tr("le 1 déc", "1 Dec"))],
        quick: [Quick(n: tr("Courses", "Groceries"), c: "", a: nil, al: tr("montant ?", "amount?"), ic: "cart.fill", col: "#ef4444"),
                Quick(n: tr("Café", "Coffee"), c: "", a: 2.5, al: tr("2,50 €", "€2.50"), ic: "cup.and.saucer.fill", col: "#a16207"),
                Quick(n: tr("Essence", "Petrol"), c: "", a: nil, al: tr("montant ?", "amount?"), ic: "fuelpump.fill", col: "#06b6d4"),
                Quick(n: tr("Resto", "Dinner"), c: "", a: nil, al: tr("montant ?", "amount?"), ic: "fork.knife", col: "#f59e0b")],
        soldeRaw: 342.5, depRaw: 518.2, cur: "EUR", ap: nil,
        goalT: GoalT(t: tr("Objectif d’épargne", "Savings goal"), v: tr("340 €", "€340"), of: tr("600 €", "€600"), rest: tr("260 €", "€260"), p: 0.57, eta: tr("Atteint vers mars", "Reached around March"), rate: tr("au rythme de 65 € par mois", "at €65 a month")),
        recent: [Recent(n: "Carrefour", c: tr("Courses", "Groceries"), ic: "🛒", a: tr("23,80 €", "€23.80"), w: tr("aujourd’hui", "today"), col: "#ef4444"),
                 Recent(n: tr("Boulangerie", "Bakery"), c: tr("Restaurants", "Eating out"), ic: "🥐", a: tr("3,20 €", "€3.20"), w: tr("aujourd’hui", "today"), col: "#f59e0b"),
                 Recent(n: "Total", c: "Transport", ic: "⛽️", a: tr("52,10 €", "€52.10"), w: tr("hier", "yesterday"), col: "#06b6d4"),
                 Recent(n: "Netflix", c: tr("Abonnements", "Subscriptions"), ic: "📺", a: tr("13,49 €", "€13.49"), w: tr("hier", "yesterday"), col: "#8b5cf6")],
        cmp: Cmp(d: tr("−84 €", "−€84"), less: true, prev: tr("octobre", "October"), cur: tr("434 €", "€434"), pv: tr("518 €", "€518"), cr: 0.84, pr: 1, cm: tr("novembre", "November")),
        accts: [Acct(id: "a", n: tr("Compte courant", "Current account"), v: tr("1 245 €", "€1,245"), raw: 1245, col: "#2563eb"),
                Acct(id: "b", n: "Livret A", v: tr("3 400 €", "€3,400"), raw: 3400, col: "#f5a524"),
                Acct(id: "c", n: tr("Espèces", "Cash"), v: tr("60 €", "€60"), raw: 60, col: "#22a06b")],
        acctTotal: tr("4 705 €", "€4,705"),
        chal: Chal(tg: tr("80 €", "€80"), left: tr("18 €", "€18"), p: 0.78, ok: true, msg: tr("Tu tiens bon, encore 2 jours !", "You’re doing great, 2 more days!")),
        tip: Tip(t: tr("Le week-end, tu dépenses 40 % de plus qu’en semaine.", "At weekends you spend 40% more than on weekdays."), s: tr("Garde 60 € de côté pour samedi et dimanche.", "Set aside €60 for Saturday and Sunday.")),
        pay: Pay(d: 6, p: 0.2, paie: true), todaySp: tr("14 €", "€14"), catsAll: nil, warn: 0.8)
    }

    static func save(_ s: Summary) {
        if let d = try? JSONEncoder().encode(s) { defaults?.set(d, forKey: "summary") }
    }

    static func money(_ v: Double, _ cur: String?) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.locale = locale
        f.currencyCode = cur ?? "EUR"
        f.maximumFractionDigits = 2
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.2f €", v)
    }

    /// Texte simplifié pour comparer des noms de commerçants : minuscules, sans accents.
    static func key(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func summary() -> Summary? {
        guard let d = defaults?.data(forKey: "summary") else { return nil }
        return try? JSONDecoder().decode(Summary.self, from: d)
    }

    /// La file d'attente est lue et modifiée depuis plusieurs tâches (automatisation, Siri, montre, page) : une à la fois.
    private static let lock = NSRecursiveLock()

    private static func keyed(_ op: [String: Any]) -> [String: Any] {
        var o = op
        if o["k"] == nil { o["k"] = UUID().uuidString }
        if o["pid"] == nil, o["t"] != nil { o["pid"] = UUID().uuidString }
        return o
    }

    /// Opérations en attente, sans les retirer.
    static func pendingOps() -> [[String: Any]] {
        lock.lock(); defer { lock.unlock() }
        let list = defaults?.array(forKey: "pending") as? [[String: Any]] ?? []
        guard list.contains(where: { $0["k"] == nil }) else { return list }
        let out = list.map(keyed)
        defaults?.set(out, forKey: "pending")
        return out
    }

    static func ackPending(_ ids: Set<String>) {
        lock.lock(); defer { lock.unlock() }
        let list = defaults?.array(forKey: "pending") as? [[String: Any]] ?? []
        let rest = list.filter { !ids.contains($0["k"] as? String ?? "") }
        if rest.isEmpty { defaults?.removeObject(forKey: "pending") } else { defaults?.set(rest, forKey: "pending") }
    }

    /// Opération ajoutée par Siri, un Raccourci ou un widget, récupérée par l'app à la prochaine ouverture.
    /// Chaque opération a une clé « k » : elle reste en attente tant que l'app n'a pas confirmé l'avoir enregistrée.
    static func addPending(_ op: [String: Any]) {
        lock.lock(); defer { lock.unlock() }
        var list = defaults?.array(forKey: "pending") as? [[String: Any]] ?? []
        list.append(keyed(op))
        defaults?.set(list, forKey: "pending")
    }

    /// Catégorie choisie après coup pour un paiement déjà enregistré (même si l'app l'a déjà récupéré).
    static func setPendingCategory(_ pid: String, _ cat: String) {
        lock.lock(); defer { lock.unlock() }
        var list = defaults?.array(forKey: "pending") as? [[String: Any]] ?? []
        if let i = list.firstIndex(where: { $0["pid"] as? String == pid }) {
            list[i]["cid"] = cat
            list[i]["k"] = UUID().uuidString   // modifiée : l'ancienne confirmation ne doit pas la retirer
            list[i]["rev"] = 1
        } else {
            list.append(keyed(["fix": pid, "cid": cat]))
        }
        defaults?.set(list, forKey: "pending")
    }

    /// Montant donné après coup pour un paiement reçu sans montant. Renvoie false s'il était déjà complété.
    static func setPendingAmount(_ pid: String, _ amount: Double) -> Bool {
        lock.lock(); defer { lock.unlock() }
        var list = defaults?.array(forKey: "pending") as? [[String: Any]] ?? []
        if let i = list.firstIndex(where: { $0["pid"] as? String == pid }) {
            guard list[i]["inc"] != nil else { return false }
            list[i]["a"] = amount
            list[i].removeValue(forKey: "inc")
            list[i]["k"] = UUID().uuidString   // modifiée : l'ancienne confirmation ne doit pas la retirer
            list[i]["rev"] = 1
        } else {
            if list.contains(where: { $0["amt"] as? String == pid }) { return false }
            list.append(keyed(["amt": pid, "a": amount]))
        }
        defaults?.set(list, forKey: "pending")
        return true
    }

    /// Met à jour le solde affiché par les widgets sans attendre l'ouverture de l'app (montant négatif = dépense annulée).
    static func applySpend(_ a: Double, month: Bool = true, today: Bool = true) {
        guard var cur = summary(), let raw = cur.soldeRaw else { return }
        let nv = raw - a
        cur.soldeRaw = nv
        cur.solde = money(nv, cur.cur)
        cur.soldeNeg = nv < 0
        if month, let d = cur.depRaw {
            cur.depRaw = d + a
            cur.dep = money(d + a, cur.cur)
        }
        if today, let ls = cur.liveS { cur.liveS = max(0, ls + a) }
        save(cur)
    }

    /// Dernière dépense : d'abord celles qui attendent l'ouverture de l'app, puis celles déjà dans l'app.
    static func lastExpense() -> LastOp? {
        let list = defaults?.array(forKey: "pending") as? [[String: Any]] ?? []
        if let op = list.last(where: { $0["t"] as? String == "e" && ($0["a"] as? Double ?? 0) > 0 }) {
            let at = Date(timeIntervalSince1970: op["at"] as? Double ?? Date().timeIntervalSince1970)
            return LastOp(id: "", n: op["n"] as? String ?? "", a: op["a"] as? Double ?? 0, t: Calendar.current.isDateInToday(at), m: true)
        }
        return summary()?.lasts?.first
    }

    /// Annule la dépense donnée par lastExpense() (id vide = encore en attente).
    static func undoExpense(_ o: LastOp) {
        lock.lock(); defer { lock.unlock() }
        var list = defaults?.array(forKey: "pending") as? [[String: Any]] ?? []
        if o.id.isEmpty {
            guard let i = list.lastIndex(where: { $0["t"] as? String == "e" && $0["a"] as? Double == o.a }) else { return }
            list.remove(at: i)
        } else {
            list.append(keyed(["del": o.id]))
            if var cur = summary() {
                cur.lasts = cur.lasts?.filter { $0.id != o.id }
                save(cur)
            }
        }
        defaults?.set(list, forKey: "pending")
        applySpend(-o.a, month: o.m, today: o.t)
    }

    /// Journal des derniers passages de l'automatisation Apple Pay (affiché dans les réglages de l'app).
    static func logRun(_ text: String) {
        var l = defaults?.array(forKey: "apLog") as? [[String: Any]] ?? []
        l.append(["at": Date().timeIntervalSince1970, "m": text])
        if l.count > 30 { l.removeFirst(l.count - 30) }
        defaults?.set(l, forKey: "apLog")
    }

    /// Dossier partagé où l'app dépose les images de la mascotte.
    static func fileURL(_ name: String) -> URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?.appendingPathComponent(name)
    }
}
