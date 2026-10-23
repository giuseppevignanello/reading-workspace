package com.readingworkspace.mobile;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;

/** Per-request retry inventory. Never admits online, missing or other-language voices. */
public final class SpeechVoiceFallback {
    public static final class Candidate {
        public final String id, locale;
        public final boolean networkRequired, notInstalled;
        public Candidate(String id, String locale, boolean networkRequired, boolean notInstalled) {
            this.id = id; this.locale = locale;
            this.networkRequired = networkRequired; this.notInstalled = notInstalled;
        }
    }
    private final List<Candidate> remaining = new ArrayList<>();
    public SpeechVoiceFallback(String locale, String preferred, List<Candidate> inventory) {
        for (Candidate voice : inventory) {
            if (!voice.networkRequired && !voice.notInstalled &&
                    SpeechLocales.voiceRank(locale, voice.locale) >= 0 &&
                    remaining.stream().noneMatch(existing -> existing.id.equals(voice.id))) {
                remaining.add(voice);
            }
        }
        // A stale/ineligible explicit selection must be refreshed, not silently accepted.
        if (remaining.stream().noneMatch(voice -> voice.id.equals(preferred))) {
            remaining.clear();
            return;
        }
        remaining.sort(Comparator
                .comparingInt((Candidate voice) -> voice.id.equals(preferred) ? -1 : SpeechLocales.voiceRank(locale, voice.locale))
                .thenComparingInt(voice -> voice.id.endsWith("-language") ? 1 : 0)
                .thenComparing(voice -> voice.id));
    }
    public Candidate next() { return remaining.isEmpty() ? null : remaining.remove(0); }
}
