package com.readingworkspace.mobile;

/** Preserve the asynchronous loadVoice item queued by Android setVoice. */
public final class SpeechQueue {
    private SpeechQueue() {}
    // Android TextToSpeech.QUEUE_ADD. Keep the adapter free of Android for JVM tests.
    public static final int APPEND = 1;
    public interface Port<V> {
        void stop();
        int selectVoice(V voice);
        int speak(String text, int queueMode, String utteranceId);
    }
    public static <V> int activate(Port<V> port, V voice) {
        // Flush old audio BEFORE selecting a voice. Flushing after selection
        // also flushes the engine's pending loadVoice item for this caller.
        port.stop();
        return port.selectVoice(voice);
    }
    public static <V> int enqueue(Port<V> port, String text, String utteranceId) {
        return port.speak(text, APPEND, utteranceId);
    }
}
