# Capture and extraction

## User behavior

Save a URL into the inbox immediately, optionally with tags/collection. The server records the item before enqueueing extraction; hostname DNS lookup occurs in the worker, so DNS outages do not prevent saving a syntactically valid link. Private literal IPs and ambiguous numeric host forms are rejected immediately. Failure preserves the link and annotations; retry and open-original remain available. PDF/TXT imports retain encrypted originals.

## Contracts and implementation

`WorkspaceController::capture/upload/retry`, `SafeUrl`, `ArticleExtractor`, `ExtractDocument`; normalized URL hash is user-scoped. FiveFilters Readability 3.3.3 is Composer-locked for PHP 8.3 (Apache-2.0); Smalot PDF parser 2.13.1 is LGPL-3.0. Revalidate licenses when upgrading/distributing. Fetch caps: 2 MiB, 25 seconds total, 4 redirects, HTTP(S), ports 80/443, public IPs only, TLS verification, IP pinning, no proxies/scripts.

Detailed payloads and errors: [API reference](../api.md). Shared decisions: [architecture](../architecture.md).

## Validation

Durable queued capture, duplicate handling, private-address rejection, failed extraction preservation, retry, encrypted upload, source-content sanitization tests.

## Limitations and future changes

Paywalls/login/bot protection are not bypassed. Dynamic pages and scanned PDFs can fail or yield partial content. Native file imports currently require connectivity; downloaded PDFs remain readable offline. Language, publication time, canonical URL, author, and publisher are best-effort metadata; featured images are omitted.

When extending this feature, preserve ownership, source provenance, and durable retry/conflict behavior; update this document and the relevant tests with the new contract.
