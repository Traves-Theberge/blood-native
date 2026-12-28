package dev.bloodnative.tour;

import android.app.Activity;
import android.app.Instrumentation;
import android.content.Context;
import android.graphics.RectF;
import android.media.MediaPlayer;
import android.os.Bundle;
import android.text.InputType;
import android.text.method.PasswordTransformationMethod;
import android.view.*;
import android.widget.*;
import java.util.*;
import java.util.function.Consumer;
import org.json.JSONArray;
import dev.bloodnative.tour.Engine.Node;

final class Engine {
    static final class Node {
        final int id;
        final String kind;
        final Map<String,Object> props = new HashMap<>();
        final List<Node> children = new ArrayList<>();
        Node(int id, String kind) { this.id=id; this.kind=kind; }
    }
    interface Command { void command(int id, String method, JSONArray args); }
    interface Measure { RectF measure(int id); }
    Measure onMeasure;
    Command onCommand;
    List<Node> roots = new ArrayList<>();
    int drags;
    boolean back() { return false; }
    void step(String event, int id, Map<String,Object> args) {
        if ("topScrollBeginDrag".equals(event)) drags++;
    }
}

final class BloodLayout {
    static long create() { return 1; }
    static void free(long root) {}
    static void add(long parent,long child) {}
    static void style(long node,String key,String value) {}
    static boolean failLayout;
    static boolean layout(long root,float width,float height) { return !failLayout; }
    static float[] frame(long node) { return new float[]{0,0,100,100,0,0,0,0}; }
    static void measure(long node,View view) {}
}

final class CameraView extends View {
    Runnable failure;
    Consumer<String> onCode;
    void configure(String facing,boolean enabled) {}
    CameraView(Context context) { super(context); }
}

final class LiquidView extends View {
    LiquidView(Context context) { super(context); }
}

public final class RenderTests extends Instrumentation {
    @Override public void onCreate(Bundle args) { super.onCreate(args); start(); }

    @Override public void onStart() {
        Bundle result = new Bundle();
        runOnMainSync(() -> {
            try { check(); }
            catch (Throwable error) { result.putString("error",android.util.Log.getStackTraceString(error)); }
        });
        finish(result.containsKey("error") ? Activity.RESULT_CANCELED : Activity.RESULT_OK,result);
    }

    private void require(boolean condition,String label) {
        if (!condition) throw new AssertionError(label);
    }

    private static class Player extends MediaPlayer {
        int operations;
        public void start() { operations++; }
        public void pause() { operations++; }
        public boolean isPlaying() { operations++; return true; }
        public void setLooping(boolean looping) { operations++; }
    }

    private void check() throws Exception {
        FrameLayout root = new FrameLayout(getTargetContext());
        Engine engine = new Engine();
        Renderer renderer = new Renderer(root,engine);
        Node screen = new Node(1,"View"), header = new Node(2,"RNSScreenStackHeaderConfig");
        Node first = new Node(3,"View"), second = new Node(4,"View"), field = new Node(5,"AndroidTextInput");
        engine.roots.add(screen);
        Collections.addAll(screen.children,header,first,second,field);
        field.props.put("secureTextEntry",true);
        renderer.render();
        FrameLayout box = (FrameLayout)root.getChildAt(0);
        View a = box.getChildAt(0), b = box.getChildAt(1);
        EditText text = (EditText)box.getChildAt(2);
        require(text.getTransformationMethod() instanceof PasswordTransformationMethod,"password mask");
        require((text.getInputType() & InputType.TYPE_MASK_VARIATION)==InputType.TYPE_TEXT_VARIATION_PASSWORD,"password keyboard");
        require(box.getChildAt(3)==box.getTag(),"header on top");
        field.props.remove("secureTextEntry");
        header.props.put("hidden",true);
        screen.children.add(1,new Node(6,"View"));
        renderer.render();
        require(!(text.getTransformationMethod() instanceof PasswordTransformationMethod),"clear password mask");
        require(box.getChildCount()==4 && box.getTag()==null,"hidden header");
        require(box.getChildAt(1)==a && box.getChildAt(2)==b,"background before retained cards");
        header.props.remove("hidden");
        Collections.swap(screen.children,2,3);
        renderer.render();
        require(box.getChildAt(1)==b && box.getChildAt(2)==a,"reorder retained cards");
        require(box.getChildAt(4)==box.getTag() && box.getTag()!=null,"restore header");
        text.setPadding(7,8,9,10);
        BloodLayout.failLayout = true;
        renderer.render();
        require(text.getPaddingLeft()==7 && text.getPaddingTop()==8 && text.getPaddingRight()==9 && text.getPaddingBottom()==10,"keep padding on failed layout");
        BloodLayout.failLayout = false;
        renderer.render();
        require(text.getPaddingLeft()==0,"restore placement after layout succeeds");
        require(text.requestFocus(),"focus retained field");
        screen.children.remove(first);
        screen.children.remove(second);
        screen.children.remove(1);
        renderer.render();
        require(box.getChildAt(0)==text && text.hasFocus(),"keep focus after removing earlier siblings");
        for (boolean horizontal:new boolean[]{false,true}) {
            engine.roots.clear();
            Node scroll = new Node(8,horizontal?"AndroidHorizontalScrollView":"ScrollView");
            scroll.children.add(new Node(9,"View"));
            engine.roots.add(scroll);
            renderer.render();
            FrameLayout view = (FrameLayout)root.getChildAt(0);
            int spec = View.MeasureSpec.makeMeasureSpec(200,View.MeasureSpec.EXACTLY);
            view.measure(spec,spec);
            view.layout(0,0,200,200);
            view.getChildAt(0).layout(0,0,900,900);
            engine.drags = 0;
            view.scrollTo(60,60);
            require(engine.drags==0,"programmatic scroll");
            for (int count=1;count<=2;count++) {
                long start=android.os.SystemClock.uptimeMillis();
                int i=0;
                for (int action:new int[]{MotionEvent.ACTION_DOWN,MotionEvent.ACTION_MOVE,MotionEvent.ACTION_MOVE,MotionEvent.ACTION_MOVE,MotionEvent.ACTION_UP}) {
                    float pos=185-i*40;
                    MotionEvent e=MotionEvent.obtain(start,start+i*18,action,horizontal?pos:80,horizontal?80:pos,0);
                    view.dispatchTouchEvent(e);
                    e.recycle();
                    i++;
                }
                require(engine.drags==count,"one event per drag");
            }
        }
        engine.roots.clear();
        engine.roots.add(new Node(10,"ExpoVideo"));
        renderer.render();
        View film = root.getChildAt(0);
        Player player = new Player();
        film.getClass().getDeclaredField("player").set(film,player);
        engine.onCommand.command(10,"player.play",new JSONArray());
        engine.onCommand.command(10,"player.pause",new JSONArray());
        engine.onCommand.command(10,"player.loop",new JSONArray().put(true));
        require(player.operations==0,"player preparing");
        film.getClass().getDeclaredField("prepared").setBoolean(film,true);
        engine.onCommand.command(10,"player.play",new JSONArray());
        require(player.operations==1,"player prepared");
        engine.roots.clear();
        renderer.render();
    }
}
