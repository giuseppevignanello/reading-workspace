package com.readingworkspace.mobile;

import java.util.Locale;
import java.util.MissingResourceException;
import java.util.Collection;

/** Normalizes OEM/legacy ISO-3 locales without weakening offline eligibility. */
public final class SpeechLocales {
    private SpeechLocales() {}
    private static String language(String value) {
        String lower = value.toLowerCase(Locale.ROOT);
        if (lower.length() != 3) return lower;
        for (String code : Locale.getISOLanguages()) {
            try { if (new Locale(code).getISO3Language().equals(lower)) return code; }
            catch (MissingResourceException ignored) { }
        }
        return lower;
    }
    private static String country(String value) {
        String upper = value.toUpperCase(Locale.ROOT);
        if (upper.length() != 3) return upper;
        for (String code : Locale.getISOCountries()) {
            try { if (new Locale("", code).getISO3Country().equals(upper)) return code; }
            catch (MissingResourceException ignored) { }
        }
        return upper;
    }
    public static String canonical(Locale value) {
        if (value == null) return "";
        // Some OEM voices put the whole legacy tag in Locale.language.
        String tag = canonical(value.getLanguage());
        if (!value.getScript().isEmpty()) tag += "-" + value.getScript();
        String region = country(value.getCountry());
        if (!region.isEmpty() && !tag.endsWith("-" + region)) tag += "-" + region;
        return tag.equals("und") ? "" : tag;
    }
    public static String canonical(String value) {
        if (value == null || value.trim().isEmpty()) return "";
        String[] pieces = value.trim().replace('_', '-').split("-");
        String tag = language(pieces[0]);
        for (int i = 1; i < pieces.length; i++) {
            String piece = pieces[i];
            if (piece.length() == 1) break; // BCP-47 extension/private-use data.
            if (piece.length() == 2 || piece.length() == 3) tag += "-" + country(piece);
            else if (piece.length() == 4) tag += "-" + piece.substring(0, 1).toUpperCase(Locale.ROOT) + piece.substring(1).toLowerCase(Locale.ROOT);
        }
        return tag.equals("und") ? "" : tag;
    }
    private static String base(String tag) { return tag.split("-", 2)[0]; }
    /** TTS serializes ISO-3 fields from the Voice Locale, so repair OEM fields
     * before activation too, not only when displaying/matching the inventory. */
    public static Locale synthesisLocale(Locale value) {
        return Locale.forLanguageTag(canonical(value));
    }
    /** Shared by the selectable inventory and explicit diagnostics. */
    public static String offlineExclusion(Locale locale, boolean networkRequired, boolean notInstalled) {
        if (networkRequired) return "network_required";
        if (notInstalled) return "not_installed";
        if (canonical(locale).isEmpty()) return "invalid_locale";
        return "";
    }
    /** Same-language TTS variants are explicitly listed with their real locale. */
    public static int voiceRank(String requested, String candidate) {
        String wanted = canonical(requested), actual = canonical(candidate);
        if (wanted.isEmpty() || actual.isEmpty() || !base(wanted).equals(base(actual))) return -1;
        if (wanted.equalsIgnoreCase(actual)) return 0;
        return actual.equals(base(actual)) ? 1 : 2;
    }
    /** Inventory is a hint for spelling/region, never an availability gate. */
    public static String installedLocale(String requested, Collection<String> installed) {
        String best = canonical(requested);
        int rank = Integer.MAX_VALUE;
        for (String candidate : installed) {
            int next = voiceRank(requested, candidate);
            if (next >= 0 && next < rank) { best = canonical(candidate); rank = next; }
        }
        return best;
    }
}
