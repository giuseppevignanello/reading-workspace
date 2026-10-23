import com.readingworkspace.mobile.SpeechQueue;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.List;
import java.util.Objects;

/** Model the caller-owned loadVoice/speak queue used by Android TTS service.
 * This reproduces flush cancellation without an installed OEM engine. */
public class SpeechQueueTest {
    private static int assertions;
    private static void equal(Object expected, Object actual) {
        assertions++;
        if (!Objects.equals(expected, actual)) throw new AssertionError("Expected " + expected + ", got " + actual);
    }
    private static class Service implements SpeechQueue.Port<String> {
        final ArrayDeque<Runnable> pending = new ArrayDeque<>();
        final List<String> results = new ArrayList<>();
        String loaded = "en", selected = "en";
        int stops;
        public void stop() { stops++; pending.clear(); }
        public int selectVoice(String voice) {
            selected = voice;
            pending.add(() -> loaded = voice);
            return 0;
        }
        public int speak(String text, int mode, String token) {
            if (mode == 0) stop(); // Android QUEUE_FLUSH discards pending loadVoice too.
            String requested = selected;
            pending.add(() -> results.add(loaded.equals(requested) ? token : "ERROR_SERVICE:-4"));
            return 0;
        }
        void drain() { while (!pending.isEmpty()) pending.remove().run(); }
    }
    public static void main(String[] args) {
        Service brokenItalian = new Service();
        brokenItalian.selectVoice("it");
        brokenItalian.speak("Una frase.", 0, "old");
        brokenItalian.drain();
        equal(List.of("ERROR_SERVICE:-4"), brokenItalian.results);
        Service brokenEnglish = new Service();
        brokenEnglish.selectVoice("en");
        brokenEnglish.speak("A sentence.", 0, "english");
        brokenEnglish.drain();
        equal(List.of("english"), brokenEnglish.results); // Default was already loaded.

        for (String voice : List.of("it", "es", "en")) {
            Service engine = new Service();
            engine.speak("Old audio", 1, "discarded");
            equal(0, SpeechQueue.activate(engine, voice));
            equal(0, SpeechQueue.enqueue(engine, "New sentence", "first"));
            equal(2, engine.pending.size()); // Voice load precedes synthesis.
            engine.drain();
            equal(List.of("first"), engine.results);
            SpeechQueue.enqueue(engine, "Next sentence", "second");
            engine.drain();
            equal(List.of("first", "second"), engine.results);
            equal(1, engine.stops); // Sentence advancement never flushes.
        }
        Service interrupted = new Service();
        SpeechQueue.activate(interrupted, "it");
        SpeechQueue.enqueue(interrupted, "Pending sentence", "cancelled");
        interrupted.stop(); // Pause before loadVoice executes.
        SpeechQueue.activate(interrupted, "it"); // Resume must reload.
        SpeechQueue.enqueue(interrupted, "Resumed sentence", "resumed");
        interrupted.drain();
        equal(List.of("resumed"), interrupted.results);
        SpeechQueue.enqueue(interrupted, "Pending sentence", "skipped");
        SpeechQueue.activate(interrupted, "it"); // Skip stops old work BEFORE reloading.
        SpeechQueue.enqueue(interrupted, "Chosen sentence", "chosen");
        interrupted.drain();
        equal(List.of("resumed", "chosen"), interrupted.results);
        System.out.println(assertions + " speech queue assertions passed");
    }
}
