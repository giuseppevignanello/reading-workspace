package com.readingworkspace.mobile;

import android.content.ClipData;
import android.content.Intent;
import java.util.ArrayList;
import java.util.List;

/** Adapts Android browser shares to the text-only input expected by the plugin. */
public final class ShareLinkIntent {
    private ShareLinkIntent() {}

    public static void normalize(Intent intent) {
        if (intent == null || !Intent.ACTION_SEND.equals(intent.getAction())) return;
        List<CharSequence> candidates = new ArrayList<>();
        candidates.add(intent.getCharSequenceExtra(Intent.EXTRA_TEXT));
        ClipData clip = intent.getClipData();
        if (clip != null) {
            for (int index = 0; index < clip.getItemCount(); index++) {
                ClipData.Item item = clip.getItemAt(index);
                candidates.add(item.getText());
                if (item.getUri() != null) candidates.add(item.getUri().toString());
            }
        }
        String text = ShareLinkText.select(candidates);
        if (text == null) return;
        intent.putExtra(Intent.EXTRA_TEXT, text);
        // Some browser shares include a preview attachment. The plugin prefers
        // EXTRA_STREAM over EXTRA_TEXT, hiding the article URL from Flutter.
        intent.removeExtra(Intent.EXTRA_STREAM);
        intent.setType("text/plain");
    }
}
