package com.funkeyreborn.android;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.DialogInterface;
import android.net.Uri;
import android.os.Bundle;
import android.util.Base64;
import android.view.View;
import android.view.WindowManager;
import android.webkit.JavascriptInterface;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.util.HashMap;
import java.util.Locale;

/**
 * The game runs in Ruffle inside a WebView. Every file comes from the APK (assets, names in lower case);
 * what the game writes (profiles, pictures) goes to the app's own folder and is read before the APK. No network.
 */
public class MainActivity extends Activity {
    private static final String HOST = "funkey.local";
    private WebView web;
    private File saves;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        saves = new File(getFilesDir(), "save");
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        web = new WebView(this);
        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setMediaPlaybackRequiresUserGesture(false);
        s.setAllowFileAccess(false);
        s.setAllowContentAccess(false);
        web.setBackgroundColor(0xFF000000);
        web.setWebChromeClient(new WebChromeClient());
        web.setWebViewClient(new WebViewClient() {
            @Override
            public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
                return serve(r.getUrl());
            }

            // API 24 signature (android.jar here is 23): overrides it on the phone
            public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
                return !HOST.equals(r.getUrl().getHost());
            }
        });
        web.addJavascriptInterface(new Bridge(), "Android");
        setContentView(web);
        web.loadUrl("https://" + HOST + "/index.html");
    }

    private static String mime(String p) {
        String e = p.substring(p.lastIndexOf('.') + 1);
        if (e.equals("html")) return "text/html";
        if (e.equals("js") || e.equals("mjs")) return "application/javascript";
        if (e.equals("json")) return "application/json";
        if (e.equals("wasm")) return "application/wasm";
        if (e.equals("swf")) return "application/x-shockwave-flash";
        if (e.equals("png")) return "image/png";
        if (e.equals("jpg") || e.equals("jpeg")) return "image/jpeg";
        if (e.equals("mp3")) return "audio/mpeg";
        if (e.equals("xml")) return "text/xml";
        if (e.equals("txt")) return "text/plain";
        return "application/octet-stream";
    }

    private static WebResourceResponse missing() {
        return new WebResourceResponse("text/plain", "utf-8", 404, "Not Found", new HashMap<String, String>(), new ByteArrayInputStream(new byte[0]));
    }

    /** "a\B/c.SWF" -> "a/b/c.swf"; null for anything that could leave the folder */
    private static String clean(String rel) {
        String r = rel.replace('\\', '/').toLowerCase(Locale.ROOT);
        StringBuilder out = new StringBuilder();
        for (String part : r.split("/")) {
            if (part.length() == 0 || part.equals(".")) continue;
            if (part.equals("..")) return null;
            if (out.length() > 0) out.append('/');
            out.append(part);
        }
        return out.length() == 0 ? null : out.toString();
    }

    private InputStream asset(String path) {
        try {
            return getAssets().open(path);
        } catch (IOException e) {
            return null;
        }
    }

    /** a file of the game: the one the game wrote, else the one of the APK */
    private InputStream open(String rel) {
        File f = new File(saves, rel);
        if (f.isFile()) {
            try {
                return new FileInputStream(f);
            } catch (IOException e) {
                return null;
            }
        }
        return asset("game/" + rel);
    }

    private WebResourceResponse serve(Uri url) {
        if (!HOST.equals(url.getHost()) || url.getPath() == null) return missing();   // offline: nothing else is ever fetched
        String rel = clean(url.getPath());
        if (rel == null) rel = "index.html";
        InputStream in;
        if (rel.startsWith("__ruffle/")) {
            String name = url.getPath().substring(10);                       // the wasm files have capitals in their names
            in = name.contains("..") ? null : asset("ruffle/" + name);
        } else {
            in = asset("www/" + rel);
            if (in == null) in = open(rel);
        }
        if (in == null) return missing();
        String type = mime(rel);
        WebResourceResponse res = new WebResourceResponse(type, type.startsWith("text/") ? "utf-8" : null, in);
        HashMap<String, String> h = new HashMap<String, String>();
        h.put("Cache-Control", "no-store");
        res.setResponseHeaders(h);
        return res;
    }

    /** what the page may ask */
    private class Bridge {
        @JavascriptInterface
        public String read(String path) {
            String rel = clean(path);
            InputStream in = rel == null ? null : open(rel);
            if (in == null) return null;
            try {
                try {
                    ByteArrayOutputStream out = new ByteArrayOutputStream();
                    byte[] b = new byte[65536];
                    int n;
                    while ((n = in.read(b)) > 0) out.write(b, 0, n);
                    return Base64.encodeToString(out.toByteArray(), Base64.NO_WRAP);
                } finally {
                    in.close();
                }
            } catch (IOException e) {
                return null;
            }
        }

        @JavascriptInterface
        public synchronized boolean write(String path, String base64) {
            String rel = clean(path);
            if (rel == null) return false;
            File f = new File(saves, rel);
            File dir = f.getParentFile();
            if (!dir.isDirectory() && !dir.mkdirs()) return false;
            File tmp = new File(f.getPath() + ".tmp");
            try {
                FileOutputStream out = new FileOutputStream(tmp);
                try {
                    out.write(Base64.decode(base64, Base64.DEFAULT));
                    out.getFD().sync();
                } finally {
                    out.close();
                }
                return tmp.renameTo(f);
            } catch (IOException e) {
                return false;
            }
        }

        @JavascriptInterface
        public void remove(String path) {
            String rel = clean(path);
            if (rel != null) new File(saves, rel).delete();
        }

        @JavascriptInterface
        public void exit() {
            runOnUiThread(new Runnable() {
                public void run() {
                    finish();
                }
            });
        }
    }

    @Override
    public void onWindowFocusChanged(boolean focus) {
        super.onWindowFocusChanged(focus);
        if (focus) {
            getWindow().getDecorView().setSystemUiVisibility(View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY | View.SYSTEM_UI_FLAG_FULLSCREEN
                    | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION | View.SYSTEM_UI_FLAG_LAYOUT_STABLE | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION);
        }
    }

    @Override
    protected void onPause() {
        super.onPause();
        web.onPause();
        web.pauseTimers();
    }

    @Override
    protected void onResume() {
        super.onResume();
        web.resumeTimers();
        web.onResume();
    }

    @Override
    public void onBackPressed() {
        new AlertDialog.Builder(this).setMessage("Quitter le jeu ?").setPositiveButton("Quitter", new DialogInterface.OnClickListener() {
            public void onClick(DialogInterface d, int w) {
                finish();
            }
        }).setNegativeButton("Rester", null).show();
    }
}
