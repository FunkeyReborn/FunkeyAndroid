# Builds out/base.apk: the app WITHOUT the game. make_apk.py then adds your own game files and signs.
#   py build.py [--reborn ..\FunkeyReborn]
# Needs the Android build tools in PATH (aapt, zipalign, dx / dalvik-exchange), a JDK, and android.jar
# (ANDROID_JAR). Ruffle and Pyodide are downloaded once into out/cache.
import os, sys, shutil, subprocess, glob, zipfile, json, tarfile, urllib.request
HERE = os.path.dirname(os.path.abspath(__file__))
FK = os.path.abspath(sys.argv[sys.argv.index('--reborn') + 1] if '--reborn' in sys.argv else os.path.join(HERE, '..', 'FunkeyReborn'))
if not os.path.isdir(FK + '/core'): sys.exit('FunkeyReborn not found: clone it next to this folder, or use --reborn <path>')
sys.path.insert(0, FK + '/core')
import modc

OUT = os.path.join(HERE, 'out'); CACHE = os.path.join(OUT, 'cache'); B = os.path.join(OUT, 'build'); A = B + '/assets'
PACKAGES = {
    'ruffle': ('https://registry.npmjs.org/@ruffle-rs/ruffle/-/ruffle-0.8.0.tgz', lambda n: n == 'ruffle.js' or n.endswith('.wasm')),
    'pyodide': ('https://registry.npmjs.org/pyodide/-/pyodide-314.0.8.tgz',
                lambda n: n in ('pyodide.js', 'pyodide.asm.mjs', 'pyodide.asm.wasm', 'python_stdlib.zip', 'pyodide-lock.json')),
}


def fetch(name, dest):
    url, keep = PACKAGES[name]
    os.makedirs(CACHE, exist_ok=True)
    tgz = os.path.join(CACHE, url.rsplit('/', 1)[1])
    if not os.path.exists(tgz):
        print('Downloading ' + url)
        urllib.request.urlretrieve(url, tgz + '.part'); os.replace(tgz + '.part', tgz)
    os.makedirs(dest, exist_ok=True)
    with tarfile.open(tgz) as t:
        for m in t.getmembers():
            n = os.path.basename(m.name)
            if m.isfile() and keep(n):
                with open(os.path.join(dest, n), 'wb') as f: f.write(t.extractfile(m).read())


def tool(*names):
    for n in names:
        if shutil.which(n): return shutil.which(n)
    sys.exit('Missing tool: ' + ' or '.join(names))


def run(*c): subprocess.run(c, check=True)


def main():
    shutil.rmtree(B, ignore_errors=True); shutil.copytree(HERE + '/assets', A)
    g = A + '/game'; os.makedirs(g + '/mods')
    for name in ('android', 'widescreen', 'weather'):
        with open('%s/src/%s.as' % (HERE, name), encoding='utf-8') as f: code = f.read()
        with open('%s/mods/%s.swf' % (g, name), 'wb') as f: f.write(modc.make_swf(modc.compile_source(code)))
    shutil.copy(FK + '/launcher/web/rufflehost.swf', g + '/mods/rufflehost.swf')
    for n in ('as3shell.swf', 'lcrelay.swf'): shutil.copy(FK + '/launcher/web/' + n, A + '/www/' + n)
    fetch('pyodide', A + '/www/py'); fetch('ruffle', A + '/ruffle')
    # the launcher and its local server (FunkeyReborn, MIT), run inside the app by pyhost.py
    files = []
    for d in ('launcher', 'server', 'core', 'lang'):
        for f in sorted(glob.glob(FK + '/' + d + '/*')):
            n = os.path.basename(f)
            if os.path.isfile(f) and n.endswith(('.py', '.json', '.txt')) and not n.startswith('test') and n != 'selftest.py':
                os.makedirs(A + '/www/fk/' + d, exist_ok=True)
                shutil.copy(f, A + '/www/fk/' + d + '/' + n); files.append(d + '/' + n)
    with open(A + '/www/fk/files.json', 'w') as f: json.dump(files, f)
    shutil.copy(FK + '/LICENSE', A + '/www/fk/license.txt')

    jar = os.environ.get('ANDROID_JAR', '/usr/lib/android-sdk/platforms/android-23/android.jar')
    if not os.path.exists(jar): sys.exit('android.jar not found: set ANDROID_JAR')
    os.makedirs(B + '/classes')
    run(tool('javac'), '-nowarn', '--release', '8', '-classpath', jar, '-d', B + '/classes', *glob.glob(HERE + '/java/com/funkeyreborn/android/*.java'))
    dx = shutil.which('dalvik-exchange') or shutil.which('dx')
    if dx: run(dx, '--dex', '--output=' + B + '/classes.dex', B + '/classes')
    else: run(tool('d8'), '--output', B, *glob.glob(B + '/classes/**/*.class', recursive=True))
    run(tool('aapt'), 'package', '-f', '-M', HERE + '/AndroidManifest.xml', '-S', HERE + '/res', '-A', A, '-I', jar, '-F', B + '/unaligned.apk')
    with zipfile.ZipFile(B + '/unaligned.apk', 'a') as z: z.write(B + '/classes.dex', 'classes.dex', zipfile.ZIP_DEFLATED)
    run(tool('zipalign'), '-f', '4', B + '/unaligned.apk', OUT + '/base.apk')
    # the folder to attach to a release
    with zipfile.ZipFile(OUT + '/FunkeyAndroid.zip', 'w', zipfile.ZIP_DEFLATED) as z:
        z.write(OUT + '/base.apk', 'base.apk')
        for n in ('make_apk.py', 'Build_APK.bat', 'README.md', 'LICENSE'): z.write(HERE + '/' + n, n)
    print('out/base.apk %d MB, out/FunkeyAndroid.zip' % (os.path.getsize(OUT + '/base.apk') // 1000000))


if __name__ == '__main__': main()
