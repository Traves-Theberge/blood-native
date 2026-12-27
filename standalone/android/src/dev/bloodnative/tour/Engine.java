package dev.bloodnative.tour;

import android.animation.ValueAnimator;
import android.content.res.Configuration;
import android.graphics.Insets;
import android.graphics.RectF;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.view.Choreographer;
import android.view.View;
import android.view.WindowInsets;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TimeZone;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;
import org.json.JSONTokener;

final class Engine implements AutoCloseable, Choreographer.FrameCallback {
    static { System.loadLibrary("bloodnative"); }

    private native long open(ByteBuffer out);
    private native long step(long lo, long hi, ByteBuffer input, int length, ByteBuffer output);
    private native long rest(long lo, long hi, ByteBuffer output);
    private native long close(long lo, long hi);
    private native String trap();

    static final class Node {
        final int id;
        final String kind;
        final Map<String, Object> props = new HashMap<>();
        final List<Node> children = new ArrayList<>();
        private final Map<String, Integer> events;

        Node(int id, String kind, boolean foreign) {
            this.id = id;
            this.kind = kind;
            events = foreign ? new HashMap<>() : null;
        }
    }

    interface Call { void call(int token, String module, String method, JSONArray args); }
    interface Cancel { void cancel(int token); }
    interface Command { void command(int id, String method, JSONArray args); }
    interface Measure { RectF measure(int id); }

    Runnable onChange = () -> {};
    Call onCall = (token, module, method, args) -> reply(token, false, 404, "");
    Cancel onCancel = token -> {};
    Command onCommand = (id, method, args) -> {};
    Measure onMeasure = id -> null;
    List<Node> roots = Collections.emptyList();
    float animationMs;
    int animationFlags;

    private static final class Listener {
        final int name;
        final List<String[]> fields = new ArrayList<>();

        Listener(int name, String paths) {
            this.name = name;
            if (!paths.isEmpty()) {
                for (String path : paths.split(" ")) fields.add(path.split("\\."));
            }
        }
    }

    private final Map<Integer, String> names = new HashMap<>();
    private final Map<Integer, Node> nodes = new HashMap<>();
    private final Map<String, Listener> listeners = new HashMap<>();
    private final Set<Integer> calls = new HashSet<>();
    private final Map<Integer, Runnable> timers = new HashMap<>();
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Choreographer clock = Choreographer.getInstance();
    private static final int HEADER = 12;
    private ByteBuffer input = buffer(4096);
    private ByteBuffer output = buffer(131072);
    private final long lo, hi;
    private boolean closed, running, scheduled, canGoBack;
    private int[] environment;
    private long lastFrame;

    Engine() {
        check(open(output));
        lo = output.getInt() & 0xffffffffL;
        hi = output.getInt() & 0xffffffffL;
        input.position(HEADER);
    }

    @Override public void close() {
        if (closed) return;
        closed = true;
        clock.removeFrameCallback(this);
        handler.removeCallbacksAndMessages(null);
        timers.clear();
        for (int token : calls) onCancel.cancel(token);
        calls.clear();
        nodes.clear();
        roots = Collections.emptyList();
        check(close(lo, hi));
    }

    private void check(long result) {
        if (result == 0) throw new IllegalStateException("Blood trapped: " + trap());
    }

    private static ByteBuffer buffer(int bytes) {
        return ByteBuffer.allocateDirect(bytes).order(ByteOrder.LITTLE_ENDIAN);
    }

    private void reserve(int bytes) {
        if (input.remaining() >= bytes) return;
        ByteBuffer expanded = buffer(Math.max(input.capacity() * 2, input.position() + bytes));
        input.flip();
        expanded.put(input);
        input = expanded;
    }

    private void write(int... words) {
        reserve(words.length * 4);
        for (int word : words) input.putInt(word);
    }

    private void writeString(String value) {
        byte[] bytes = value.getBytes(StandardCharsets.UTF_8);
        reserve(bytes.length + 7);
        input.putInt(bytes.length).put(bytes);
        while ((input.position() & 3) != 0) input.put((byte) 0);
    }

    private static int bits(float value) { return Float.floatToRawIntBits(value); }

