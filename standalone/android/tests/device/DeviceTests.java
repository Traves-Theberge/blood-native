package dev.bloodnative.tour;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.Context;
import android.hardware.Sensor;
import android.hardware.SensorManager;
import android.os.Bundle;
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

public final class DeviceTests extends Instrumentation {
    private static final class TestContext extends Activity {
        TestContext(Context context) { attachBaseContext(context); }
    }
    private DeviceServices services;
    private int token;
    private final Engine engine = new Engine();

    @Override public void onCreate(Bundle data) { super.onCreate(data); start(); }

    @Override public void onStart() {
        Bundle result = new Bundle();
        int code = Activity.RESULT_CANCELED;
        try {
            runOnMainSync(() -> services = new DeviceServices(new TestContext(getTargetContext()), engine));
            runTests();
            result.putString("summary", "Passed " + token + " device checks");
            code = Activity.RESULT_OK;
        } catch (Throwable failure) {
            result.putString("error", android.util.Log.getStackTraceString(failure));
        } finally {
            if (services != null) runOnMainSync(services::close);
            finish(code, result);
        }
    }

    private String expect(String name, int code, Object... args) throws Exception {
        String[] path = name.split("\\.");
        int id = ++token;
        runOnMainSync(() -> {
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
