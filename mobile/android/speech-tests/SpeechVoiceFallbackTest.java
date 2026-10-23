import com.readingworkspace.mobile.SpeechVoiceFallback;
import com.readingworkspace.mobile.SpeechVoiceFallback.Candidate;
import java.util.List;
import java.util.Objects;

/** Production retry policy, without Android services or extra dependencies. */
public class SpeechVoiceFallbackTest {
    private static int assertions;
    private static Candidate voice(String id, String locale, boolean network, boolean missing) {
        return new Candidate(id, locale, network, missing);
    }
    private static void equal(Object expected, Object actual) {
        assertions++;
        if (!Objects.equals(expected, actual)) throw new AssertionError("Expected " + expected + ", got " + actual);
    }
    public static void main(String[] args) {
        List<Candidate> inventory = List.of(
            voice("samsung::it-IT-language", "it-IT", false, false),
            voice("google::it-b-local", "it-IT", false, false),
            voice("google::it-b-local", "it-IT", false, false),
            voice("google::it-ch-local", "it-CH", false, false),
            voice("google::en-local", "en-GB", false, false),
            voice("google::it-network", "it-IT", true, false),
            voice("samsung::it-missing", "it-IT", false, true),
            voice("samsung::invalid", "und", false, false)
        );
        SpeechVoiceFallback retry = new SpeechVoiceFallback("it-IT", "samsung::it-IT-language", inventory);
        equal("samsung::it-IT-language", retry.next().id); // User selection gets first attempt.
        equal("google::it-b-local", retry.next().id); // Failed alias can use another engine.
        equal("google::it-ch-local", retry.next().id); // Same language, actual region retained.
        equal(null, retry.next()); // No duplicate, English, network, absent or invalid fallback.
        equal(null, retry.next()); // Exhaustion cannot loop.
        for (String invalid : List.of("stale", "google::it-network", "samsung::it-missing", "google::en-local")) {
            equal(null, new SpeechVoiceFallback("it-IT", invalid, inventory).next());
        }
        equal(null, new SpeechVoiceFallback("", "samsung::it-IT-language", inventory).next());
        equal(null, new SpeechVoiceFallback("it-IT", "stale", List.of()).next());
        SpeechVoiceFallback chosen = new SpeechVoiceFallback("ita_ITA", "google::it-b-local", inventory);
        equal("google::it-b-local", chosen.next().id);
        equal("samsung::it-IT-language", chosen.next().id);
        System.out.println(assertions + " voice fallback assertions passed");
    }
}
