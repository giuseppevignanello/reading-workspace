import com.readingworkspace.mobile.ShareLinkText;
import java.util.Arrays;

public final class ShareLinkTextTest {
    public static void main(String[] args) {
        String signed = "Titolo è qui\nhttps://example.com/story?x=1&signature=a%2Bb!";
        check(signed, ShareLinkText.select(Arrays.asList(new StringBuilder(signed))));
        check(signed, ShareLinkText.select(Arrays.asList("Article title", null, signed)));
        check("https://example.com/clip", ShareLinkText.select(Arrays.asList(null, "https://example.com/clip")));
        check(null, ShareLinkText.select(Arrays.asList("content://browser/preview.png", "file:///tmp/a", "No link")));
        check(null, ShareLinkText.select(Arrays.asList("https://user:secret@example.com")));
        check("https://example.com/valid", ShareLinkText.select(Arrays.asList("https://", "https://example.com/valid")));
        System.out.println("ShareLinkText regressions passed");
    }

    private static void check(String expected, String actual) {
        if (!java.util.Objects.equals(expected, actual)) throw new AssertionError("Unexpected selected share text");
    }
}
