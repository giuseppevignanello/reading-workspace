import com.readingworkspace.mobile.SpeechLocales;
import java.util.Locale;
import java.util.Objects;

/** Run with the bundled JDK; no Android runtime or new testing dependency. */
public class SpeechLocalesTest {
    private static int assertions;
    private static void equal(Object expected, Object actual) {
        assertions++;
        if (!Objects.equals(expected, actual)) throw new AssertionError("Expected " + expected + ", got " + actual);
    }
    public static void main(String[] args) {
        equal("en-US", SpeechLocales.canonical(new Locale("eng", "USA")));
        equal("it-IT", SpeechLocales.canonical(new Locale("ita", "ITA")));
        equal("es-ES", SpeechLocales.canonical(new Locale("spa", "ESP")));
        equal("en-GB", SpeechLocales.canonical("ENG_gbr"));
        equal("it-IT", SpeechLocales.canonical("it_it"));
        equal(0, SpeechLocales.voiceRank("en-US", "eng_USA"));
        equal(1, SpeechLocales.voiceRank("it-IT", "ita"));
        equal(2, SpeechLocales.voiceRank("en-US", "en-GB"));
        equal(-1, SpeechLocales.voiceRank("en-US", "it-IT"));
        equal(-1, SpeechLocales.voiceRank("it-IT", "es-ES"));
        equal(-1, SpeechLocales.voiceRank("", ""));
        equal("it-Latn-IT", SpeechLocales.canonical("ita_Latn_ITA"));
        equal("", SpeechLocales.canonical((String) null));
        equal("", SpeechLocales.canonical((Locale) null));
        equal("", SpeechLocales.canonical("und"));
        equal(2, SpeechLocales.voiceRank("it-IT", "it-Latn-IT"));
        System.out.println(assertions + " locale assertions passed");
    }
}
