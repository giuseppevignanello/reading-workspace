package com.quolivra.app;

import android.content.Intent;
import androidx.test.platform.app.InstrumentationRegistry;
import java.util.List;
import java.util.Map;
import org.junit.Test;
import static org.junit.Assert.*;

public class NativeShareInboxTest {
    @Test public void receiptsExistWithoutFlutterAndAckRemovesOnlySelectedDelivery() {
        // Separate test preferences in the target UID: never clear app data.
        android.content.Context context = InstrumentationRegistry.getInstrumentation().getTargetContext();
        NativeShareInbox inbox = inbox(context);
        assertTrue(inbox.retain(share("https://example.com/first")));
        NativeShareInbox reopened = inbox(context);
        List<Map<String, String>> first = reopened.pending();
        Map<String, String> receipt = first.get(first.size() - 1);
        assertEquals("https://example.com/first", receipt.get("text"));
        assertTrue(reopened.retain(share("https://example.com/second")));
        List<Map<String, String>> both = inbox(context).pending();
        Map<String, String> second = both.get(both.size() - 1);
        assertNotEquals(receipt.get("id"), second.get("id"));
        reopened.acknowledge(receipt.get("id"));
        reopened.acknowledge(receipt.get("id")); // stale ack must be harmless
        assertTrue(inbox(context).pending().contains(second));
        reopened.acknowledge(second.get("id"));
    }

    @Test public void launcherDoesNotCreateReceiptAndUnsupportedShareRemainsVisible() {
        NativeShareInbox inbox = inbox(
                InstrumentationRegistry.getInstrumentation().getTargetContext());
        int before = inbox.pending().size();
        assertFalse(inbox.retain(new Intent(Intent.ACTION_MAIN)));
        assertEquals(before, inbox.pending().size());
        assertTrue(inbox.retain(share("No URL here")));
        List<Map<String, String>> pending = inbox.pending();
        Map<String, String> receipt = pending.get(pending.size() - 1);
        assertEquals("No URL here", receipt.get("text"));
        inbox.acknowledge(receipt.get("id"));
    }

    @Test public void viewCopiesOriginalBeforeGrantExpiresAndAckCleansOnlyItsCopy() throws Exception {
        android.content.Context context = InstrumentationRegistry.getInstrumentation().getTargetContext();
        java.io.File source = java.io.File.createTempFile("reading-", ".TXT", context.getCacheDir());
        byte[] original = "Café 😀 original".getBytes(java.nio.charset.StandardCharsets.UTF_8);
        try {
            try (java.io.FileOutputStream output = new java.io.FileOutputStream(source)) { output.write(original); }
            NativeShareInbox inbox = inbox(context);
            assertTrue(inbox.retain(new Intent(Intent.ACTION_VIEW)
                    .setDataAndType(android.net.Uri.fromFile(source), "text/plain")));
            List<Map<String, String>> pending = inbox.pending();
            Map<String, String> receipt = pending.get(pending.size() - 1);
            java.io.File copy = new java.io.File(receipt.get("path"));
            assertNotEquals(source.getAbsolutePath(), copy.getAbsolutePath());
            assertEquals(source.getName(), receipt.get("filename"));
            assertArrayEquals(original, java.nio.file.Files.readAllBytes(copy.toPath()));
            assertTrue(source.delete()); // original no longer needs to be accessible
            assertArrayEquals(original, java.nio.file.Files.readAllBytes(copy.toPath()));
            inbox(context).acknowledge(receipt.get("id"));
            assertFalse(copy.exists());
        } finally { source.delete(); }
    }

    @Test public void supportedMimeTypesResolveForContentUrisWithoutBecomingBrowserHandler() {
        android.content.Context context = InstrumentationRegistry.getInstrumentation().getTargetContext();
        for (String mime : new String[] {"text/plain", "application/pdf", "application/epub+zip",
                "application/x-mobipocket-ebook"}) {
            Intent view = new Intent(Intent.ACTION_VIEW).setDataAndType(
                    android.net.Uri.parse("content://example.provider/document/book"), mime)
                    .setPackage(context.getPackageName());
            assertFalse(context.getPackageManager().queryIntentActivities(view,
                    android.content.pm.PackageManager.MATCH_DEFAULT_ONLY).isEmpty());
        }
        assertTrue(context.getPackageManager().queryIntentActivities(
                new Intent(Intent.ACTION_VIEW, android.net.Uri.parse("https://example.com"))
                    .setPackage(context.getPackageName()),
                android.content.pm.PackageManager.MATCH_DEFAULT_ONLY).isEmpty());
    }

    private Intent share(String text) {
        return new Intent(Intent.ACTION_SEND).setType("text/plain")
                .putExtra(Intent.EXTRA_TEXT, text);
    }

    private NativeShareInbox inbox(android.content.Context context) {
        return new NativeShareInbox(context, "native_share_inbox_instrumentation_tests");
    }
}
