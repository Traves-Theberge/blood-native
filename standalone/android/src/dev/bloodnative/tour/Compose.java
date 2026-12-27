package dev.bloodnative.tour;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.net.Uri;
import android.provider.CalendarContract;
import java.net.URI;
import org.json.JSONArray;

final class Compose {
    private final Activity activity;
    private final Engine engine;

    Compose(Activity activity, Engine engine) {
        this.activity = activity;
        this.engine = engine;
    }

    private static String text(JSONArray args, int index, int limit, boolean multiline) {
        Object raw = args.opt(index);
        if (!(raw instanceof String)) throw new IllegalArgumentException();
        String value = (String) raw;
        if (value.length() > limit || value.indexOf(0) >= 0 ||
            (!multiline && value.codePoints().anyMatch(c -> (c >= 10 && c <= 13) || c == 133 || c == 8232 || c == 8233)))
            throw new IllegalArgumentException();
        return value;
    }

    private static long date(Object raw) {
        if (!(raw instanceof Number)) throw new IllegalArgumentException();
        double ms = ((Number) raw).doubleValue();
        if (!(ms >= 0 && ms <= 253402300799999L && ms == (long) ms)) throw new IllegalArgumentException();
        return (long) ms;
    }

    static Intent draft(String operation, JSONArray args) {
        switch (operation) {
            case "mail.compose": {
                String address = text(args, 0, 254, false);
                if (args.length() != 3 || !address.matches("[A-Za-z0-9_+-]+(?:[.][A-Za-z0-9_+-]+)*@[A-Za-z0-9-]+(?:[.][A-Za-z0-9-]+)+"))
                    throw new IllegalArgumentException();
                return new Intent(Intent.ACTION_SENDTO, Uri.fromParts("mailto", address, null))
                    .putExtra(Intent.EXTRA_EMAIL, new String[]{address})
                    .putExtra(Intent.EXTRA_SUBJECT, text(args, 1, 256, false))
                    .putExtra(Intent.EXTRA_TEXT, text(args, 2, 16384, true));
            }
            case "sms.compose": {
                String number = text(args, 0, 16, false);
                if (args.length() != 2 || !number.matches("[+]?[0-9]{3,15}")) throw new IllegalArgumentException();
                return new Intent(Intent.ACTION_SENDTO, Uri.fromParts("smsto", number, null))
                    .putExtra("sms_body", text(args, 1, 4096, true));
            }
            case "calendar.compose": {
                String title = text(args, 0, 256, false);
                long start = date(args.opt(1)), end = date(args.opt(2));
                if (args.length() != 5 || start >= end ||
                    title.codePoints().allMatch(c -> Character.isWhitespace(c) || Character.isSpaceChar(c)))
                    throw new IllegalArgumentException();
                return new Intent(Intent.ACTION_INSERT, CalendarContract.Events.CONTENT_URI)
                    .putExtra(CalendarContract.Events.TITLE, title)
                    .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, start)
                    .putExtra(CalendarContract.EXTRA_EVENT_END_TIME, end)
                    .putExtra(CalendarContract.Events.EVENT_LOCATION, text(args, 3, 512, false))
                    .putExtra(CalendarContract.Events.DESCRIPTION, text(args, 4, 16384, true));
            }
            case "browser.open": {
                String raw = text(args, 0, 4096, false);
                URI uri = URI.create(raw);
                if (args.length() != 1 || !raw.startsWith("https://") || uri.getHost() == null ||
                    uri.getRawUserInfo() != null || uri.getPort() == 0 || uri.getPort() > 65535)
                    throw new IllegalArgumentException();
                return new Intent(Intent.ACTION_VIEW, Uri.parse(raw)).addCategory(Intent.CATEGORY_BROWSABLE);
            }
            default: return null;
        }
    }

    boolean call(int token, String module, String method, JSONArray args) {
        Intent intent;
        try {
            intent = draft(module + "." + method, args);
        } catch (IllegalArgumentException invalid) {
            engine.reply(token, false, 400, "Invalid draft");
            return true;
        }
        if (intent == null) return false;
        if (activity.isFinishing() || activity.isDestroyed() || !activity.hasWindowFocus()) {
            engine.reply(token, false, 409, "Cannot present now");
            return true;
        }
        try {
            activity.startActivity(intent);
            engine.reply(token, true, 200, "");
        } catch (ActivityNotFoundException | SecurityException unavailable) {
            engine.reply(token, false, 503, "No handler available");
        }
        return true;
    }
}