    @SuppressWarnings("deprecation")
    void update(View root) {
        if (closed || root.getWidth() == 0 || root.getHeight() == 0) return;
        Configuration config = root.getResources().getConfiguration();
        float scale = root.getResources().getDisplayMetrics().density;
        int top = 0, right = 0, bottom = 0, left = 0, ime = 0;
        WindowInsets insets = root.getRootWindowInsets();
        if (insets != null && Build.VERSION.SDK_INT >= 30) {
            Insets safe = insets.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
            top = safe.top;
            right = safe.right;
            bottom = safe.bottom;
            left = safe.left;
            ime = insets.getInsets(WindowInsets.Type.ime()).bottom;
        } else if (insets != null) {
            top = insets.getSystemWindowInsetTop();
            right = insets.getSystemWindowInsetRight();
            left = insets.getSystemWindowInsetLeft();
            bottom = insets.getStableInsetBottom();
            if (insets.getSystemWindowInsetBottom() > bottom) ime = insets.getSystemWindowInsetBottom();
        }
        int[] values = {
            1, bits(root.getWidth() / scale), bits(root.getHeight() / scale), bits(scale), bits(config.fontScale),
            (config.uiMode & Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES ? 1 : 0,
            bits(top / scale), bits(right / scale), bits(bottom / scale), bits(left / scale), bits(ime / scale),
            ValueAnimator.areAnimatorsEnabled() ? 0 : 1, Build.VERSION.SDK_INT,
            root.getLayoutDirection() == View.LAYOUT_DIRECTION_RTL ? 1 : 0
        };
        if (Arrays.equals(values, environment)) return;
        write(environment == null ? 1 : 2);
        environment = values;
        write(values);
        flush();
    }

    boolean back() {
        if (closed || !canGoBack) return false;
        write(9);
        flush();
        return true;
    }

    private static Object field(Object value, String[] path) {
        for (String key : path) {
            if (value instanceof Map) value = ((Map<?, ?>) value).get(key);
            else if (value instanceof JSONObject) value = ((JSONObject) value).opt(key);
            else if (value instanceof List || value instanceof JSONArray) {
                List<?> list = value instanceof List ? (List<?>) value : null;
                int size = list == null ? ((JSONArray) value).length() : list.size();
                if ("length".equals(key)) value = size;
                else {
                    int index = Integer.parseInt(key);
                    if (index < 0 || index >= size) return null;
                    value = list == null ? ((JSONArray) value).opt(index) : list.get(index);
                }
            } else return null;
        }
        return value;
    }

    void step(String event, int id, Map<String, ?> payload) {
        Node node = nodes.get(id);
        if (closed || node == null) return;
        if (node.events != null) {
            Integer name = node.events.get(event);
            if (name != null) {
                write(11, name, id);
                writeString(new JSONObject(payload).toString());
            }
            if (!event.startsWith("topTouch")) { flush(); return; }
        }
        Listener listener = listeners.get(event);
        if (listener != null) {
            write(3, listener.name, id, listener.fields.size());
            for (String[] path : listener.fields) {
                Object value = field(payload, path);
                if (value instanceof Boolean) write(1, bits((Boolean) value ? 1 : 0));
                else if (value instanceof Number) write(1, bits(((Number) value).floatValue()));
                else if (value instanceof String) {
                    write(2);
                    writeString((String) value);
                } else write(0);
            }
        }
        flush();
    }

    boolean active(int token) { return !closed && (token == 0 || calls.contains(token)); }

    void reply(int token, boolean ok, int status, String body) {
        reply(token, ok, status, body, false);
    }

    void reply(int token, boolean ok, int status, String body, boolean more) {
        if (Looper.myLooper() != handler.getLooper()) {
            handler.post(() -> reply(token, ok, status, body, more));
            return;
        }
        if (closed || !calls.contains(token)) return;
        if (!more) calls.remove(token);
        write(7, token, ok ? 1 : 0, status);
        writeString(body == null ? "" : body);
        flush();
    }

    private void flush() {
        if (running || closed) return;
        running = true;
        try {
            while (!closed && input.position() > HEADER) {
                long now = System.currentTimeMillis();
                input.putLong(0, now);
                input.putInt(8, TimeZone.getDefault().getOffset(now) / 60000);
                output.clear();
                long result = step(lo, hi, input, input.position(), output);
                input.position(HEADER);
                check(result);
                int size = Math.toIntExact(result & ~3L);
                if (size > output.capacity()) {
                    output = buffer(size);
                    check(rest(lo, hi, output));
                }
                output.limit(size);
                run();
            }
        } finally {
            running = false;
        }
    }

    private void clearTimer(int token) {
        Runnable action = timers.remove(token);
        if (action != null) handler.removeCallbacks(action);
    }

    private void schedule(int token, float ms) {
        clearTimer(token);
        Runnable action = () -> {
            timers.remove(token);
            write(4, token);
            flush();
        };
        timers.put(token, action);
        handler.postDelayed(action, Math.max(0, Math.round(ms)));
    }

    private void frame() {
        if (scheduled) return;
        scheduled = true;
        long now = System.nanoTime();
        if (now - lastFrame > 64000000L) lastFrame = now;
        clock.postFrameCallback(this);
    }

    @Override public void doFrame(long timestamp) {
        scheduled = false;
        if (closed) return;
        float elapsed = Math.max(0, Math.min(64, (timestamp - lastFrame) / 1000000f));
        lastFrame = timestamp;
        write(5, bits(elapsed));
        flush();
    }

    private String string() {
        int length = output.getInt();
        if (length < 0 || length > output.remaining()) throw new IllegalStateException("Invalid Blood string");
        byte[] bytes = new byte[length];
        output.get(bytes);
        output.position((output.position() + 3) & ~3);
        return new String(bytes, StandardCharsets.UTF_8);
    }

    private String name() { return names.get(output.getInt()); }

    private Object json() {
        String text = string();
        try { return new JSONTokener(text).nextValue(); }
        catch (JSONException ex) { return text; }
    }

    private JSONArray arguments() {
        Object value = json();
        return value instanceof JSONArray ? (JSONArray) value : new JSONArray();
    }

    private Object value(int type) {
        switch (type) {
            case 0: return null;
            case 1: return output.getFloat();
            case 2: return true;
            case 3: return false;
            case 4: case 14: case 20: case 21: return string();
            case 5: case 18: return output.getInt();
            case 6: return json();
            case 7: return name();
            case 8: return output.getFloat() + "%";
            case 9: return "auto";
            case 10: return new float[]{output.getFloat(), output.getFloat(), output.getFloat(), output.getFloat()};
            case 11: {
                Map<String, Object> shadow = new HashMap<>();
                shadow.put("offsetY", output.getFloat());
                shadow.put("blurRadius", output.getFloat());
                shadow.put("color", output.getInt());
                return shadow;
            }
            case 12: {
                Map<String, Object> gradient = new HashMap<>();
                gradient.put("from", output.getInt());
                gradient.put("to", output.getInt());
                gradient.put("angle", output.getFloat());
                return gradient;
            }
            case 13: {
                List<String> keys = new ArrayList<>();
                for (int i = output.getInt(); i > 0; i--) keys.add(name());
                return keys;
            }
            case 15: return Collections.singletonList(output.getInt());
            case 16: return 0;
            case 17: return "currentColor";
            default: throw new IllegalStateException("Unknown Blood value " + type);
        }
    }

    private void props(Node node) {
        for (int i = output.getInt(); i > 0; i--) {
            int head = output.getInt();
            int id = head & 65535;
            String key = names.get(id);
            Object item = value(head >>> 16);
            if (item == null || item == JSONObject.NULL) node.props.remove(key);
            else node.props.put(key, item);
            if (node.events != null && key.startsWith("on")) {
                String type = "top" + key.substring(2);
                if (Boolean.TRUE.equals(item)) node.events.put(type, id);
                else node.events.remove(type);
            }
        }
    }

    private Node readNode() {
        int id = output.getInt();
        Node node = nodes.get(id);
        if (node == null) throw new IllegalStateException("Unknown Blood node " + id);
        return node;
    }

    private void children(Node node) {
        node.children.clear();
        for (int i = output.getInt(); i > 0; i--) node.children.add(readNode());
    }

    private void run() {
        while (output.hasRemaining()) {
            int op = output.getInt() & 255;
            switch (op) {
                case 1: {
                    int id = output.getInt();
                    for (String name : string().split("\n", -1)) names.put(id++, name);
                    break;
                }
                case 2: case 19: {
                    Node node = new Node(output.getInt(), name(), op == 19);
                    props(node);
                    children(node);
                    nodes.put(node.id, node);
                    break;
                }
                case 3: case 4: case 5: {
                    Node node = readNode();
                    if (op != 4) props(node);
                    if (op != 3) children(node);
                    break;
                }
                case 6:
                    roots = Collections.singletonList(readNode());
                    onChange.run();
                    animationMs = 0;
                    animationFlags = 0;
                    break;
                case 7: nodes.remove(output.getInt()); break;
                case 8: {
                    int name = output.getInt();
                    listeners.put(names.get(name), new Listener(name, string()));
                    break;
                }
                case 9: case 20: {
                    int id = output.getInt();
                    String method = op == 9 ? name() : string();
                    onCommand.command(id, method, arguments());
                    break;
                }
                case 10: schedule(output.getInt(), output.getFloat()); break;
                case 11: clearTimer(output.getInt()); break;
                case 12: frame(); break;
                case 13:
                    animationMs = output.getFloat();
                    animationFlags = output.getInt();
                    break;
                case 14: case 23: {
                    int token = output.getInt();
                    if (token != 0) calls.add(token);
                    onCall.call(token, string(), string(), arguments());
                    break;
                }
                case 15: {
                    int token = output.getInt();
                    calls.remove(token);
                    onCancel.cancel(token);
                    break;
                }
                case 16: {
                    int id = output.getInt();
                    RectF bounds = onMeasure.measure(id);
                    if (bounds != null) write(6, id, bits(bounds.left), bits(bounds.top), bits(bounds.width()), bits(bounds.height()));
                    break;
                }
                case 17: canGoBack = output.getInt() != 0; break;
                default: throw new IllegalStateException("Unknown Blood operation " + op);
            }
        }
    }
}
