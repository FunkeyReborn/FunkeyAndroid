# Adds the game to base.apk and signs it (APK signature scheme v2). Python standard library only.
#   py make_apk.py                          uses the newest ..\FunkeyReborn-*-core-normal-mods-windows*.zip
#   py make_apk.py C:\path\game.zip
# base.apk comes from a release (or from build.py, in out/). key.json, your signing key, is made on the first
# run: keep it, an update of the app must be signed with the same key.
# The result contains the game files (Mattel): private use, never publish it.
import os, re, sys, glob, json, time, types, base64, shutil, struct, hashlib, secrets, zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
STORED = ('.png', '.jpg', '.jpeg', '.mp3', '.ogg', '.swf', '.gif')
SKIP_DIRS = ('funkeyreborn/', 'funkeyreborn.app/', 'sdk/')
SKIP_EXT = ('.exe', '.dll', '.bat', '.cmd', '.sh', '.command', '.bak', '.orig', '.ocx', '.log', '.tmp', '.pyc')


def find_zip():
    if len(sys.argv) > 1: return sys.argv[1]
    hits = []
    for d in (HERE, os.path.dirname(HERE)): hits += glob.glob(os.path.join(d, 'FunkeyReborn-*-core-normal-mods-windows*.zip'))
    if not hits: sys.exit('No FunkeyReborn-*-core-normal-mods-windows zip found. Build it first, or: py make_apk.py <zip of the game>')
    return max(hits, key=os.path.getmtime)


def read_entry(z, rel):
    for n in z.namelist():
        if n.replace('\\', '/') in (rel, 'UB_Funkeys_FunkeyReborn/' + rel): return z.read(n).decode('utf-8', 'replace')
    sys.exit('This zip has no ' + rel)


KIT = re.compile(r'games/(recycle|bomber)/\w+game(kitapp|player)\.swf$')


def patcher(apk):
    """core/abcpatch.py of FunkeyReborn, as packed in base.apk: the changes the level editors need in Ruffle"""
    m = types.ModuleType('abcpatch')
    with zipfile.ZipFile(apk) as z: exec(compile(z.read('assets/www/fk/core/abcpatch.py'), 'abcpatch.py', 'exec'), m.__dict__)
    return m


def add_game(apk, game):
    patch = patcher(apk)
    with zipfile.ZipFile(game) as src, zipfile.ZipFile(apk, 'a') as dst:
        have = {n.lower() for n in dst.namelist()}
        infos = src.infolist()
        n = 0
        for i, m in enumerate(infos):
            if i % 500 == 0: print('  %d / %d' % (i, len(infos)), flush=True)
            name = m.filename.replace('\\', '/')
            if name.startswith('UB_Funkeys_FunkeyReborn/'): name = name[24:]
            low = name.lower()
            if m.is_dir() or '..' in low or low.startswith(SKIP_DIRS) or name.startswith('Mods/') or low.endswith(SKIP_EXT): continue
            if low in ('mods/mods.txt', 'mods/rufflehost.swf', 'start_here.txt', 'funkeyreborn.png', 'play_funkeyreborn'): continue
            arc = 'assets/game/' + low
            if arc.lower() in have: continue
            have.add(arc)
            z = zipfile.ZipInfo(arc, (2009, 1, 1, 0, 0, 0))
            z.compress_type = zipfile.ZIP_STORED if low.endswith(STORED) else zipfile.ZIP_DEFLATED
            kit = KIT.match(low)
            if kit:                                                      # the editors of Ace and Mulch
                data = src.read(m)
                try: data = patch.patch_gamekit(data, kit.group(1))
                except Exception as e: print('  not patched: %s (%r)' % (name, e))
                dst.writestr(z, data)
            else:
                z.file_size = m.file_size
                with src.open(m) as r, dst.open(z, 'w') as w: shutil.copyfileobj(r, w, 1 << 20)
            n += 1
        mods = [l.strip() for l in read_entry(src, 'mods/mods.txt').splitlines() if l.strip() and not l.startswith('#') and 'hd.swf' not in l]
        mods = ['mods/rufflehost.swf'] + [l for l in mods if not l.endswith(('rufflehost.swf', 'android.swf'))] + ['mods/android.swf']
        dst.writestr('assets/game/mods/mods.txt', '\n'.join(mods) + '\n')
        data = sorted(x[len('assets/game/'):] for x in have if x.startswith(('assets/game/data/system/', 'assets/game/data/lang')))
        dst.writestr('assets/game/data/files.json', json.dumps(data))
        print('Mods: ' + ', '.join(x[5:-4] for x in mods))
        if 'assets/game/data/system/funkeys.rdf' not in have: sys.exit('This zip does not hold the game (data/system/funkeys.rdf is missing).')
        total = len(dst.namelist())
    if total >= 65535: sys.exit('Too many files for an APK: %d' % total)
    return n


def lp(b): return struct.pack('<I', len(b)) + b


# ---- the signing key: RSA 2048 and a self-signed certificate, standard library only
def is_prime(n, rounds=40):
    small = (3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 41, 43, 47, 53, 59, 61, 67, 71, 73, 79, 83, 89, 97)
    if any(n % p == 0 for p in small): return False
    d, s = n - 1, 0
    while not d & 1: d >>= 1; s += 1
    for _ in range(rounds):
        x = pow(secrets.randbelow(n - 3) + 2, d, n)
        if x in (1, n - 1): continue
        for _ in range(s - 1):
            x = x * x % n
            if x == n - 1: break
        else: return False
    return True


