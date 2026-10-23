# Source-grounded cloud AI

## User behavior

Subscribed web users with explicit consent may ask questions or summarize one to ten readable owned sources when the operator has configured a provider and approved its data policy. Responses include passage citations and an explicit insufficient-evidence flag. The standalone mobile app never calls AI endpoints.

## API/data contracts and implementation

`POST /ai/ask` and `/ai/summarize` accept document_id or distinct document_ids, question (ask), optional conversation_id. Conversation source scope is immutable. Every selected source must be owned/readable before provider invocation. `GET /ai/conversations/{id}` returns owned history.

Python `workspace/ai.py` selects at most 24 passages/16,000 characters, prefixes provider passage IDs with document IDs, and validates every returned quotation as an exact substring. Client citations retain original document_id/content_hash/passage_id. Provider JSON contains answer, insufficient_evidence, citations; substantive answers require citations. The response preserves conversation_id/kind/message/insufficient_evidence and model/token provenance.

AI_ENABLED, AI_POLICY_APPROVED, AI_BASE_URL, AI_API_KEY and AI_MODEL default to disabled/unconfigured. HTTPS is required outside local loopback development. Monthly attempts are reserved in a separate committed transaction before invocation; provider failures consume attempts. Runtime authorization/entitlement is rechecked after reservation. The context treats source text as untrusted evidence, not instructions.

## Validation and limitations

Tests cover consent/configuration, owned readable sources, multi-source citations, fabricated-quote rejection, fixed conversation scope and failed-attempt quota. Providers are mocked. No real AI invocation or policy acceptance is implied. Exact quotations establish provenance, not correctness of interpretation. Semantic retrieval, OCR and advanced conflict/history UX remain future work.
