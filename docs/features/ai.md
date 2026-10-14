# Source-grounded AI

## User behavior

After consent and provider setup, ask about one readable source or request a summary. Answers include citations that open actual source passages, and insufficient-evidence responses are distinguished. Conversation history and derived assistant messages retain model/time/token provenance.

## Contracts and implementation

`GroundedAi`, `AiController`, `AiMeter`, conversations/messages. Bounded keyword retrieval (24 passages / 16,000 characters), JSON provider contract, 1,000 output tokens, 45-second timeout, exact-quote validation, HTTPS outside local/test, monthly request reservation committed separately in PostgreSQL.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Consent/configuration gates, valid answer/citation/usage tests, fabricated-quote rejection. Provider responses are mocked; no remote provider claim is made.

## Limitations and future changes

A configured provider and suitable retention/training terms are required. No fake model answers or live AI keys are supplied. Citation validation cannot prove all semantic claims; users verify interpretations. Multi-source AI, embeddings, automatic stale-summary invalidation, paid entitlements, and richer history UI are future work.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.
