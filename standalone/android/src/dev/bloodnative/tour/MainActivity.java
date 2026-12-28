package dev.bloodnative.tour;

import android.Manifest;
import android.app.*;
import android.content.*;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.*;
import android.provider.Settings;
import android.view.*;
import android.widget.FrameLayout;
import org.json.*;

public final class MainActivity extends Activity {
    private Engine engine;
    private Renderer renderer;
    private Services services;
    private Database database;
    private DeviceServices devices;
    private Pickers pickers;
    private Audio audio;
    private ImageOps imageOps;
    private Compose compose;
    private Biometrics biometrics;
    private FrameLayout root;
    private int state, links, heart;
    private final CameraView.Permission camera = new CameraView.Permission();
    private boolean stopped;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable beat = new Runnable() {
        int count;
        public void run() {
            if (heart == 0) { count = 0; return; }
            engine.reply(heart,true,200,Integer.toString(++count),true);
            handler.postDelayed(this,800);
        }
    };

    protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        if (Build.VERSION.SDK_INT >= 30) getWindow().setDecorFitsSystemWindows(false);
        else getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE |
            View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
        root = new FrameLayout(this);
        root.setBackgroundColor(0xff000000);
        engine = new Engine();
        services = new Services(this,engine);
        database = new Database(this,engine);
        devices = new DeviceServices(this,engine);
        pickers = new Pickers(this,engine);
        audio = new Audio(this,engine);
        imageOps = new ImageOps(this,engine);
        compose = new Compose(this,engine);
        biometrics = new Biometrics(this,engine);
        renderer = new Renderer(root,engine);
        engine.onChange = renderer::render;
        engine.onCall = (token,name,method,args) -> handler.post(() -> call(token,name,method,args));
        engine.onCancel = token -> {
            services.cancel(token);
            devices.cancel(token);
            pickers.cancel(token);
            audio.cancel(token);
            imageOps.cancel(token);
            biometrics.cancel(token);
            if (token == state) state = 0;
            if (token == links) links = 0;
            camera.cancel(token);
            if (token == heart) {
                heart = 0;
                handler.removeCallbacks(beat);
            }
        };
        root.addOnLayoutChangeListener((v,l,t,r,b,pl,pt,pr,pb) -> engine.update(v));
        root.setOnApplyWindowInsetsListener((v,insets) -> {
            handler.post(() -> engine.update(root));
            return insets;
        });
        setContentView(root);
    }

    @Override public void onConfigurationChanged(android.content.res.Configuration configuration) {
        super.onConfigurationChanged(configuration);
        engine.update(root);
    }

    public void onBackPressed() {
        if (!engine.back()) super.onBackPressed();
    }

    protected void onStart() {
        super.onStart();
        if (stopped && state != 0) engine.reply(state,true,200,"active",true);
        stopped = false;
        audio.foreground(true);
        biometrics.foreground(true);
    }

    protected void onStop() {
        stopped = true;
        audio.foreground(false);
        biometrics.foreground(false);
        if (state != 0) engine.reply(state,true,200,"background",true);
        super.onStop();
    }

    protected void onDestroy() {
        handler.removeCallbacksAndMessages(null);
        services.close();
        database.close();
        devices.close();
        pickers.close();
        audio.close();
        imageOps.close();
        biometrics.close();
        engine.close();
        super.onDestroy();
    }

    protected void onActivityResult(int request,int result,Intent data) {
        super.onActivityResult(request,result,data);
        pickers.onActivityResult(request,result,data);
    }

    private String linkScheme() {
        String name = getPackageName();
        return name.startsWith("dev.bloodnative.plasma.") ? "plasma" + name.substring(name.lastIndexOf('.') + 1) : "bloodtour";
    }

    private void permission(int token) {
        boolean granted = checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED;
        boolean ask = CameraView.Permission.canAsk(granted,
            getSharedPreferences("camera", MODE_PRIVATE).getBoolean("asked", false),
            shouldShowRequestPermissionRationale(Manifest.permission.CAMERA));
        engine.reply(token,true,200,"{\"granted\":"+granted+",\"canAskAgain\":"+ask+"}");
    }

    public void onRequestPermissionsResult(int request,String[] names,int[] results) {
        super.onRequestPermissionsResult(request,names,results);
        devices.onRequestPermissionsResult(request,names,results);
        audio.permissionResult(request,results);
        if (request == 21 && camera.pending) {
            int token = camera.complete();
            if (results.length > 0) getSharedPreferences("camera", MODE_PRIVATE).edit().putBoolean("asked", true).apply();
            if (token != 0) permission(token);
        }
    }

    private void call(int token,String name,String method,JSONArray args) {
        if (!engine.active(token)) return;
        String text = args.optString(0,"");
        try {
            switch(name+"."+method) {
                case "fonts.load": engine.reply(token,true,200,"false"); return;
                case "liquid.load": engine.reply(token,true,200,"{}"); return;
                case "intro.load":
                    String asset = "drip".equals(text) ? "drip" : "intro";
                    engine.reply(token,true,200,"[{\"uri\":\"android.resource://"+getPackageName()+"/raw/"+asset+"\"},false]");
                    return;
                case "linking.url":
                    links = token;
                    Uri url = getIntent().getData();
                    if (url != null && linkScheme().equals(url.getScheme()) && args.optBoolean(0))
                        engine.reply(token,true,200,url.toString(),true);
                    return;
                case "app.state": state = token; return;
                case "heart.beat":
                    heart = token;
                    handler.removeCallbacks(beat);
                    handler.postDelayed(beat,800);
                    return;
                case "ExpoCamera.requestCameraPermissionsAsync":
                    if (!getPackageManager().hasSystemFeature(PackageManager.FEATURE_CAMERA_ANY)) {
                        engine.reply(token,false,503,"No camera"); return;
                    }
                    if (checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
                        if (!camera.begin(token)) {
                            engine.reply(token,false,409,"Camera permission in progress");
                            return;
                        }
                        try {
                            requestPermissions(new String[]{Manifest.permission.CAMERA},21);
                        } catch (RuntimeException error) {
                            camera.complete();
                            engine.reply(token,false,503,"Camera permission unavailable");
                        }
                        return;
                    }
                case "ExpoCamera.getCameraPermissionsAsync": permission(token); return;
                case "cameraSettings.open":
                    startActivity(new Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+getPackageName())));
                    break;
                case "linking.openURL":
                    startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(text)));
                    break;
                case "haptics.play":
                    int effect = HapticFeedbackConstants.KEYBOARD_TAP;
                    if ("heavy".equals(text)) effect = HapticFeedbackConstants.LONG_PRESS;
                    if ("select".equals(text) || "light".equals(text)) effect = HapticFeedbackConstants.CLOCK_TICK;
                    if (Build.VERSION.SDK_INT >= 30) {
                        if ("success".equals(text)) effect = HapticFeedbackConstants.CONFIRM;
                        if ("error".equals(text) || "warning".equals(text)) effect = HapticFeedbackConstants.REJECT;
                    }
                    root.performHapticFeedback(effect);
                    break;
                case "share.text":
                    startActivity(Intent.createChooser(new Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT,text),null));
                    break;
                case "alert.ask":
                    JSONArray choices = args.optJSONArray(2);
                    AlertDialog.Builder builder = new AlertDialog.Builder(this).setTitle(text).setMessage(args.optString(1));
                    int[] buttons = {DialogInterface.BUTTON_POSITIVE,DialogInterface.BUTTON_NEGATIVE,DialogInterface.BUTTON_NEUTRAL};
                    AlertDialog dialog = builder.create();
                    for (int i=0;i<Math.min(3,choices.length());i++) {
                        final int index = i;
                        String label = choices.optJSONArray(i).optString(0);
                        dialog.setButton(buttons[i],label,(d,which)->engine.reply(token,true,index,label));
                    }
                    dialog.setOnCancelListener(d->engine.reply(token,false,0,""));
                    dialog.show();
                    return;
                case "blood-native:screen-reader.announce": root.announceForAccessibility(text); break;
                default:
                    if (compose.call(token,name,method,args)) return;
                    if (imageOps.call(token,name,method,args)) return;
                    if (audio.call(token,name,method,args)) return;
                    if (biometrics.call(token,name,method,args)) return;
                    if (devices.call(token,name,method,args) || pickers.call(token,name,method,args)) return;
                    if (database.call(token,name,method,args)) return;
                    if (!services.call(token,name,method,args)) engine.reply(token,false,404,"");
                    return;
            }
            engine.reply(token,true,200,"");
        } catch (ActivityNotFoundException | SecurityException e) {
            engine.reply(token,false,500,e.toString());
        }
    }
}
