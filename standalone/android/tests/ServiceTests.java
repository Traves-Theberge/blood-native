package dev.bloodnative.tour;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.Context;
import android.os.Bundle;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Arrays;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;
import org.json.JSONArray;
import org.json.JSONObject;

final class Engine {
    final LinkedBlockingQueue<Integer> replies = new LinkedBlockingQueue<>();
    boolean ok;
    int status;
    String value;

    void reply(int id, boolean success, int code, String body) {
        ok = success;
        status = code;
        value = body;
        replies.add(id);
    }
}

public final class ServiceTests extends Instrumentation {
    private static final class TestContext extends Activity {
        TestContext(Context context) { attachBaseContext(context); }
    }

    private Services services;
    private Database database;
    private int token;
    private final Engine engine = new Engine();

    @Override public void onCreate(Bundle data) { super.onCreate(data); start(); }

    @Override public void onStart() {
        Bundle result = new Bundle();
        int code = Activity.RESULT_CANCELED;
        try {
            runOnMainSync(() -> services = new Services(new TestContext(getTargetContext()), engine));
            database = new Database(getTargetContext(), engine);
            runTests();
            result.putString("summary", "Passed " + token + " service checks");
            code = Activity.RESULT_OK;
        } catch (Throwable failure) {
            result.putString("error", android.util.Log.getStackTraceString(failure));
        } finally {
            if (services != null) runOnMainSync(services::close);
            if (database != null) database.close();
            finish(code, result);
        }
    }

    private String expect(String name, int code, Object... args) throws Exception {
        String[] path = name.split("\\.");
        int id = ++token;
        runOnMainSync(() -> {
            JSONArray values = new JSONArray(Arrays.asList(args));
            if (!database.call(id, path[0], path[1], values) && !services.call(id, path[0], path[1], values))
                engine.reply(id, false, 404, "");
        });
        Integer answer = engine.replies.poll(6, TimeUnit.SECONDS);
        if (answer == null || answer != id || engine.status != code || engine.ok != (code >= 200 && code < 300))
            throw new AssertionError(name + " #" + id + " expected " + code + ", received " + answer + " status " + engine.status);
        return engine.value;
    }

    private void equal(String actual, String expected) {
        if (!expected.equals(actual)) throw new AssertionError("Wrong response for check #" + token);
    }

