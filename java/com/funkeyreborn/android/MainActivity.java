package com.funkeyreborn.android;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.ClipData;
import android.content.DialogInterface;
import android.content.Intent;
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
import android.widget.Toast;

import java.io.ByteArrayInputStream;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.text.SimpleDateFormat;
import java.util.Date;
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
    private File exported;
    private String pendingLocal;
    private volatile String lang = Locale.getDefault().getLanguage();
    private static final int SAVE_TO = 1, IMPORT_FROM = 2;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        saves = new File(getFilesDir(), "save");
        applyImport();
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

    /** the dialogs speak the language of the game */
    private String t(String en, String fr, String es) {
        return "fr".equals(lang) ? fr : "es".equals(lang) ? es : en;
    }

    private void say(String text) {
        Toast.makeText(this, text, Toast.LENGTH_LONG).show();
    }

    private File newExport(String local) throws IOException {
        File dir = new File(getCacheDir(), "export");
        SaveFile.delete(dir);
        dir.mkdirs();
        File f = new File(dir, "FunkeyReborn-save-" + new SimpleDateFormat("yyyyMMdd-HHmm", Locale.ROOT).format(new Date()) + ".zip");
        SaveFile.write(saves, local, f);
        return f;
    }

    private void export(boolean share, String local) {
        try {
            exported = newExport(local);
            if (share) {
                Uri uri = Uri.parse("content://com.funkeyreborn.android.share/" + exported.getName());
                Intent send = new Intent(Intent.ACTION_SEND);
                send.setType("application/zip");
                send.putExtra(Intent.EXTRA_STREAM, uri);
                send.setClipData(ClipData.newRawUri(exported.getName(), uri));
                send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                startActivity(Intent.createChooser(send, t("Share my save", "Partager ma sauvegarde", "Compartir mi partida")));
            } else {
                Intent to = new Intent(Intent.ACTION_CREATE_DOCUMENT);
                to.addCategory(Intent.CATEGORY_OPENABLE);
                to.setType("application/zip");
                to.putExtra(Intent.EXTRA_TITLE, exported.getName());
                startActivityForResult(to, SAVE_TO);
            }
        } catch (Exception e) {
            say(t("Export failed", "L'export a \u00e9chou\u00e9", "Error al exportar") + " : " + e.getMessage());
        }
    }

    private void pickImport() {
        Intent from = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        from.addCategory(Intent.CATEGORY_OPENABLE);
        from.setType("*/*");
        try {
            startActivityForResult(from, IMPORT_FROM);
        } catch (Exception e) {
            say(String.valueOf(e.getMessage()));
        }
    }

    @Override
    protected void onActivityResult(int request, int result, Intent data) {
        if (result != RESULT_OK || data == null || data.getData() == null) return;
        Uri uri = data.getData();
        if (request == SAVE_TO) {
            try {
                File dir = new File(getCacheDir(), "export");
                File f = exported != null ? exported : dir.listFiles()[0];
                InputStream in = new FileInputStream(f);
                OutputStream out = getContentResolver().openOutputStream(uri);
                try {
                    SaveFile.copy(in, out);
                } finally {
                    out.close();
                    in.close();
                }
                say(t("Save written", "Sauvegarde enregistr\u00e9e", "Partida guardada"));
            } catch (Exception e) {
                say(t("Export failed", "L'export a \u00e9chou\u00e9", "Error al exportar") + " : " + e.getMessage());
            }
        } else if (request == IMPORT_FROM) {
            final File staged = new File(getFilesDir(), "import.new");
            try {
                SaveFile.delete(staged);
                InputStream in = getContentResolver().openInputStream(uri);
                try {
                    SaveFile.read(in, staged);
                } finally {
                    in.close();
                }
            } catch (Exception e) {
                SaveFile.delete(staged);
                say(t("This file is not a FunkeyReborn save", "Ce fichier n'est pas une sauvegarde FunkeyReborn", "Este archivo no es una partida de FunkeyReborn"));
                return;
            }
            new AlertDialog.Builder(this)
                    .setMessage(t("Replace the current save with this one? The game will restart.",
                            "Remplacer la sauvegarde actuelle par celle-ci ? Le jeu va red\u00e9marrer.",
                            "\u00bfSustituir la partida actual por esta? El juego se reiniciar\u00e1."))
                    .setPositiveButton(t("Replace", "Remplacer", "Sustituir"), new DialogInterface.OnClickListener() {
                        public void onClick(DialogInterface d, int w) {
                            // the running game must not write any more; the files are swapped when the screen starts again
                            web.destroy();
                            staged.renameTo(new File(getFilesDir(), "import"));
                            recreate();
                        }
                    })
                    .setNegativeButton(t("Cancel", "Annuler", "Cancelar"), null)
                    .show();
        }
    }

    /** a save the player accepted: put in place before anything runs; the one it replaces stays in save.bak */
    private void applyImport() {
        File ready = new File(getFilesDir(), "import");
        if (!ready.isDirectory()) return;
        File fresh = new File(ready, "save"), old = new File(getFilesDir(), "save.bak");
        if (fresh.isDirectory()) {
            SaveFile.delete(old);
            saves.renameTo(old);
            if (!fresh.renameTo(saves)) old.renameTo(saves);
        }
        File local = new File(ready, "local.json");
        if (local.isFile()) {
            try {
                InputStream in = new FileInputStream(local);
                try {
                    ByteArrayOutputStream out = new ByteArrayOutputStream();
                    SaveFile.copy(in, out);
                    pendingLocal = out.toString("UTF-8");
                } finally {
                    in.close();
                }
            } catch (IOException e) {
                pendingLocal = null;
            }
        }
        SaveFile.delete(ready);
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

        /** local = the page's storage, as JSON; share: to another app, else to a file the player chooses */
        @JavascriptInterface
        public void exportSave(final boolean share, final String local) {
            runOnUiThread(new Runnable() {
                public void run() {
                    export(share, local);
                }
            });
        }

        @JavascriptInterface
        public void importSave() {
            runOnUiThread(new Runnable() {
                public void run() {
                    pickImport();
                }
            });
        }

        /** the page's storage of an imported save, once */
        @JavascriptInterface
        public synchronized String takeLocal() {
            String s = pendingLocal;
            pendingLocal = null;
            return s;
        }

        @JavascriptInterface
        public void language(String code) {
            lang = code;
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
        new AlertDialog.Builder(this).setMessage(t("Quit the game?", "Quitter le jeu ?", "\u00bfSalir del juego?")).setPositiveButton(t("Quit", "Quitter", "Salir"), new DialogInterface.OnClickListener() {
            public void onClick(DialogInterface d, int w) {
                finish();
            }
        }).setNegativeButton(t("Stay", "Rester", "Quedarse"), null).show();
    }
}
