# Brainstorm : assistant vocal macOS bilingue (jarvis-anglais)

## Idée en 1 phrase
Un assistant vocal natif macOS, à écoute active en continu, qui converse en français et en anglais (détection automatique de la langue), exécute des actions sur le Mac et répond à voix haute, avec un LLM local (Ollama) par défaut et un LLM cloud en renfort.

## Besoin clarifié
- **Pour qui** : moi seul (usage personnel, pas de multi-utilisateur).
- **Pour quoi** : ouvrir des applications ; me dire ce que j'ai à faire aujourd'hui ; m'aider dans mon travail ; m'apprendre l'anglais en conversation ; écrire des e-mails ; faire des recherches avec le LLM que je préfère.
- **Contexte** : projet from-scratch, indépendant de l'architecture JARVIS multi-services existante (Coolify). Rien à réutiliser ni à brancher.

## Contraintes connues
- macOS uniquement ; Swift envisagé (à confirmer en /architect).
- Un package d'installation (installateur) est exigé.
- Ollama pour le LLM local.
- Langues : français et anglais, détection automatique, conversation fluide dans les deux.
- Écoute active en continue ; réponses vocales (STT + TTS).
- LLM cloud via OpenRouter envisagé (DeepSeek, Perplexity, OpenAI...).
- Pas d'échec précédent signalé.

## Alternatives explorées
- **LLM 100 % local** : écarté au profit d'un hybride, car plus lent et moins précis sur les recherches et la rédaction.
- **Abonnement Claude Pro comme backend** : écarté. Pro et API sont des produits séparés, et réutiliser la connexion de l'abonnement dans une app tierce est, à ma connaissance, contraire aux conditions d'Anthropic (à vérifier).
- **OpenRouter** : retenu comme piste. Une clé unique, API compatible OpenAI, modèles interchangeables.

## Direction recommandée
- Hybride : Ollama par défaut (actions, conversation, apprentissage de l'anglais), routage vers le cloud via OpenRouter pour les recherches (Perplexity Sonar) et la rédaction lourde.
- Garder DeepSeek pour des demandes non sensibles (serveurs hors UE) ; ne pas lui envoyer les e-mails.
- Voix de bout en bout locale si possible (STT + TTS bilingues), pour la latence et la confidentialité.

## Hypothèses encore à valider
- [ ] Swift natif est le bon choix (vs autre techno) pour l'écoute continue, les permissions micro et accessibilité, et le packaging.
- [ ] L'abonnement Claude Pro ne peut pas servir de backend API (vérifier les conditions actuelles).
- [ ] Un STT local gère bien la détection automatique FR/EN et le changement de langue en cours de phrase.
- [ ] Un TTS local de qualité existe pour le français et l'anglais.
- [ ] Écoute active : wake word, ou écoute continue sans mot d'activation ? Gestion des faux déclenchements et de la consommation CPU/batterie.
- [ ] Périmètre des actions sur le Mac (ouvrir des apps, mails, agenda) et permissions macOS nécessaires (Accessibilité, Automation, Micro).
- [ ] Coût mensuel réel via OpenRouter pour l'usage prévu.
- [ ] Format du package d'installation (.pkg, .dmg, signature et notarisation Apple).
- [ ] Quel modèle Ollama tient sur ce Mac (RAM) avec une latence acceptable.

## Inspirations
Aucune recherche externe faite (Phase B non lancée). À explorer en /architect : assistants vocaux macOS locaux, STT/TTS bilingue, détection de langue.

## Prochaine étape suggérée
Nouveau projet from-scratch : `/architect docs/brainstorms/2026-10-06-assistant-vocal-macos.md`
