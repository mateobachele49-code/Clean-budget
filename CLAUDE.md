# Clean Budget

App de budget en français, hors ligne, sans compte ni serveur. Tout le code de l'app est dans `index.html` (HTML, CSS et JS sans framework).

## Façon de travailler

- Réponds en français, simplement. N'affiche pas le code dans la discussion : modifie les fichiers et envoie-les sur GitHub.
- Dis ce qui a été testé et ce qui reste à vérifier sur l'iPhone.

## Les deux branches

- `main` : version web (GitHub Pages).
- `app-ios` : version iPhone (Capacitor). Chaque envoi lance une compilation Codemagic, qui annule celle en cours.
- `index.html` et `sw.js` doivent rester identiques sur les deux branches : tout changement de l'app va sur `main` ET sur `app-ios`.
- Ne fusionne pas les branches entre elles : `ios/`, `native/`, `scripts/`, `package.json` et `codemagic.yaml` n'existent que sur `app-ios`.
- Avant de commencer, récupère la dernière version des deux branches.

## À chaque nouvelle version

1. Augmente `const VER` dans `index.html`.
2. Augmente le nom du cache dans `sw.js` (9.22 → `clean-budget-v9220`), sinon les anciennes copies restent affichées.
3. Sur `app-ios`, lance `npm ci` puis `npm run build` : le script s'arrête si un repère qu'il cherche dans `index.html` a changé.

## Repères dans le code

- `S` : toutes les données (`S.tx` opérations, `S.rec` récurrents, `S.cats` catégories, `S.o` réglages). `save()` enregistre, `render()` redessine.
- Nouveau réglage : valeur par défaut dans `OD`. Données existantes : `norm()` les complète, ne casse jamais une ancienne sauvegarde.
- `prange()` et `pk()` : période du mois, qui peut commencer le jour de la paie. Si la paie est en retard, la période continue jusqu'à aujourd'hui.
- Solde = revenus − dépenses − épargne.
- Textes écrits en français, traduits par `I18N_D` (exacts) et `I18N_P` (motifs). L'anglais est en bêta : ajoute la traduction de chaque nouveau texte, selon le sens.
- Boutons : `data-a="nom"` appelle `act.nom`.
- `native/native.js` : pont avec l'iPhone. Les paiements Apple Pay, Siri et montre restent en attente (`takePending`) jusqu'à confirmation (`ackPending`).

## Pièges connus

- `ApplePayIntent.swift` : le paramètre `amount` doit rester un `String` obligatoire. Le rendre facultatif a coïncidé avec l'arrêt de l'ajout des paiements.
- Les suppressions (opérations et catégories) ont souvent cassé : reteste-les après tout changement des listes ou des fenêtres.
- Teste l'affichage à la taille d'un iPhone (375 et 402 px de large), en clair et en sombre.
