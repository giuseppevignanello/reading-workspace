package com.readingworkspace.mobile;

import java.net.URI;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/** Selects link-bearing text without changing signed queries or Unicode captions. */
public final class ShareLinkText {
    private static final Pattern URL = Pattern.compile("https?://[^\\s<>\"“”]+", Pattern.CASE_INSENSITIVE);

    private ShareLinkText() {}

    public static String select(Iterable<? extends CharSequence> candidates) {
        for (CharSequence candidate : candidates) {
            if (candidate == null) continue;
            String text = candidate.toString();
            Matcher match = URL.matcher(text);
            while (match.find()) {
                try {
                    URI uri = URI.create(match.group());
                    if (uri.getHost() != null && uri.getRawUserInfo() == null) return text;
                } catch (IllegalArgumentException ignored) {
                    // Try the next candidate; never treat a local attachment as a URL.
                }
            }
        }
        return null;
    }
}
