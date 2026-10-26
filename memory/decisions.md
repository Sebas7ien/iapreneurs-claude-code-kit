# Décisions d'architecture du projet

> Ce fichier a deux usages :
>
> 1. **ADR fondateurs/architecturaux numérotés** (écrits par `/architect` Étape 6.6 ADR-001 + `/evoluer` Étape 5f si choix significatif). Format strict, idempotent (ne réécrit pas un ADR existant).
> 2. **Harvest libre** (écrit par `/close` lors du harvest learnings, zone `<!-- close:decisions -->` ci-dessous, format bullet libre).
>
> Les deux coexistent : ADR numérotés en tête (rigueur), bullets en bas (rapidité).

## ADR — Architecture Decision Records

> Format : `ADR-NNN — {Titre court}` puis bloc `Status / Date / Context / Decision / Consequences`. Status ∈ {Accepted, Superseded, Deprecated}. Numérotation strictement incrémentale, jamais réutilisée.

<!-- ADR-NNN entries appended here by /architect (Étape 6.6) and /evoluer (Étape 5f) -->

### ADR-001 — Stack initiale : app macOS native Swift, voix locale, LLM hybride

**Status** : Accepted
**Date** : 2026-10-06
**Context** : Brainstorm `docs/brainstorms/2026-10-06-assistant-vocal-macos.md` — assistant vocal bilingue FR/EN, usage perso, macOS uniquement. Aucun des défauts du kit (Next.js, Supabase, Vercel) ne s'applique.
**Decision** : Swift/SwiftUI menu bar app ; STT local WhisperKit ; wake word « Jarvis » via VAD + STT en V1 ; TTS voix système ; Ollama local par défaut + OpenRouter en renfort ; Keychain pour les secrets ; `.pkg` non notarisé vers /Applications.
**Consequences** :
- ✅ Voix 100 % locale (latence, confidentialité), coût cloud limité aux recherches/rédaction lourde
- ⚠️ Wake word par STT = CPU/batterie à surveiller → migration Porcupine/openWakeWord possible
- ⚠️ `project_type` du kit (`webapp`) ne correspond pas : pas de Playwright, pas de scaffold Next.js

---

## Décisions (harvest libre)

<!-- close:decisions -->
{Vide au démarrage. Premier exemple après quelques sessions :

- **2026-05-15** — BDD : Supabase au lieu de Neon. Rationale : Auth + BDD + Realtime en un, RLS native, gratuit jusqu'à 500 MB suffisant pour le MVP.
- **2026-05-22** — Hosting : Vercel au lieu de Netlify. Rationale : meilleure intégration Next.js, déploiement preview par PR, gratuit pour projet perso.
- **2026-06-01** — Email transactionnel : Resend. Rationale : DX moderne (React Email), 3000 emails/mois gratuit, dépendance minimale.}
<!-- /close:decisions -->

### ADR-002 — Mot d'activation : « Mac » au lieu de « Jarvis »
**Status**: Accepted
**Date**: 2026-10-07
**Context**: Whisper transcrit « Jarvis » en « Service » ou « Quel âge » ; l'écoute active ne déclenche pas (réserve Phase 4).
**Decision**: Remplacer le mot déclencheur par « Mac » (nom de l'app inchangé), mesuré par un banc avant tout code.
**Consequences**: Matching strict requis (mot court, risque de faux positifs) ; repli possible vers un moteur dédié si ≥ 9/10 inatteignable.

### ADR-003 — TTS local : Phonon via Ollama au lieu de Kokoro
**Status**: Accepted
**Date**: 2026-10-26
**Context**: Voix système en qualité compact (Samantha peu naturelle), réserve de la Phase 4 ; Ollama ≥ 0.40.11 expose des modèles de parole (Phonon) via `/v1/audio/speech`.
**Decision**: Utiliser Phonon servi par l'Ollama déjà présent comme TTS principal, avec repli sur AVSpeechSynthesizer ; Kokoro n'est plus la piste.
**Consequences**: Pas de nouveau service ni de dépendance Swift ; nécessite Ollama ≥ 0.40.11 (installé 0.40.10) et du modèle `phonon` en RAM à côté du LLM.
