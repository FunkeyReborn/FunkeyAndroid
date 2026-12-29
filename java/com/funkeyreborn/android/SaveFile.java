package com.funkeyreborn.android;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.Locale;
import java.util.zip.ZipEntry;
import java.util.zip.ZipInputStream;
import java.util.zip.ZipOutputStream;

/**
 * A save in one zip: funkeysave.json (marks the file), local.json (the page's storage: the menu and the game's
 * shared objects) and save/... (what the game and the local server wrote).
 */
final class SaveFile {
    private static final long MAX_BYTES = 100L << 20;
    private static final int MAX_FILES = 5000;

    static void write(File saves, String local, File out) throws IOException {
        ZipOutputStream z = new ZipOutputStream(new FileOutputStream(out));
        try {
            entry(z, "funkeysave.json", "{\"app\":\"FunkeyReborn\",\"format\":1}".getBytes("UTF-8"));
            entry(z, "local.json", local.getBytes("UTF-8"));
            add(z, saves, "");
        } finally {
            z.close();
        }
    }

    private static void entry(ZipOutputStream z, String name, byte[] data) throws IOException {
        z.putNextEntry(new ZipEntry(name));
        z.write(data);
        z.closeEntry();
    }

    private static void add(ZipOutputStream z, File dir, String rel) throws IOException {
        File[] files = dir.listFiles();
        if (files == null) return;
        for (File f : files) {
            if (f.isDirectory()) add(z, f, rel + f.getName() + "/");
            else if (!f.getName().endsWith(".tmp")) {
                InputStream in = new FileInputStream(f);
                try {
                    z.putNextEntry(new ZipEntry("save/" + rel + f.getName()));
                    copy(in, z);
                    z.closeEntry();
                } finally {
                    in.close();
                }
            }
        }
    }

    static long copy(InputStream in, OutputStream out) throws IOException {
        byte[] b = new byte[65536];
        long total = 0;
        int n;
        while ((n = in.read(b)) > 0) {
            out.write(b, 0, n);
            total += n;
            if (total > MAX_BYTES) throw new IOException("too big");
        }
        return total;
    }

    /**
     * Unpacks a save into dir (dir/save, dir/local.json). A save only holds data: a file from someone else must not
     * replace a part of the game, so only data/ and misc/tmp/ are taken, and never code.
     */
    static void read(InputStream source, File dir) throws IOException {
        ZipInputStream z = new ZipInputStream(source);
        boolean marked = false;
        long total = 0;
        int count = 0;
        ZipEntry e;
        while ((e = z.getNextEntry()) != null) {
            String n = e.getName();
            if (e.isDirectory()) continue;
            if (++count > MAX_FILES) throw new IOException("too many files");
            File to;
            if (n.equals("funkeysave.json")) {
                marked = true;
                continue;
            } else if (n.equals("local.json")) {
                to = new File(dir, "local.json");
            } else if (n.startsWith("save/") && allowed(n.substring(5).toLowerCase(Locale.ROOT))) {
                to = new File(new File(dir, "save"), n.substring(5).toLowerCase(Locale.ROOT));
            } else {
                continue;
            }
            to.getParentFile().mkdirs();
            ByteArrayOutputStream data = new ByteArrayOutputStream();
            total += copy(z, data);
            if (total > MAX_BYTES) throw new IOException("too big");
            OutputStream out = new FileOutputStream(to);
            try {
                data.writeTo(out);
            } finally {
                out.close();
            }
        }
        if (!marked || !new File(dir, "save/data").isDirectory()) throw new IOException("not a save");
    }

    private static boolean allowed(String r) {
        if (r.indexOf('\\') >= 0 || !(r.startsWith("data/") || r.startsWith("misc/tmp/"))) return false;
        for (String part : r.split("/")) if (part.length() == 0 || part.equals(".") || part.equals("..")) return false;
        return !(r.endsWith(".swf") || r.endsWith(".js") || r.endsWith(".html"));
    }

    static void delete(File f) {
        File[] files = f.listFiles();
        if (files != null) for (File c : files) delete(c);
        f.delete();
    }
}