def prime(bits, e):
    while True:
        p = secrets.randbits(bits) | (3 << (bits - 2)) | 1
        if (p - 1) % e and is_prime(p): return p


def der(tag, body):
    n = len(body)
    size = bytes([n]) if n < 128 else bytes([0x80 | len(n.to_bytes((n.bit_length() + 7) // 8, 'big'))]) + n.to_bytes((n.bit_length() + 7) // 8, 'big')
    return bytes([tag]) + size + body


def der_int(v): return der(0x02, v.to_bytes(v.bit_length() // 8 + 1, 'big'))


def rsa_sign(data, n, d):                                               # RSASSA-PKCS1-v1_5 with SHA-256
    k = (n.bit_length() + 7) // 8
    t = bytes.fromhex('3031300d060960864801650304020105000420') + hashlib.sha256(data).digest()
    return pow(int.from_bytes(b'\x00\x01' + b'\xff' * (k - len(t) - 3) + b'\x00' + t, 'big'), d, n).to_bytes(k, 'big')


def new_key():
    e = 65537
    while True:
        p, q = prime(1024, e), prime(1024, e)
        if p != q: break
    n, d = p * q, pow(e, -1, (p - 1) * (q - 1))
    seq = lambda *x: der(0x30, b''.join(x))
    sha_rsa = seq(bytes.fromhex('06092a864886f70d01010b'), b'\x05\x00')
    name = seq(der(0x31, seq(bytes.fromhex('0603550403'), der(0x0C, b'FunkeyReborn'))))
    pub = seq(seq(bytes.fromhex('06092a864886f70d010101'), b'\x05\x00'), der(0x03, b'\x00' + seq(der_int(n), der_int(e))))
    dates = seq(der(0x17, time.strftime('%y%m%d000000Z', time.gmtime()).encode()), der(0x18, b'20700101000000Z'))
    tbs = seq(der(0xA0, der_int(2)), der_int(secrets.randbits(63) | 1), sha_rsa, name, dates, name, pub)
    cert = seq(tbs, sha_rsa, der(0x03, b'\x00' + rsa_sign(tbs, n, d)))
    return {'n': '%x' % n, 'd': '%x' % d, 'cert': base64.b64encode(cert).decode(), 'pub': base64.b64encode(pub).decode()}


def load_key():
    path = os.path.join(HERE, 'key.json')
    if not os.path.exists(path):
        print('Making your signing key (key.json)...', flush=True)
        key = new_key()
        with open(path, 'w') as f: json.dump(key, f)
    with open(path) as f: return json.load(f)


def sign(apk, key):
    n, d = int(key['n'], 16), int(key['d'], 16)
    cert, pub = base64.b64decode(key['cert']), base64.b64decode(key['pub'])
    size = os.path.getsize(apk)
    if size >= 1 << 31: sys.exit('The APK is over 2 GB: Android would refuse it.')
    with open(apk, 'r+b') as f:
        f.seek(size - 22); eocd = f.read(22)
        if eocd[:4] != b'PK\x05\x06': sys.exit('unexpected zip end')
        cd_size, cd_off = struct.unpack_from('<II', eocd, 12)
        f.seek(cd_off); cd = f.read(cd_size)
        chunks = []

        def digest(data): chunks.append(hashlib.sha256(b'\xa5' + struct.pack('<I', len(data)) + data).digest())
        f.seek(0); left = cd_off
        while left:
            b = f.read(min(1 << 20, left)); left -= len(b); digest(b)
        for part in (cd, eocd):
            for i in range(0, len(part), 1 << 20): digest(part[i:i + (1 << 20)])
        top = hashlib.sha256(b'\x5a' + struct.pack('<I', len(chunks)) + b''.join(chunks)).digest()
        signed = lp(lp(struct.pack('<I', 0x0103) + lp(top))) + lp(lp(cert)) + lp(b'')
        sig = rsa_sign(signed, n, d)
        signer = lp(signed) + lp(lp(struct.pack('<I', 0x0103) + lp(sig))) + lp(pub)
        value = lp(lp(signer))
        pairs = struct.pack('<QI', 4 + len(value), 0x7109871A) + value
        total = len(pairs) + 24
        block = struct.pack('<Q', total) + pairs + struct.pack('<Q', total) + b'APK Sig Block 42'
        f.seek(cd_off); f.write(block); f.write(cd)
        f.write(eocd[:16] + struct.pack('<I', cd_off + len(block)) + eocd[20:])
        f.truncate()


def main():
    base = os.path.join(HERE, 'base.apk')
    if not os.path.exists(base): base = os.path.join(HERE, 'out', 'base.apk')
    if not os.path.exists(base): sys.exit('base.apk not found: take it from a release, or run build.py')
    out = os.path.join(HERE, 'FunkeyReborn.apk'); tmp = out + '.part'
    key = load_key()
    game = find_zip()
    print('Game: ' + game)
    shutil.copyfile(base, tmp)
    print('%d files added' % add_game(tmp, game))
    print('Signing...', flush=True)
    sign(tmp, key)
    os.replace(tmp, out)
    print('\nDone: %s (%d MB)\nCopy it to the phone and open it.' % (out, os.path.getsize(out) // 1000000))


if __name__ == '__main__': main()
