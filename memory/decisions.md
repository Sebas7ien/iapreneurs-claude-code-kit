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

### ADR-002 — Mot d'activation : « Hey Jarvis » (révisé, « Mac » écarté)
**Status**: Accepted (révisé 2026-11-02)
**Date**: 2026-10-07
**Context**: « Jarvis » seul est mal transcrit par Whisper (« Service », « Quel âge »). Banc avec la voix de Seb : « Mac » 14/30, « Lumino » 11/25, « Hey Jarvis » 15/20 exact et 19/20 avec alias.
**Decision**: Mot d'activation « Hey Jarvis » (« Jarvis » seul toléré), mesuré par banc avant code ; « Mac » et « Lumino » écartés.
**Consequences**: Le matcher actuel suffit presque ; faux positifs de « Jarvis » seul à mesurer ; repli vers un moteur dédié si inacceptable.

### ADR-003 — TTS local : Phonon via Ollama au lieu de Kokoro
**Status**: Accepted
**Date**: 2026-10-26
**Context**: Voix système en qualité compact (Samantha peu naturelle), réserve de la Phase 4 ; Ollama ≥ 0.40.11 expose des modèles de parole (Phonon) via `/v1/audio/speech`.
**Decision**: Utiliser Phonon servi par l'Ollama déjà présent comme TTS principal, avec repli sur AVSpeechSynthesizer ; Kokoro n'est plus la piste.
**Consequences**: Pas de nouveau service ni de dépendance Swift ; nécessite Ollama ≥ 0.40.11 (installé 0.40.10) et du modèle `phonon` en RAM à côté du LLM.

### ADR-004 — Client MCP générique avec liste blanche d'outils en code
**Status**: Accepted
**Date**: 2026-11-09
**Context**: Besoin d'interroger Gmail, Calendar, Claude et Clara OS à la voix, en lecture + brouillons ; JARVIS n'avait que Ollama et OpenRouter comme réseau.
**Decision**: Client MCP générique (config déclarative, outils exposés comme `Action`s) avec liste blanche par serveur imposée par le code (lecture + `create_draft`), confirmation vocale pour tout brouillon.
**Consequences**: Le réseau s'élargit au-delà d'Ollama/OpenRouter (PRD § 5 et STRUCTURE à réviser) ; risque d'injection de prompt via les sorties MCP ; SDK ou client JSON-RPC maison à trancher au /plan.
