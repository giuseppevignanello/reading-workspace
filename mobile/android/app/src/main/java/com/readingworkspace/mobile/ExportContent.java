package com.readingworkspace.mobile;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;

/** Bounded read-back verification; some document providers silently lose writes. */
public final class ExportContent {
    public interface Destination {
        OutputStream openOutput() throws IOException;
        InputStream openInput() throws IOException;
    }

    public static void save(byte[] bytes, Destination destination) throws IOException {
        if (bytes == null || bytes.length == 0) throw new IOException("Empty export");
        for (int attempt = 0; attempt < 2; attempt++) {
            try (OutputStream output = destination.openOutput()) {
                if (output == null) throw new IOException("Cannot open the selected destination");
                output.write(bytes);
                output.flush();
            }
            // Reopen only after closing: a provider may commit on close.
            if (matches(bytes, destination)) return;
        }
        throw new IOException("The saved document is empty or incomplete; please choose another destination");
    }

    private static boolean matches(byte[] bytes, Destination destination) throws IOException {
        try (InputStream input = destination.openInput()) {
            if (input == null) throw new IOException("Cannot verify the saved document");
            byte[] buffer = new byte[8192];
            int offset = 0;
            int count;
            while ((count = input.read(buffer)) != -1) {
                if (count == 0) throw new IOException("Cannot read the saved document");
                if (count > bytes.length - offset) return false;
                for (int i = 0; i < count; i++) {
                    if (buffer[i] != bytes[offset + i]) return false;
                }
                offset += count;
            }
            return offset == bytes.length;
        }
    }

    private ExportContent() {}
}
