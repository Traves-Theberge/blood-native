package dev.bloodnative.tour;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.Context;
import android.hardware.Sensor;
import android.hardware.SensorManager;
import android.os.Bundle;
import android.os.CancellationSignal;
import android.hardware.biometrics.BiometricPrompt;
import java.util.function.Consumer;
import static dev.bloodnative.tour.Biometrics.Result;
import java.util.Arrays;
import java.io.File;
import java.io.IOException;
import java.nio.file.Files;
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

public final class DeviceTests extends Instrumentation {
    private static final class TestContext extends Activity {
        TestContext(Context context) { attachBaseContext(context); }
    }
    private static final class SilentHardware extends Audio.Hardware {
        boolean granted;
        boolean fail;
        Runnable completed;
        File output;
        byte value;
        @Override boolean granted(Activity activity) { return granted; }
        @Override void record(Activity activity, File draft, Runnable failed) throws IOException {
            output = draft;
            Files.write(draft.toPath(), new byte[]{++value});
        }
        @Override void finish() {
            if (fail) throw new IllegalStateException();
        }
        @Override void play(File input, Runnable done) throws IOException {
            if (Files.readAllBytes(input.toPath())[0] != 1) throw new AssertionError("Prior clip lost");
            completed = done;
        }
    }
    private final SilentHardware silent = new SilentHardware();
    private Audio audio;
    private static final class FakePrompt implements Biometrics.Hardware {
        Result availability = Result.OK;
        Result result;
        CancellationSignal signal;
        Consumer<Result> done;
        @Override public Result status() { return availability; }
        @Override public void authenticate(String title, CancellationSignal signal, Consumer<Result> done) {
            if (!title.equals("Unlock")) throw new AssertionError("Unexpected prompt title");
            this.signal = signal;
            this.done = done;
            signal.setOnCancelListener(() -> done.accept(Result.CANCELLED));
            if (result != null) done.accept(result);
        }
    }
    private final FakePrompt fake = new FakePrompt();
    private Biometrics biometrics;
    private DeviceServices services;
    private int token;
    private final Engine engine = new Engine();

    @Override public void onCreate(Bundle data) { super.onCreate(data); start(); }

    @Override public void onStart() {
        Bundle result = new Bundle();
        int code = Activity.RESULT_CANCELED;
        try {
            runOnMainSync(() -> services = new DeviceServices(new TestContext(getTargetContext()), engine));
            runOnMainSync(() -> audio = new Audio(new TestContext(getTargetContext()), engine, silent));
            biometrics = new Biometrics(fake, engine);
            biometricTests();
            audioTests();
            runTests();
            result.putString("summary", "Passed " + token + " device checks");
            code = Activity.RESULT_OK;
        } catch (Throwable failure) {
            result.putString("error", android.util.Log.getStackTraceString(failure));
        } finally {
            if (biometrics != null) runOnMainSync(biometrics::close);
            if (audio != null) runOnMainSync(audio::close);
            if (services != null) runOnMainSync(services::close);
            finish(code, result);
        }
    }

    private String expect(String name, int code, Object... args) throws Exception {
        String[] path = name.split("\\.");
        int id = ++token;
        runOnMainSync(() -> {
            if (biometrics.call(id, path[0], path[1], new JSONArray(Arrays.asList(args)))) return;
            if (audio.call(id, path[0], path[1], new JSONArray(Arrays.asList(args)))) return;
            if (!services.call(id, path[0], path[1], new JSONArray(Arrays.asList(args)))) engine.reply(id, false, 404, "");
        });
        Integer answer = engine.replies.poll(6, TimeUnit.SECONDS);
        if (answer == null || answer != id || engine.status != code || engine.ok != (code == 200))
            throw new AssertionError(name + " #" + id + " expected " + code + ", received " + answer + " status " + engine.status);
        return engine.value;
    }

