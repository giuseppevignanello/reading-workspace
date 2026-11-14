package com.quolivra.app;

import android.content.ClipData;
import android.content.Intent;
import android.text.Html;
import android.text.Spanned;
import android.text.style.URLSpan;
import java.util.ArrayList;
import java.util.List;

/** Adapts Android browser shares to the text-only input expected by the plugin. */
public final class ShareLinkIntent {
    private ShareLinkIntent() {}

    public static void normalize(Intent intent) {
        if (intent == null || !(Intent.ACTION_SEND.equals(intent.getAction())
                || Intent.ACTION_SEND_MULTIPLE.equals(intent.getAction()))) return;
        List<CharSequence> candidates = new ArrayList<>();
        CharSequence textExtra = intent.getCharSequenceExtra(Intent.EXTRA_TEXT);
        boolean html = "text/html".equalsIgnoreCase(intent.getType())
                || "application/xhtml+xml".equalsIgnoreCase(intent.getType());
        // EXTRA_TEXT is normally the plain-text fallback even for HTML shares.
        // Do not entity-decode a bare signed URL (e.g. a literal &copy query).
        if (html && textExtra != null && textExtra.toString().contains("<")) {
            addHtml(candidates, textExtra.toString());
        }
        else addText(candidates, textExtra);
        addHtml(candidates, intent.getStringExtra(Intent.EXTRA_HTML_TEXT));
        ClipData clip = intent.getClipData();
        if (clip != null) {
            for (int index = 0; index < clip.getItemCount(); index++) {
                ClipData.Item item = clip.getItemAt(index);
                addText(candidates, item.getText());
                if (item.getUri() != null) candidates.add(item.getUri().toString());
                addHtml(candidates, item.getHtmlText());
            }
        }
        if (intent.getData() != null) candidates.add(intent.getData().toString());
        String text = ShareLinkText.select(candidates);
        if (text == null) return;
        intent.putExtra(Intent.EXTRA_TEXT, text);
        // Some browser shares include a preview attachment. The plugin prefers
        // EXTRA_STREAM over EXTRA_TEXT, hiding the article URL from Flutter.
        intent.removeExtra(Intent.EXTRA_STREAM);
        intent.setAction(Intent.ACTION_SEND);
        intent.setType("text/plain");
    }

    private static void addText(List<CharSequence> candidates, CharSequence text) {
        candidates.add(text);
        if (text instanceof Spanned) {
            Spanned formatted = (Spanned) text;
            for (URLSpan link : formatted.getSpans(0, formatted.length(), URLSpan.class)) {
                candidates.add(link.getURL());
            }
        }
    }

    private static void addHtml(List<CharSequence> candidates, String html) {
        // Parsing exposes anchor destinations and decodes entities without opening
        // providers, loading images, executing scripts or fetching the page.
        if (html != null) addText(candidates, Html.fromHtml(html, Html.FROM_HTML_MODE_LEGACY));
    }
}
