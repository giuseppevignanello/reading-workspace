# Source-grounded AI

## User behavior

With an active subscription, consent and provider setup, ask about one readable source or up to ten selected sources, or request a summary. AI is unavailable in free local mode. Answers include citations that open actual source passages, and insufficient-evidence responses are distinguished. Conversation history and derived assistant messages retain model/time/token provenance.

## Contracts and implementation

Navigation update (2026-10-20): mobile's bottom AI destination has been replaced by Collections. Multi-source AI is no longer exposed through that destination. Source-level AI, web controls, consent and backend routes remain implemented pending the separately approved retirement work; this is not a claim that AI has been fully disabled.

`GroundedAi`, `AiController`, `AiMeter`, conversations/messages. Bounded keyword retrieval (24 passages / 16,000 characters), JSON provider contract, 1,000 output tokens, 45-second timeout, exact-quote validation, HTTPS outside local/test, monthly request reservation committed separately in PostgreSQL.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Consent/configuration gates, valid answer/citation/usage tests, fabricated-quote rejection, multi-source citation mapping and cross-owner denial before provider calls. Provider responses are mocked; no remote provider claim is made.

## Limitations and future changes

A configured provider and suitable retention/training terms are required. No fake model answers or live AI keys are supplied. Citation validation cannot prove all semantic claims; users verify interpretations. Embeddings, automatic stale-summary invalidation and richer history UI are future work. Multi-source retrieval and subscription gates are implemented. Provider context IDs prefix source IDs and validated citations are translated back to original document/passage/hash locators. Source sets cannot change within a conversation; changing selection starts a new conversation.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.