    private void sample(int sensor, String name, String... keys) throws Exception {
        SensorManager manager = getTargetContext().getSystemService(SensorManager.class);
        boolean available = manager.getDefaultSensor(sensor) != null;
        String result = expect("sensors." + name, available ? 200 : 503);
        if (available) {
            JSONObject data = new JSONObject(result);
            for (String key : keys)
                if (!Double.isFinite(data.getDouble(key))) throw new AssertionError(name + " has an invalid " + key);
        }
    }

    private void status(boolean recording, boolean playing, boolean hasClip) throws Exception {
        JSONObject state = new JSONObject(expect("audio.status", 200));
        if (state.getBoolean("recording") != recording || state.getBoolean("playing") != playing ||
            state.getBoolean("hasClip") != hasClip) throw new AssertionError("Unexpected audio state " + state);
    }

    private void verifyResult(String body, String field, Result expected) throws Exception {
        JSONObject data = new JSONObject(body);
        if (data.getBoolean(field) != (expected == Result.OK) || !data.getString("reason").equals(expected.reason))
            throw new AssertionError("Unexpected biometric response " + body);
    }

    private void biometricTests() throws Exception {
        String auth = "biometrics.authenticate";
        expect("biometrics.status", 400, "Unlock");
        expect(auth, 400);
        expect(auth, 400, 1);
        expect(auth, 400, "  ");
        expect(auth, 400, "Unlock", "Extra");
        expect(auth, 409, "Unlock");
        runOnMainSync(() -> biometrics.foreground(true));
        for (Result state : Arrays.asList(Result.UNAVAILABLE, Result.NOT_ENROLLED, Result.OK)) {
            fake.availability = state;
            verifyResult(expect("biometrics.status", 200), "available", state);
            if (state != Result.OK) verifyResult(expect(auth, 200, "Unlock"), "authenticated", state);
        }
        if (fake.signal != null) throw new AssertionError("Unwanted prompt");
        for (Result state : Result.values()) {
            fake.result = state;
            verifyResult(expect(auth, 200, "Unlock"), "authenticated", state);
        }
        if (Biometrics.error(BiometricPrompt.BIOMETRIC_ERROR_LOCKOUT) != Result.LOCKED ||
            Biometrics.error(BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED) != Result.CANCELLED ||
            Biometrics.error(BiometricPrompt.BIOMETRIC_ERROR_TIMEOUT) != Result.FAILED ||
            Biometrics.error(BiometricPrompt.BIOMETRIC_ERROR_HW_UNAVAILABLE) != Result.UNAVAILABLE ||
            Biometrics.error(BiometricPrompt.BIOMETRIC_ERROR_NO_BIOMETRICS) != Result.NOT_ENROLLED)
            throw new AssertionError("Incorrect biometric error mapping");
        fake.result = null;
        JSONArray args = new JSONArray().put("Unlock");
        int first = ++token;
        runOnMainSync(() -> biometrics.call(first, "biometrics", "authenticate", args));
        expect(auth, 409, "Unlock");
        Consumer<Result> late = fake.done;
        runOnMainSync(() -> biometrics.cancel(first));
        if (!fake.signal.isCanceled() || !engine.replies.isEmpty()) throw new AssertionError("Cancelled prompt replied");
        int second = ++token;
        runOnMainSync(() -> {
            biometrics.call(second, "biometrics", "authenticate", args);
            late.accept(Result.OK);
            biometrics.foreground(false);
            fake.done.accept(Result.OK);
        });
        if (!Integer.valueOf(second).equals(engine.replies.poll()) || !fake.signal.isCanceled() ||
            !engine.replies.isEmpty()) throw new AssertionError("Stale authentication reply");
        verifyResult(engine.value, "authenticated", Result.CANCELLED);
        int third = ++token;
        runOnMainSync(() -> {
            biometrics.foreground(true);
            biometrics.call(third, "biometrics", "authenticate", args);
            biometrics.close();
            fake.done.accept(Result.OK);
        });
        if (!fake.signal.isCanceled() || !engine.replies.isEmpty()) throw new AssertionError("Closed prompt replied");
    }

