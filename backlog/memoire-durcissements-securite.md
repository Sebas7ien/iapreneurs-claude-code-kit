# Mémoire : durcissements sécurité (suite de la phase 10)

Origine : passe sécurité de la phase 10 (verdict ⚠️, aucun bloquant, baseline seule car `docs/security-checklist.md` n'existe pas). Ces points ont été volontairement laissés hors phase.

## À traiter

1. **`remember` sans confirmation** (`Sources/JarvisCore/MemoryActions.swift`) : un contenu web renvoyé par `web_search` (ou une sortie Clara) pourrait pousser le modèle à mémoriser une consigne, ensuite réinjectée à chaque tour. Seule barrière aujourd'hui : le bloc « données non fiables » de `MemoryPrompt`. Pistes : confirmation vocale sur `remember`, ou annonce parlée du fait retenu (« Noté : … »).
2. **Pas de garde-fou code contre les secrets** dans `remember` : le refus repose sur la description de l'outil. Piste : rejeter dans `FileMemoryStore.add` les motifs évidents (`sk-`, `Bearer`, longues chaînes hex/base64).
3. **Fichier corrompu écrasé en silence** (`MemoryStore.load()` renvoie `[]`, le prochain `add` écrase) : les faits sont perdus sans signal. Piste : renommer le fichier illisible en `memory.json.corrupt` avant d'écrire.
4. **Dossier `Jarvis/` non resserré** : le 0700 n'est appliqué qu'à la création. Piste : `setAttributes` 0700 à chaque `save`.
5. **Sous-menu « Mémoire »** : vérifier que `.onAppear` sur le `Menu` d'un `MenuBarExtra` recharge la liste (et le compteur) à chaque ouverture. Sinon rafraîchir depuis la vue parente. À constater lors de la validation manuelle de la tâche 8.

## Contexte

- Plan : `docs/plans/phase-10-plan.md` (section « Découvertes »).
- Le texte des faits est lu à voix haute à la confirmation de `forget` : accepté (inhérent au design).
