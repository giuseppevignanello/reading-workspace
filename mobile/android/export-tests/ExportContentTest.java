import com.readingworkspace.mobile.ExportContent;
import java.io.*;
import java.util.Arrays;

public class ExportContentTest {
    private static final byte[] CONTENT = new byte[20000];
    static { for (int i = 0; i < CONTENT.length; i++) CONTENT[i] = (byte) i; }

    private static class Provider implements ExportContent.Destination {
        byte[] saved = {1, 2, 3};
        int writes;
        int lostWrites;
        boolean closed;
        boolean corrupt;
        int lengthDelta;
        public OutputStream openOutput() {
            writes++;
            closed = false;
            return new ByteArrayOutputStream() {
                @Override public void close() {
                    saved = writes <= lostWrites ? new byte[0] : toByteArray();
                    if (corrupt && saved.length > 0) saved[0] ^= 1;
                    if (lengthDelta != 0) saved = Arrays.copyOf(saved, saved.length + lengthDelta);
                    closed = true;
                }
            };
        }
        public InputStream openInput() {
            if (!closed) throw new AssertionError("Read before close");
            return new ByteArrayInputStream(saved);
        }
    }

    public static void main(String[] args) throws Exception {
        Provider normal = new Provider();
        ExportContent.save(CONTENT, normal);
        check(normal.writes == 1 && Arrays.equals(normal.saved, CONTENT));

        Provider transientEmpty = new Provider();
        transientEmpty.lostWrites = 1;
        ExportContent.save(CONTENT, transientEmpty);
        check(transientEmpty.writes == 2 && Arrays.equals(transientEmpty.saved, CONTENT));

        Provider empty = new Provider();
        empty.lostWrites = 2;
        expectFailure(() -> ExportContent.save(CONTENT, empty));
        check(empty.writes == 2);
        Provider corrupt = new Provider();
        corrupt.corrupt = true;
        expectFailure(() -> ExportContent.save(CONTENT, corrupt));
        for (int delta : new int[] {-1, 1}) {
            Provider wrongLength = new Provider();
            wrongLength.lengthDelta = delta;
            expectFailure(() -> ExportContent.save(CONTENT, wrongLength));
            check(wrongLength.writes == 2);
        }
        expectFailure(() -> ExportContent.save(new byte[0], normal));
        ExportContent.Destination broken = new ExportContent.Destination() {
            public OutputStream openOutput() throws IOException { throw new IOException("denied"); }
            public InputStream openInput() { throw new AssertionError(); }
        };
        expectFailure(() -> ExportContent.save(CONTENT, broken));
        Provider unreadable = new Provider() {
            @Override public InputStream openInput() { return null; }
        };
        expectFailure(() -> ExportContent.save(CONTENT, unreadable));
        System.out.println("ExportContentTest passed");
    }
    interface Operation { void run() throws Exception; }
    static void expectFailure(Operation op) throws Exception {
        try { op.run(); } catch (IOException expected) { return; }
        throw new AssertionError("Expected save failure");
    }
    static void check(boolean value) { if (!value) throw new AssertionError(); }
}
