package com.readingworkspace.mobile;

import java.util.Locale;
import java.util.MissingResourceException;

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
        String tag = language(value.getLanguage());
        if (!value.getScript().isEmpty()) tag += "-" + value.getScript();
        if (!value.getCountry().isEmpty()) tag += "-" + country(value.getCountry());
        return tag.equals("und") ? "" : tag;
    }
    public static String canonical(String value) {
        if (value == null || value.trim().isEmpty()) return "";
        String[] pieces = value.trim().replace('_', '-').split("-");
        String tag = language(pieces[0]);
        for (int i = 1; i < pieces.length; i++) {
            String piece = pieces[i];
            if (piece.length() == 2 || piece.length() == 3) tag += "-" + country(piece);
            else if (piece.length() == 4) tag += "-" + piece.substring(0, 1).toUpperCase(Locale.ROOT) + piece.substring(1).toLowerCase(Locale.ROOT);
        }
        return tag.equals("und") ? "" : tag;
    }
    private static String base(String tag) { return tag.split("-", 2)[0]; }
    /** Same-language TTS variants are explicitly listed with their real locale. */
    public static int voiceRank(String requested, String candidate) {
        String wanted = canonical(requested), actual = canonical(candidate);
        if (wanted.isEmpty() || actual.isEmpty() || !base(wanted).equals(base(actual))) return -1;
        if (wanted.equalsIgnoreCase(actual)) return 0;
        return actual.equals(base(actual)) ? 1 : 2;
    }
}
