# 042 — Bounded local synthesis startup and persistent failures

Date: 2026-11-03

## Context

Android was reported to return from Preparing to Play without an error after
roughly ten seconds. Inspection found that DownloadedSpeech stopped the native
session before returning an initial synthesis exception. The native Stopped event
cleared the coordinator's session, so its catch handler discarded the exception.
The same race could erase a coordinator timeout. No device log was supplied to
identify the original inference failure on the reported phone.

## Decision

Publish a content-free playback_synthesis error before native startup cleanup
and suppress its cleanup Stopped event, matching existing lookahead failures.
The coordinator invalidates failed sessions before cleanup; subsequent native
Stopped/Playing events cannot erase or restart them. Explicit Play creates a new
session. Show failures immediately even if safe FFI cleanup must still drain.

Allow up to 120 seconds for downloaded voice startup and missing WAV preparation
on Android and iOS. The previous 15-second coordinator and 30-second native limits
could cancel cold on-device model loading or synthesis. System-voice startup
keeps its 15-second limit. These are failure deadlines, not latency estimates or
performance guarantees. Pause/Stop still cancel playback; an in-flight FFI call
must finish before model release, temporary-file cleanup or replacement loading.

## Contracts and limits

No method/event shape, HTTP route, dependency, database, UUID, code-point locator,
original, annotation or saved-position contract changes. Inference stays local;
there is no fallback transport or automatic model download. iOS background task
expiration and native focus/service failures can terminate earlier. This fixes
silent failure handling and premature deadlines; it does not establish which
model/runtime/output condition failed on the user's Android device.

Regression coverage uses simulated native events and delayed synthesis. Audible
Android playback and iOS native acceptance remain device checks.
