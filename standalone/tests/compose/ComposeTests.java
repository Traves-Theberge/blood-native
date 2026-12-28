package dev.bloodnative.tour;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.Intent;
import android.os.Bundle;
import android.provider.CalendarContract;
import java.util.Arrays;
import org.json.JSONArray;

final class Engine {
    void reply(int id, boolean ok, int status, String body) { throw new AssertionError(); }
}

public final class ComposeTests extends Instrumentation {
    @Override public void onCreate(Bundle data) { super.onCreate(data); start(); }

    private static Intent draft(String name, Object... args) {
        return Compose.draft(name, new JSONArray(Arrays.asList(args)));
    }

    private static void reject(String name, Object... args) {
        try { draft(name, args); }
        catch (IllegalArgumentException expected) { return; }
        throw new AssertionError(name);
    }

    private static Compose.Document document(Object... args) {
        return new Compose.Document(null, new JSONArray(Arrays.asList(args)));
    }

    private static void invalidDocument(Object... args) {
        try { document(args); }
        catch (IllegalArgumentException expected) { return; }
        throw new AssertionError("print.text");
    }

    @Override public void onStart() {
        Bundle report = new Bundle();
        try {
            Intent mail = draft("mail.compose", "first+last@example.org", "Note", "One\nTwo");
            if (!Intent.ACTION_SENDTO.equals(mail.getAction()) || !"mailto".equals(mail.getScheme()) ||
                !"first+last@example.org".equals(mail.getData().getSchemeSpecificPart()) ||
                !"Note".equals(mail.getStringExtra(Intent.EXTRA_SUBJECT)) ||
                !"One\nTwo".equals(mail.getStringExtra(Intent.EXTRA_TEXT))) throw new AssertionError();
            Intent sms = draft("sms.compose", "+15550100", "Hello");
            if (!Intent.ACTION_SENDTO.equals(sms.getAction()) || !"smsto".equals(sms.getScheme()) ||
                !"+15550100".equals(sms.getData().getSchemeSpecificPart()) ||
                !"Hello".equals(sms.getStringExtra("sms_body"))) throw new AssertionError();
            Intent event = draft("calendar.compose", "Visit", 1000, 2000, "Park", "Note");
            if (!Intent.ACTION_INSERT.equals(event.getAction()) || !CalendarContract.Events.CONTENT_URI.equals(event.getData()) ||
                event.getLongExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, 0) != 1000 ||
                event.getLongExtra(CalendarContract.EXTRA_EVENT_END_TIME, 0) != 2000) throw new AssertionError();
            draft("browser.open", "https://[2001:db8::1]/");
            Intent web = draft("browser.open", "https://example.org/?q=a%20b");
            if (!Intent.ACTION_VIEW.equals(web.getAction()) || !"https://example.org/?q=a%20b".equals(web.getDataString()))
                throw new AssertionError();
            reject("mail.compose");
            reject("mail.compose", "a@b.co", "a\nBcc: bad", "");
            reject("mail.compose", "a@b.co?cc=x", "", "");
            reject("sms.compose", "+123,456", "hi");
            reject("sms.compose", 123, "hi");
            reject("calendar.compose", "Hi", true, 2, "", "");
            reject("calendar.compose", "Hi", 2, 1, "", "");
            reject("calendar.compose", "Hi", 1.5, 2, "", "");
            reject("calendar.compose", " ", 1, 2, "", "");
            reject("browser.open", "javascript:alert(1)");
            reject("browser.open", "https://x@y.org/");
            reject("browser.open", "https://");
            reject("browser.open", "https://example.org:98765/");
            Compose.Document page = document("Example", "Line 1\nLine 2");
            if (page.paginate(500, 700) != 1) throw new AssertionError("Short text");
            Compose.Document longText = document("Example", new String(new char[120]).replace("\0", "Line\n"));
            if (longText.paginate(500, 700) < 2) throw new AssertionError("Multiple pages");
            invalidDocument("", "hi");
            invalidDocument("Title", " ");
            invalidDocument("Test\n", "abc");
            invalidDocument(new String(new char[129]).replace('\0', 'x'), "abc");
            invalidDocument("Test", new String(new char[16385]).replace('\0', 'x'));
            invalidDocument("Test", "abc", true);
            invalidDocument("Test", 3);
            report.putString("summary", "Passed four intents, print pagination and 20 rejected inputs");
            finish(Activity.RESULT_OK, report);
        } catch (Throwable error) {
            report.putString("error", android.util.Log.getStackTraceString(error));
            finish(Activity.RESULT_CANCELED, report);
        }
    }
}
