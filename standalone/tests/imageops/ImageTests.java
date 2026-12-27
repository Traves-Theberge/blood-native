package dev.bloodnative.tour;

import android.app.Activity;
import android.app.Instrumentation;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.net.Uri;
import android.os.Bundle;
import java.io.File;
import java.io.FileOutputStream;
import java.nio.file.Files;
import java.util.Arrays;
import java.util.UUID;
import org.json.JSONArray;

final class Engine {
    void reply(int id, boolean ok, int status, String body) {}
}

public class ImageTests extends Instrumentation {
    File root;

    private File transform(File file, int w, int h, int degrees, Object flip) throws Exception {
        return ImageOps.transform(new JSONArray(Arrays.asList(Uri.fromFile(file).toString(), w,h,degrees,flip)),root);
    }

    private void reject(File file, int w, int h, int degrees, Object flip, int code) throws Exception {
        try { transform(file,w,h,degrees,flip); throw new AssertionError("Accepted invalid input"); }
        catch (ImageOps.Failure error) { if (error.code != code) throw error; }
    }

    private Bitmap crop(File file, int x, int y, int width, int height) throws Exception {
        JSONArray args = new JSONArray(Arrays.asList(Uri.fromFile(file).toString(), x,y,width,height));
        return BitmapFactory.decodeFile(ImageOps.transform(args,root,true).getPath());
    }

    private void rejectCrop(File file, int x, int y, int width, int height, int code) throws Exception {
        try { crop(file,x,y,width,height); throw new AssertionError("Accepted invalid crop"); }
        catch (ImageOps.Failure error) { if (error.code != code) throw error; }
    }

    @Override public void onCreate(Bundle data) { super.onCreate(data); start(); }

    @Override public void onStart() {
        Bundle report = new Bundle();
        try {
            root = getTargetContext().getCacheDir();
            File folder = new File(root,"Picks/" + UUID.randomUUID());
            if (!folder.mkdirs()) throw new AssertionError();
            File source = new File(folder, "input.png");
            Bitmap b = Bitmap.createBitmap(2,1,Bitmap.Config.ARGB_8888);
            b.setPixel(0,0,Color.RED);
            b.setPixel(1,0,Color.BLUE);
            try (FileOutputStream out = new FileOutputStream(source)) { b.compress(Bitmap.CompressFormat.PNG,100,out); }
            File result = transform(source,0,0,90,true);
            Bitmap image = BitmapFactory.decodeFile(result.getPath());
            if (image.getWidth()!=1 || image.getHeight()!=2 || image.getPixel(0,0)!=Color.BLUE ||
                image.getPixel(0,1)!=Color.RED) throw new AssertionError("Wrong output pixels");
            Bitmap right = crop(source,1,0,1,1), bottom = crop(result,0,1,1,1);
            if (right.getWidth()!=1 || bottom.getHeight()!=1 || right.getPixel(0,0)!=Color.BLUE ||
                bottom.getPixel(0,0)!=Color.RED) throw new AssertionError("Wrong crop");
            Bitmap resized = BitmapFactory.decodeFile(transform(result,6,3,0,false).getPath());
            if (resized.getWidth()!=6 || resized.getHeight()!=3) throw new AssertionError("Wrong output size");
            File outside = new File(root,"outside.png");
            Files.copy(source.toPath(), outside.toPath());
            File link = new File(folder,"link.png");
            Files.createSymbolicLink(link.toPath(),outside.toPath());
            rejectCrop(link,0,0,1,1,400);
            rejectCrop(source,0,0,0,1,400);
            rejectCrop(source,1,0,2,1,400);
            rejectCrop(source,0,1,1,1,400);
            rejectCrop(source,-1,0,1,1,400);
            rejectCrop(source,0,0,4096,4096,413);
            reject(link,0,0,0,false,400);
            reject(outside,0,0,0,false,400);
            reject(source,1,0,0,false,400);
            reject(source,0,0,13,false,400);
            reject(source,0,0,0,1,400);
            reject(source,4096,4096,0,true,413);
            Files.write(source.toPath(), new byte[]{0,1,2});
            reject(source,0,0,0,false,422);
            report.putString("summary","Passed Android crop, rotation, flip, resize, bounds, type, corruption and sandbox checks");
            finish(Activity.RESULT_OK,report);
        } catch (Throwable error) {
            report.putString("error",android.util.Log.getStackTraceString(error));
            finish(Activity.RESULT_CANCELED,report);
        }
    }
}