    private void audioTests() throws Exception {
        expect("audio.clear", 200);
        expect("audio.record", 409);
        expect("audio.requestPermission", 409);
        runOnMainSync(() -> audio.foreground(true));
        for (String name : Arrays.asList("record","finish","play","stop","clear","status","permission","requestPermission"))
            expect("audio." + name, 400, 1);
        if (!new JSONObject(expect("audio.permission", 200)).getBoolean("canAskAgain")) throw new AssertionError();
        expect("audio.record", 403);
        expect("audio.play", 404);
        expect("audio.finish", 409);
        silent.granted = true;
        if (!new JSONObject(expect("audio.requestPermission", 200)).getBoolean("granted")) throw new AssertionError();
        expect("audio.record", 200);
        status(true, false, false);
        expect("audio.record", 409);
        expect("audio.play", 409);
        expect("audio.finish", 200);
        status(false, false, true);
        expect("audio.record", 200);
        silent.fail = true;
        expect("audio.finish", 503);
        silent.fail = false;
        status(false, false, true);
        expect("audio.record", 200);
        runOnMainSync(() -> audio.foreground(false));
        if (silent.output.exists()) throw new AssertionError("Unfinished recording retained");
        status(false, false, true);
        runOnMainSync(() -> audio.foreground(true));
        expect("audio.play", 200);
        expect("audio.record", 409);
        status(false, true, true);
        runOnMainSync(silent.completed);
        status(false, false, true);
        expect("audio.play", 200);
        expect("audio.stop", 200);
        expect("audio.stop", 200);
        expect("audio.clear", 200);
        status(false, false, false);
        expect("audio.play", 404);
    }

    private void runTests() throws Exception {
        JSONObject location = new JSONObject(expect("location.permission", 200));
        JSONObject notifications = new JSONObject(expect("notifications.permission", 200));
        for (JSONObject permission : Arrays.asList(location, notifications)) {
            if (permission.getBoolean("granted") != permission.getString("status").equals("granted") ||
                permission.getBoolean("canAskAgain") && permission.getBoolean("granted")) throw new AssertionError("Bad permission status");
        }
        if (!location.getBoolean("granted")) expect("location.current", 403);
        if (!notifications.getBoolean("granted")) expect("notifications.schedule", 403, "id", "title", "body", 10);
        for (Object seconds : Arrays.asList(-1, 0, 1.5, true, "3", 31536001))
            expect("notifications.schedule", 400, "id", "title", "body", seconds);
        expect("notifications.schedule", 400, "", "title", "body", 1);
        expect("notifications.schedule", 400, new String(new char[129]).replace('\0', 'a'), "title", "body", 1);
        expect("notifications.cancel", 400, "");
        expect("notifications.cancel", 200, "missing");
        expect("notifications.cancelAll", 200);
        if (!expect("notifications.list", 200).equals("[]")) throw new AssertionError("Unexpected reminder");
        expect("sensors.unknown", 404);
        sample(Sensor.TYPE_GYROSCOPE, "gyroscope", "x", "y", "z");
        sample(Sensor.TYPE_MAGNETIC_FIELD, "magnetometer", "x", "y", "z");
        sample(Sensor.TYPE_ROTATION_VECTOR, "motion", "roll", "pitch", "yaw");
        sample(Sensor.TYPE_PRESSURE, "barometer", "pressure");
        sample(Sensor.TYPE_LIGHT, "light", "illuminance");
        if (getTargetContext().getSystemService(SensorManager.class).getDefaultSensor(Sensor.TYPE_GYROSCOPE) != null) {
            int id = ++token;
            runOnMainSync(() -> {
                services.call(id, "sensors", "gyroscope", new JSONArray());
                services.cancel(id);
            });
            if (engine.replies.poll(3500, TimeUnit.MILLISECONDS) != null) throw new AssertionError("Late sensor response");
        }
    }
}
