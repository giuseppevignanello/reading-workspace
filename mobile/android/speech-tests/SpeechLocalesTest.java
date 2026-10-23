import com.readingworkspace.mobile.SpeechLocales;
import java.util.Locale;
import java.util.Objects;
import java.util.List;

/** Run with the bundled JDK; no Android runtime or new testing dependency. */
public class SpeechLocalesTest {
    private static int assertions;
    private static void equal(Object expected, Object actual) {
        assertions++;
        if (!Objects.equals(expected, actual)) throw new AssertionError("Expected " + expected + ", got " + actual);
    }
    public static void main(String[] args) {
        equal("", SpeechLocales.offlineExclusion(new Locale("it", "IT"), false, false));
        equal("", SpeechLocales.offlineExclusion(new Locale("ita_ITA"), false, false));
        equal("network_required", SpeechLocales.offlineExclusion(new Locale("it", "IT"), true, false));
        equal("not_installed", SpeechLocales.offlineExclusion(new Locale("it", "IT"), false, true));
        equal("network_required", SpeechLocales.offlineExclusion(new Locale("it", "IT"), true, true));
        equal("invalid_locale", SpeechLocales.offlineExclusion(Locale.ROOT, false, false));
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
        equal("it-IT", SpeechLocales.canonical(new Locale("ita_ITA")));
        equal("it-IT", SpeechLocales.canonical(new Locale("it_IT")));
        equal("it-IT", SpeechLocales.canonical("ita-ITA-x-local"));
        equal(0, SpeechLocales.voiceRank("it-IT", SpeechLocales.canonical(new Locale("ita_ITA"))));
        equal("it", SpeechLocales.installedLocale("it-IT", List.of("en-US", "it")));
        equal("it-IT", SpeechLocales.installedLocale("it-IT", List.of("it", "ita_ITA")));
        equal("it-IT", SpeechLocales.installedLocale("it-IT", List.of("en-US", "es-ES")));
        equal("it-IT", SpeechLocales.installedLocale("it-IT", List.of()));
        equal("en-GB", SpeechLocales.installedLocale("en-US", List.of("it", "eng_GBR")));
        equal("fr-CA", SpeechLocales.installedLocale("fr-FR", List.of("fr_CA")));
        equal("it-IT", SpeechLocales.canonical(new Locale("ita_ITA", "ITA")));
        equal("ita", SpeechLocales.synthesisLocale(new Locale("ita_ITA")).getISO3Language());
        equal("ITA", SpeechLocales.synthesisLocale(new Locale("ita_ITA")).getISO3Country());
        equal("it-IT", SpeechLocales.synthesisLocale(new Locale("ita", "ITA")).toLanguageTag());
        equal("it-IT", SpeechLocales.synthesisLocale(new Locale("it", "IT")).toLanguageTag());
        equal("eng", SpeechLocales.synthesisLocale(new Locale("eng", "USA")).getISO3Language());
        System.out.println(assertions + " locale assertions passed");
    }
}
