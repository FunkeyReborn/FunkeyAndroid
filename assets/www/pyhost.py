# The launcher of the computer version (launcher.py: files, profiles, languages) and its local server (server/),
# run unchanged inside the app. There is no socket and no thread here: the page passes the bytes.
import base64, hashlib, hmac, json, os, sys, threading
import js
from pyodide.ffi import create_once_callable


class Timer:                                     # the server's delayed answers: the page's timers
    def __init__(self, seconds, function, args=None, kwargs=None):
        self.seconds, self.function, self.args, self.kwargs, self.dead = seconds, function, args or [], kwargs or {}, False
        self.daemon = True

    def _run(self):
        if not self.dead:
            self.function(*self.args, **self.kwargs)
            sync()

    def start(self):
        js.setTimeout(create_once_callable(self._run), int(self.seconds * 1000))

    def cancel(self):
        self.dead = True


threading.Timer = Timer


def pbkdf2_hmac(name, password, salt, iterations, dklen=None):
    """this Python has no OpenSSL: the same function with the standard library, so the accounts stay the computer version's"""
    inner, outer = hashlib.new(name), hashlib.new(name)
    size, block = inner.digest_size, inner.block_size
    key = hashlib.new(name, password).digest() if len(password) > block else password
    key = key.ljust(block, b'\0')
    inner.update(bytes(c ^ 0x36 for c in key))
    outer.update(bytes(c ^ 0x5C for c in key))

    def prf(data):
        i = inner.copy()
        i.update(data)
        o = outer.copy()
        o.update(i.digest())
        return o.digest()

    dklen = dklen or size
    out, n = b'', 1
    while len(out) < dklen:
        u = prf(salt + n.to_bytes(4, 'big'))
        t = int.from_bytes(u, 'big')
        for _ in range(iterations - 1):
            u = prf(u)
            t ^= int.from_bytes(u, 'big')
        out += t.to_bytes(size, 'big')
        n += 1
    return out[:dklen]


if not hasattr(hashlib, 'pbkdf2_hmac'):
    hashlib.pbkdf2_hmac = pbkdf2_hmac
GAME = '/game'
INDEX = 'data/_index.json'
seen = {}
sessions = {}
launcher = hub = None


def put(rel, data):
    path = os.path.join(GAME, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'wb') as f:
        f.write(data)


def stamp(path):
    s = os.stat(path)
    return (s.st_mtime_ns, s.st_size)


def walk():
    for top in ('data', 'misc/tmp'):
        for d, _, files in os.walk(os.path.join(GAME, top)):
            for f in files:
                path = os.path.join(d, f)
                rel = os.path.relpath(path, GAME)
                if not f.endswith('.tmp') and rel != INDEX:
                    yield rel, path


def saved(rel):
    b = js.Android.read(rel)
    return base64.b64decode(b) if isinstance(b, str) else None          # JS null is not None here


def start():
    """restore what was saved, then start the launcher and the local server"""
    global launcher, hub
    index = saved(INDEX)
    if index:
        for rel in json.loads(index):
            data = saved(rel)
            if data is not None:
                put(rel, data)
    sys.argv = ['launcher.py', GAME]
    sys.path[:0] = ['/fk/launcher', '/fk/core', '/fk/server']
    if not index:                                # saves of the first version of the app: no list yet, ask by name
        migrate()
    for rel, path in walk():
        seen[rel] = stamp(path)
    import launcher as L
    launcher = L
    hub = L.HUB = L.make_hub()
    if not os.path.exists(os.path.join(GAME, 'data', 'lang.json')):
        code = str(js.navigator.language)[:2]        # first start: the phone's language, if the game has it
        if code in ('fr', 'es'):
            L.language().choose(code)
    sync()


def migrate():
    import re
    import rdf
    users = os.path.join(GAME, 'data', 'system', 'users.rdf')
    if not os.path.exists(users):
        return
    for name in re.findall(r'<user\b[^>]*?\sname="([^"]*)"', rdf.decode(open(users, 'rb').read())):
        if '/' in name or '..' in name:
            continue
        for rel in ('profile.rdf', 'options.rdf', 'RECYCLE/uglevels.rdf', 'BOMBER/uglevels.rdf'):
            data = saved('data/%s/%s' % (name, rel))
            if data is not None:
                put('data/%s/%s' % (name, rel), data)
                js.Android.write('data/%s/%s' % (name, rel), base64.b64encode(data).decode())
    seen.clear()


def sync():
    """what changed goes to the phone's storage"""
    now, changed = {}, False
    for rel, path in walk():
        now[rel] = stamp(path)
        if seen.get(rel) != now[rel]:
            with open(path, 'rb') as f:
                if js.Android.write(rel, base64.b64encode(f.read()).decode()):
                    changed = True
                else:
                    now[rel] = None
    for rel in set(seen) - set(now):
        js.Android.remove(rel)
        changed = True
    seen.clear()
    seen.update(now)
    if changed:
        kept = set(json.loads(saved(INDEX) or b'[]'))
        kept |= {r for r in now if not r.startswith('data/system/') or r in ('data/system/users.rdf', 'data/system/options.rdf')}
        kept = sorted(r for r in kept if r in now)
        js.Android.write(INDEX, base64.b64encode(json.dumps(kept).encode()).decode())


def host(cmd, args):
    msgs, action = launcher.host(cmd, args)
    sync()
    return json.dumps({'msgs': msgs, 'js': action})


def connect(n):
    s = hub.new_session(lambda b: js.fkNetOut(n, base64.b64encode(bytes(b)).decode()), 'local')
    s.ip = 'local'
    sessions[n] = s


def feed(n, data):
    if n in sessions:
        sessions[n].feed(base64.b64decode(data))
        sync()


def drop(n):
    s = sessions.pop(n, None)
    if s:
        hub.drop(s)
        sync()


def lang(code=''):
    if code:
        launcher.language().choose(code)
        sync()
    i = launcher.language().info()
    return i['lang'] + '|' + '|'.join(x['code'] + '=' + x['name'] for x in i['all'])


def journal(n=40):
    """last lines of the launcher's log (for diagnosis)"""
    try:
        with open('/fk/launcher/launcher.log', encoding='utf-8', errors='replace') as f:
            return ''.join(f.readlines()[-n:])
    except OSError:
        return ''
