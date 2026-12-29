// Starts Python in the page (pyhost.py = the launcher and its local server) and gives the game its "network".
"use strict";
var HOST = (function () {
  var py = null;
  const get = async u => { const r = await fetch(u); if (!r.ok) throw new Error(u + " " + r.status); return new Uint8Array(await r.arrayBuffer()); };
  async function boot() {
    const P = await loadPyodide({ indexURL: "/py/" });
    const put = (path, data) => { P.FS.mkdirTree(path.slice(0, path.lastIndexOf("/"))); P.FS.writeFile(path, data); };
    const fk = JSON.parse(new TextDecoder().decode(await get("/fk/files.json")));
    for (const f of fk) put("/fk/" + f, await get("/fk/" + f));
    const game = JSON.parse(new TextDecoder().decode(await get("/data/files.json")));
    for (const f of game) put("/game/" + f, await get("/" + encodeURI(f)));      // a saved copy wins over the APK's
    P.FS.mkdirTree("/game/data");
    put("/py_app/pyhost.py", await get("/pyhost.py"));
    P.runPython("import sys; sys.path.insert(0, '/py_app'); import pyhost; pyhost.start()");
    py = P.pyimport("pyhost");
  }
  const ready = boot();
  ready.catch(e => { console.error(e); const m = document.getElementById("msg") || document.body.appendChild(document.createElement("div")); m.id = "msg"; m.textContent = T("Erreur au démarrage : ") + String(e).slice(-200); });

  // the game talks to its server with an XMLSocket; Ruffle turns it into a WebSocket, which ends here
  const b64 = b => { let s = ""; for (let i = 0; i < b.length; i += 8192) s += String.fromCharCode.apply(null, b.subarray(i, i + 8192)); return btoa(s); };
  const socks = {};
  let count = 0;
  const Real = window.WebSocket;
  class LocalSocket extends EventTarget {
    constructor(url) {
      super();
      if (String(url).indexOf("funkey.local/ws") < 0) return new Real(url);
      this.url = String(url); this.readyState = 0; this.binaryType = "arraybuffer"; this.bufferedAmount = 0; this.protocol = ""; this.extensions = "";
      this.id = ++count; socks[this.id] = this;
      ready.then(() => { if (this.readyState !== 0) return; py.connect(this.id); this.readyState = 1; this.emit(new Event("open")); });
    }
    emit(e) { const h = this["on" + e.type]; if (h) h.call(this, e); this.dispatchEvent(e); }
    send(data) {                  // Ruffle sends Blobs: they are read one after the other, in order
      const bytes = data instanceof Blob ? data.arrayBuffer().then(x => new Uint8Array(x)) :
        Promise.resolve(typeof data === "string" ? new TextEncoder().encode(data) : ArrayBuffer.isView(data) ? new Uint8Array(data.buffer, data.byteOffset, data.byteLength) : new Uint8Array(data));
      this.queue = (this.queue || Promise.resolve()).then(() => bytes).then(u => { if (this.readyState === 1) py.feed(this.id, b64(u)); }).catch(e => console.warn("send", e));
    }
    close() {
      if (this.readyState === 3) return;
      const was = this.readyState; this.readyState = 3; delete socks[this.id];
      setTimeout(() => { if (was === 1) py.drop(this.id); this.emit(new CloseEvent("close", { code: 1000, wasClean: true })); }, 0);
    }
  }
  LocalSocket.CONNECTING = 0; LocalSocket.OPEN = 1; LocalSocket.CLOSING = 2; LocalSocket.CLOSED = 3;
  window.WebSocket = LocalSocket;
  window.fkNetOut = (id, data) => setTimeout(() => {
    const s = socks[id]; if (!s || s.readyState !== 1) return;
    s.emit(new MessageEvent("message", { data: Uint8Array.from(atob(data), c => c.charCodeAt(0)).buffer }));
  }, 0);

  return {
    ready: ready,
    call: (cmd, args) => JSON.parse(py.host(cmd, args)),
    lang: code => py ? py.lang(code || "") : "",
    journal: n => py ? py.journal(n || 40) : "",
    sockets: () => count,
  };
})();