    private void runTests() throws Exception {
        String uuid = expect("crypto.randomUUID", 200);
        if (!uuid.matches("[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}") || uuid.equals(expect("crypto.randomUUID", 200)))
            throw new AssertionError("Expected distinct UUID v4 values");
        expect("crypto.randomUUID", 400, "unexpected");
        expect("crypto.digest", 400, "SHA256");
        expect("crypto.digest", 400, "SHA256", 1);
        expect("crypto.digest", 400, "MD5", "abc");
        equal(expect("crypto.digest", 200, "SHA256", "abc"),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
        equal(expect("crypto.digest", 200, "SHA-384", ""),
            "38b060a751ac96384cd9327eb1b1e36a21fdb71114be07434c0cc7bf63f6e1da274edebfe76f65fbd51ad2f14898b95b");
        equal(expect("crypto.digest", 200, "SHA512", "🩸"),
            "06754c80da4dde16d82cfc114e473997c76303dfa64644d42599af877ad946840e38190667aefe659f0dbf60ad4162cfae0add35b131f0e96c29c3cfcd2deb52");
        expect("speech.speak", 400, " ");
        expect("speech.speak", 400, 1);
        expect("speech.stop", 200);
        StringBuilder spoken = new StringBuilder();
        runOnMainSync(() -> {
            services.close();
            services = new Services(new TestContext(getTargetContext()), engine, done -> {
                done.accept(spoken.length() == 0);
                return new Services.Voice() {
                    public boolean queue(String message) { spoken.append(message); return true; }
                    public void release() { spoken.append("."); }
                };
            });
        });
        expect("speech.speak", 200, "Hello");
        expect("speech.speak", 200, " Tour");
        expect("speech.stop", 200);
        equal(spoken.toString(), "Hello Tour.");
        expect("speech.speak", 503, "Unavailable");
        equal(spoken.toString(), "Hello Tour..");
        runOnMainSync(() -> {
            services.close();
            services = new Services(new TestContext(getTargetContext()), engine, done -> {
                done.accept(true);
                return new Services.Voice() {
                    public boolean queue(String message) { throw new AssertionError("Stopped"); }
                    public void release() {}
                };
            });
            services.call(901, "speech", "speak", new JSONArray().put("Stopped"));
            services.call(0, "speech", "stop", new JSONArray());
        });
        if (!Integer.valueOf(901).equals(engine.replies.poll(2, TimeUnit.SECONDS)) || engine.status != 503)
            throw new AssertionError("Pending speech was not stopped");
        runOnMainSync(() -> {
            services.close();
            services = new Services(new TestContext(getTargetContext()), engine);
        });
        android.graphics.Bitmap frame = android.graphics.Bitmap.createBitmap(256,256,android.graphics.Bitmap.Config.ARGB_8888);
        frame.eraseColor(0xffffffff);
        if (QR.decode(frame) != null) throw new AssertionError("Blank image produced a code");
        String message = "bloodtour://controls";
        com.google.zxing.common.BitMatrix bits = new com.google.zxing.qrcode.QRCodeWriter()
            .encode(message,com.google.zxing.BarcodeFormat.QR_CODE,256,256);
        for (int y=0;y<256;y++) for (int x=0;x<256;x++) if (bits.get(x,y)) frame.setPixel(x,y,0xff000000);
        equal(QR.decode(frame), message);
        frame.recycle();
        for (String name : new String[]{"app.info", "device.info", "battery.state", "network.state", "locale.current", "accessibility.state"}) {
            if (new JSONObject(expect(name, 200)).length() == 0) throw new AssertionError("Empty response for " + name);
        }
        expect("http.fetch", 0, "file:///private");
        int sample = getTargetContext().getSystemService(android.hardware.SensorManager.class)
            .getDefaultSensor(android.hardware.Sensor.TYPE_ACCELEROMETER) == null ? 503 : 200;
        String reading = expect("sensors.acceleration", sample);
        if (sample == 200 && new JSONObject(reading).length() != 3) throw new AssertionError("Invalid accelerometer response");
        expect("clipboard.copy", 400, 42);
        expect("screen.keepAwake", 400, "false");
        for (String name : new String[]{"storage", "secure"}) {
            expect(name + ".get", 404, "k");
            expect(name + ".set", 400, "k");
            expect(name + ".set", 200, "k", "");
            equal(expect(name + ".get", 200, "k"), "");
            expect(name + ".set", 200, "k", "🩸");
            equal(expect(name + ".get", 200, "k"), "🩸");
            if ("storage".equals(name)) equal(expect(name + ".load", 200, "k"), "🩸");
            expect(name + ".remove", 200, "k");
            expect(name + ".get", 404, "k");
        }
        for (String path : new String[]{"../test", "/file", "a/b", ".hidden", "", "a\\b", "a\0b"}) {
            expect("files.write", 400, path, "blocked");
        }
        expect("files.write", 200, "tour.txt", "Hello");
        equal(expect("files.list", 200), "[\"tour.txt\"]");
        equal(expect("files.read", 200, "tour.txt"), "Hello");
        Path root = getTargetContext().getFilesDir().toPath().resolve("BloodFiles");
        Files.createSymbolicLink(root.resolve("link"), root.resolve("tour.txt"));
        expect("files.read", 400, "link");
        expect("files.write", 400, "link", "blocked");
        expect("files.remove", 400, "link");
        equal(expect("files.read", 200, "tour.txt"), "Hello");
        expect("files.remove", 200, "tour.txt");
        expect("files.read", 404, "tour.txt");
        expect("sqlite.execute", 200, "CREATE TABLE notes (id INTEGER PRIMARY KEY, value TEXT UNIQUE, data BLOB)", new JSONArray());
        String insert = "INSERT INTO notes VALUES (?, ?, ?)";
        JSONArray values = new JSONArray().put(1).put("Text ' ; 🩸").put(new JSONObject().put("base64", "AAH/"));
        equal(new JSONObject(expect("sqlite.execute", 200, insert, values)).getString("changes"), "1");
        expect("sqlite.execute", 409, insert, values);
        JSONObject notes = new JSONObject(expect("sqlite.execute", 200, "SELECT id, value, data FROM notes WHERE id=?", new JSONArray().put(1)));
        JSONArray note = notes.getJSONArray("rows").getJSONArray(0);
        equal(note.getString(1), values.getString(1));
        equal(note.getJSONObject(2).getString("base64"), "AAH/");
        for (String sql : new String[]{"BEGIN", "ATTACH 'other' AS other", "SELECT ?","SELECT 1; SELECT 2"})
            expect("sqlite.execute", 400, sql, new JSONArray());
        JSONArray update = new JSONArray().put("UPDATE notes SET value = ?").put(new JSONArray().put("batch"));
        JSONArray read = new JSONArray().put("SELECT value, '?;''--' FROM notes").put(new JSONArray());
        JSONArray results = new JSONArray(expect("sqlite.batch", 200, new JSONArray().put(update).put(read)));
        equal(results.getJSONObject(0).getString("changes"), "1");
        equal(results.getJSONObject(1).getString("changes"), "0");
        JSONArray row = results.getJSONObject(1).getJSONArray("rows").getJSONArray(0);
        equal(row.getString(0), "batch");
        equal(row.getString(1), "?;'--");
        JSONArray change = new JSONArray().put("UPDATE notes SET value = ?").put(new JSONArray().put("changed"));
        expect("sqlite.batch", 409, new JSONArray().put(change).put(new JSONArray().put(insert).put(values)));
        expect("sqlite.batch", 400, new JSONArray());
        for (String bad : new String[]{"COMMIT", "SAVEPOINT nested", "SELECT ?1", "SELECT 1; SELECT 2",
                "SELECT 1 -- comment", "SELECT * FROM absent", "SELECT ?"})
            expect("sqlite.batch", 400, new JSONArray().put(change).put(new JSONArray().put(bad).put(new JSONArray())));
        expect("sqlite.batch", 400, new JSONArray().put(change).put(new JSONArray().put("SELECT 1")));
        String query = "SELECT value FROM notes";
        equal(new JSONObject(expect("sqlite.execute", 200, query, new JSONArray())).getString("rows"), "[[\"batch\"]]");
        expect("sqlite.execute", 200, "CREATE TABLE child(ref INTEGER REFERENCES notes(id) DEFERRABLE INITIALLY DEFERRED)", new JSONArray());
        JSONArray badRef = new JSONArray().put("INSERT INTO child VALUES (-1)").put(new JSONArray());
        expect("sqlite.batch", 409, new JSONArray().put(change).put(badRef));
        equal(new JSONObject(expect("sqlite.execute", 200, query, new JSONArray())).getString("rows"), "[[\"batch\"]]");
        equal(new JSONObject(expect("sqlite.execute", 200, "SELECT * FROM child", new JSONArray())).getString("rows"), "[]");
    }
}
