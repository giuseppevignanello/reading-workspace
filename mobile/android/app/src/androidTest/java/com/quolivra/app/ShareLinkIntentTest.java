package com.quolivra.app;

import android.content.ClipData;
import android.content.Intent;
import android.content.pm.ResolveInfo;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteException;
import android.net.Uri;
import android.os.SystemClock;
import android.view.accessibility.AccessibilityNodeInfo;
import android.text.SpannableString;
import androidx.test.platform.app.InstrumentationRegistry;
import org.junit.Test;
import static org.junit.Assert.*;

/** Real framework intents: these cases cannot be verified by mocked Dart callbacks. */
public class ShareLinkIntentTest {
    private static final String URL = "https://example.com/article?x=1&y=2";

    @Test public void realActivityPersistsColdAndWarmNativeDeliveries() {
        String suffix = Long.toString(SystemClock.elapsedRealtime());
        String cold = "https://example.com/native-cold-" + suffix;
        String warm = "https://example.com/native-warm-" + suffix;
        android.app.Instrumentation instrumentation = InstrumentationRegistry.getInstrumentation();
        android.content.Context context = instrumentation.getTargetContext();
        context.startActivity(new Intent(Intent.ACTION_SEND)
                .setClass(context, ShareActivity.class).setType("text/plain")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK).putExtra(Intent.EXTRA_TEXT, cold));
        awaitSaved(cold);
        // Receipt is persisted before MainActivity/Flutter handles the share.
        context.startActivity(new Intent(Intent.ACTION_SEND)
                .setClass(context, ShareActivity.class).setType("text/html")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .putExtra(Intent.EXTRA_TEXT, "Read article")
                .putExtra(Intent.EXTRA_HTML_TEXT, "<a href=\"" + warm + "\">Read article</a>"));
        awaitSaved(warm);
    }

    @Test public void rapidSharesDuringFlutterStartupAreBothSaved() {
        android.content.Context context = InstrumentationRegistry.getInstrumentation().getTargetContext();
        String prefix = "https://example.com/rapid-" + SystemClock.elapsedRealtime();
        for (int i = 0; i < 2; i++) {
            context.startActivity(new Intent(Intent.ACTION_SEND).setClass(context, ShareActivity.class)
                    .setType("text/plain").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    .putExtra(Intent.EXTRA_TEXT, prefix + "-" + i));
        }
        awaitSaved(prefix + "-0");
        awaitSaved(prefix + "-1");
    }

    @Test public void systemSharesheetTargetSavesTheArticle() {
        android.app.Instrumentation instrumentation = InstrumentationRegistry.getInstrumentation();
        android.content.Context context = instrumentation.getTargetContext();
        String url = "https://example.com/sharesheet-" + SystemClock.elapsedRealtime();
        Intent share = new Intent(Intent.ACTION_SEND).setType("text/plain")
                .setPackage(context.getPackageName()).putExtra(Intent.EXTRA_TEXT, url);
        context.startActivity(Intent.createChooser(share, "Save article")
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK));
        long deadline = SystemClock.elapsedRealtime() + 15000;
        boolean clicked = false;
        while (!clicked && SystemClock.elapsedRealtime() < deadline) {
            // Android may directly choose the only package-scoped candidate.
            if (isSaved(url)) { clicked = true; break; }
            AccessibilityNodeInfo root = instrumentation.getUiAutomation().getRootInActiveWindow();
            if (root != null) {
                for (AccessibilityNodeInfo node : root.findAccessibilityNodeInfosByText("Reading Workspace")) {
                    while (node != null && !node.isClickable()) node = node.getParent();
                    if (node != null && node.performAction(AccessibilityNodeInfo.ACTION_CLICK)) {
                        clicked = true;
                        break;
                    }
                }
            }
            if (!clicked) SystemClock.sleep(100);
        }
        assertTrue("Reading Workspace target was not selectable in the system Sharesheet", clicked);
        awaitSaved(url);
    }

    private void awaitSaved(String url) {
        long deadline = SystemClock.elapsedRealtime() + 30000;
        do {
            if (isSaved(url)) return;
            SystemClock.sleep(100);
        } while (SystemClock.elapsedRealtime() < deadline);
        fail("Native share was not persisted: " + url);
    }

    private boolean isSaved(String url) {
        java.io.File file = InstrumentationRegistry.getInstrumentation().getTargetContext()
                .getDatabasePath("reading_local.db");
        if (file.isFile()) {
            try (SQLiteDatabase db = SQLiteDatabase.openDatabase(file.getPath(), null,
                    SQLiteDatabase.OPEN_READONLY);
                 Cursor rows = db.rawQuery("SELECT payload FROM records WHERE entity = ?",
                         new String[]{"documents"})) {
                while (rows.moveToNext()) {
                    if (rows.getString(0).contains("\"original_url\":\"" + url + "\"")) return true;
                }
            } catch (SQLiteException notReady) {
                // A fresh install may not have completed schema creation yet.
            }
        }
        return false;
    }

    @Test public void browserTextFormatsResolveToOurActivity() {
        for (String type : new String[]{"text/plain", "text/html", "application/xhtml+xml"}) {
            Intent share = new Intent(Intent.ACTION_SEND).setType(type);
            boolean found = false;
            for (ResolveInfo target : InstrumentationRegistry.getInstrumentation()
                    .getTargetContext().getPackageManager().queryIntentActivities(share, 0)) {
                if ("com.quolivra.app.ShareActivity".equals(target.activityInfo.name)) found = true;
            }
            assertTrue("Share target missing for " + type, found);
        }
    }

    @Test public void formattedTextWinsOverPreview() {
        Intent share = new Intent(Intent.ACTION_SEND).setType("text/plain")
                .putExtra(Intent.EXTRA_TEXT, new SpannableString("Title\n" + URL))
                .putExtra(Intent.EXTRA_STREAM, Uri.parse("content://browser/preview"));
        ShareLinkIntent.normalize(share);
        assertEquals("Title\n" + URL, share.getStringExtra(Intent.EXTRA_TEXT));
        assertFalse(share.hasExtra(Intent.EXTRA_STREAM));
    }

    @Test public void multipleActionWithArticleTextIsDeliveredAsSingleLink() {
        Intent share = new Intent(Intent.ACTION_SEND_MULTIPLE).setType("text/plain")
                .putExtra(Intent.EXTRA_TEXT, URL);
        ShareLinkIntent.normalize(share);
        assertEquals(Intent.ACTION_SEND, share.getAction());
        assertEquals(URL, share.getStringExtra(Intent.EXTRA_TEXT));
    }

    @Test public void htmlInTextExtraDecodesSignedQuery() {
        Intent share = new Intent(Intent.ACTION_SEND).setType("text/html")
                .putExtra(Intent.EXTRA_TEXT, "<a href=\"" + URL.replace("&", "&amp;")
                        + "\">Article title</a>");
        ShareLinkIntent.normalize(share);
        assertEquals(URL, share.getStringExtra(Intent.EXTRA_TEXT));
    }

    @Test public void htmlMimeKeepsPlainFallbackQueryLiteral() {
        String url = "https://example.com/article?token=a&copy=2";
        Intent share = new Intent(Intent.ACTION_SEND).setType("text/html")
                .putExtra(Intent.EXTRA_TEXT, url);
        ShareLinkIntent.normalize(share);
        assertEquals(url, share.getStringExtra(Intent.EXTRA_TEXT));
    }

    @Test public void htmlAnchorWithoutVisibleUrlNormalizesAsText() {
        Intent share = new Intent(Intent.ACTION_SEND).setType("text/html")
                .putExtra(Intent.EXTRA_TEXT, "Article title")
                .putExtra(Intent.EXTRA_HTML_TEXT,
                        "<a href=\"https://example.com/article?x=1&amp;y=2\">Article title</a>");
        ShareLinkIntent.normalize(share);
        assertEquals(URL, share.getStringExtra(Intent.EXTRA_TEXT));
        assertEquals("text/plain", share.getType());
    }

    @Test public void clipHtmlAndUriAndIntentDataAreAccepted() {
        Intent html = new Intent(Intent.ACTION_SEND).setType("text/html");
        html.setClipData(ClipData.newHtmlText("article", "Article title",
                "<a href=\"" + URL.replace("&", "&amp;") + "\">Read</a>"));
        ShareLinkIntent.normalize(html);
        assertEquals(URL, html.getStringExtra(Intent.EXTRA_TEXT));

        Intent clip = new Intent(Intent.ACTION_SEND).setType("text/plain");
        clip.setClipData(ClipData.newRawUri("article", Uri.parse(URL)));
        ShareLinkIntent.normalize(clip);
        assertEquals(URL, clip.getStringExtra(Intent.EXTRA_TEXT));

        Intent data = new Intent(Intent.ACTION_SEND).setDataAndType(Uri.parse(URL), "text/plain");
        ShareLinkIntent.normalize(data);
        assertEquals(URL, data.getStringExtra(Intent.EXTRA_TEXT));
    }

    @Test public void attachmentOnlyAndNonShareIntentsStayUnchanged() {
        Uri attachment = Uri.parse("content://browser/preview");
        Intent image = new Intent(Intent.ACTION_SEND).setType("image/png")
                .putExtra(Intent.EXTRA_STREAM, attachment);
        ShareLinkIntent.normalize(image);
        assertEquals("image/png", image.getType());
        assertEquals(attachment, image.getParcelableExtra(Intent.EXTRA_STREAM));
        assertFalse(image.hasExtra(Intent.EXTRA_TEXT));

        Intent view = new Intent(Intent.ACTION_VIEW, Uri.parse(URL));
        ShareLinkIntent.normalize(view);
        assertEquals(Intent.ACTION_VIEW, view.getAction());
        assertFalse(view.hasExtra(Intent.EXTRA_TEXT));
    }
}
