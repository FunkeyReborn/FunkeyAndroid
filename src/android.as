// android: the cheats of the phone version (money, teleport, change Funkey, trunk, shops) and a fix for
// sounds that keep looping. The menu is drawn by the page.
_global.AC = {};
AC.hasUser = function () {
    var u = _level0.User;
    if (!u) { return false; }
    if (!u.data_xml) { return false; }
    return true;
};
AC.accessList = function (z) {
    var o = [];
    var x = _level0.DataMng.getZoneData(z)._xData;
    if (x) {
        var c = ModAPI.child(x, "access").childNodes;
        var i = 0;
        while (i < c.length) { if (c[i].attributes.id) { o.push(c[i].attributes.id); } i++; }
    }
    return o;
};
AC.goZone = function (z) {
    var u = _level0.User;
    var sm = _level0.screenMng_mc;
    var l = AC.accessList(z);
    var cur = u.oBittyByte.id;
    var ok = false;
    var i = 0;
    while (i < l.length) { if (l[i] == cur) { ok = true; } i++; }
    if (!ok && l.length > 0) { u.setBittyByte(l[0]); }
    var zs = sm.getScreenByType("zone");
    if (zs) {
        AC.hallWait = null;
        var h = sm.getScreenByType("hall");
        if (h) { sm.closeScreen(h); }
        sm.closeScreen(zs);
    }
    sm.openNewScreen("zone", { id: z, to: z, path: "" });
};
// Angus Manor and Royalton Industries are halls: the game opens them on top of a world
AC.hallWait = null;
AC.goHall = function (id, from) {
    var sm = _level0.screenMng_mc;
    var h = sm.getScreenByType("hall");
    if (h && h.oParams.id == id) { return; }
    if (h) { sm.closeScreen(h); }
    if (!sm.getScreenByType("zone")) { AC.goZone(from); }
    AC.hallWait = { id: id, n: 0 };
};
AC.hallTick = function () {
    var w = AC.hallWait;
    if (!w) { return; }
    var sm = _level0.screenMng_mc;
    var cur = sm.getScreenByType("zone");
    if (!cur || !cur.container.container.visibleArea_mc) { w.n = 0; return; }
    w.n++;
    if (w.n < 4 || (w.n < 75 && !cur.isVisible)) { return; }
    AC.hallWait = null;
    sm.openNewScreen("hall", { id: w.id, zoneid: cur.oParams.id, jammer: null, familiar: null });
};
// ---- trunk: jammers, familiars, moods
AC.all = function (kind) {
    var dm = _level0.DataMng;
    var src = kind == "familiar" ? dm.getFamiliarsAll() : dm.getMoodsAll();
    var o = [];
    for (var k in src) { o.push(k); }
    o.sort();
    return o;
};
AC.give = function (kind, id) {
    var u = _level0.User;
    var t = u._Trunk;
    var dm = _level0.DataMng;
    if (!t) { return false; }
    if (kind == "jammer") {
        var jd = dm.getJammerData("80014a");
        if (!jd) { return false; }
        t.addJammer({ id: "80014a", cnt: Number(id), data: jd });
        // the game writes the new total beside the attribute it reads back: fix it
        var j = t.findJammer("80014a");
        j.xml.attributes.total = j.total;
    } else if (kind == "familiar") {
        var fd = dm.getFamiliarData(id);
        if (!fd) { return false; }
        t.addFamiliar({ id: id, time: 525600, data: fd });
    } else {
        var md = dm.getMoodData(id);
        if (!md) { return false; }
        t.addMood({ id: id, data: md });
    }
    return true;
};
// ---- shops: "id|url|mega"
AC.shop = function (arg) {
    var f = arg.split("|");
    var u = _level0.User;
    var sm = _level0.screenMng_mc;
    var cm = u._DataMng.getMartData(f[0]);
    if (!cm) { return false; }
    var x = cm.xmlData;
    var acc = ModAPI.child(x, "access");
    var zid = "city";
    var zs = sm.getScreenByType("zone");
    if (zs && zs.oParams && zs.oParams.id) { zid = zs.oParams.id; }
    if (f[1] == "") { sm.openCarMart(f[0], x, acc, zid); }
    else { sm.openStore(f[0], x, acc, zid, f[2] == "1"); }
    return true;
};

// ---- sounds that keep playing after leaving a place (Ruffle does not stop them with the screen): stop
// everything when a screen (world, house, shop, game...) opens or closes, then restart the world's own sounds
// if the player is back in it.  Never change the game's sound classes: that left the worlds without the Funkey.
// (screen_array is read directly: getScreenByType writes to the game's log at each call)
AC.screens = 0;
AC.game = false;
AC.hushed = 0;
AC.tickN = 0;
AC.resume = function () {
    var a = _level0.screenMng_mc.screen_array;
    var top = a[a.length - 1];
    if (top.type != "zone") { return; }
    var z = top.container.container;
    z.music_mc.startMusic();
    z.env_sfx.playSound(10000);
};
AC.soundTick = function () {
    var sm = _level0.screenMng_mc;
    if (!sm || !sm.screen_array) { return; }
    var a = sm.screen_array;
    var opened = false;
    var i = 0;
    while (i < a.length) {
        if (!a[i].__acSeen) { a[i].__acSeen = true; opened = true; }
        i++;
    }
    var closed = !opened && a.length < AC.screens;
    AC.screens = a.length;
    // the mini games are a popup, not a screen
    AC.tickN++;
    if (AC.tickN % 10 == 0 && _level0.popupMng_mc) {
        var g = _level0.popupMng_mc.getPopupByType("ug_game") != null;
        if (g && !AC.game) { opened = true; }
        if (!g && AC.game) { closed = true; }
        AC.game = g;
    }
    if (opened) { AC.hush(); }
    else if (closed) { AC.hush(); AC.resume(); }
};
// a mini game is running: a "game" screen, or one of the game popups -> the page shows its arrows
AC.gameTick = function () {
    if (AC.tickN % 15 != 0) { return; }
    var on = false;
    var sm = _level0.screenMng_mc;
    if (sm && sm.screen_array) {
        var i = 0;
        while (i < sm.screen_array.length) {
            if (sm.screen_array[i].type == "game") { on = true; }
            i++;
        }
    }
    var pm = _level0.popupMng_mc;
    if (pm && (pm.getPopupByType("mpgame") != null || pm.getPopupByType("play_ug_game") != null)) { on = true; }
    if (on != AC.padOn) {
        AC.padOn = on;
        flash.external.ExternalInterface.call("fk_game", on ? "1" : "0");
    }
};
AC.hush = function () {
    AC.hushed++;
    var s = new Sound();
    s.stop();
};

AC.listNames = function (kind) {
    var dm = _level0.DataMng;
    var ids = AC.all(kind);
    var o = [];
    var i = 0;
    while (i < ids.length) {
        var d = kind == "familiar" ? dm.getFamiliarData(ids[i]) : dm.getMoodData(ids[i]);
        o.push(ids[i] + "~" + d.name);
        i++;
    }
    return o.join("|");
};
// ---- the other mods of the computer version: their window (F8) is replaced by the menu of the page
// its two buttons at the left of the screen are not needed either: the page has its own menu button
AC.mobile = function () {
    var cm = _global.CheatMenu;
    if (cm && cm.sideBtn) {
        cm.sideBtn.removeMovieClip();
        cm.netBtn.removeMovieClip();
    }
};
// "all the items" is long: a few each frame, or the game stops the script before the end
AC.queue = null;
AC.queueAt = 0;
AC.queueTick = function () {
    if (!AC.queue || !AC.hasUser()) { return; }
    var n = 0;
    while (n < 15 && AC.queueAt < AC.queue.length) { ModAPI.giveItem(AC.queue[AC.queueAt]); AC.queueAt++; n++; }
    if (AC.queueAt >= AC.queue.length) { AC.queue = null; ModAPI.saveProfile(); }
};
AC.fpsN = 0;
AC.fpsT = 0;
AC.fps = 0;
AC.fpsTick = function () {
    AC.fpsN++;
    var d = new Date();
    var t = d.getTime();
    if (t - AC.fpsT >= 1000) { AC.fps = Math.round(AC.fpsN * 1000 / (t - AC.fpsT)); AC.fpsN = 0; AC.fpsT = t; }
};
AC.b = function (v) { return v ? 1 : 0; };
AC.state = function () {
    var o = [];
    var dn = _global.DayNight;
    if (dn) { o.push("dn.mode=" + dn.mode, "dn.fixed=" + dn.fixed, "dn.minutes=" + dn.minutes, "dn.strength=" + dn.strength, "dn.hour=" + dn.hour); }
    var w = _global.Weather;
    if (w) { o.push("we.type=" + w.type, "we.int=" + w.intensity, "we.wind=" + w.wind, "we.dark=" + AC.b(w.dark), "we.light=" + AC.b(w.lightning)); }
    var se = _global.Seasons;
    if (se) { o.push("se.mode=" + se.mode, "se.dens=" + se.density, "se.tint=" + AC.b(se.tint)); }
    if (_global.Comfort) { o.push("co.clock=" + AC.b(_global.Comfort.clock)); }
    var cm = _global.CheatMenu;
    if (cm) { o.push("q=" + cm.pget("q", 1), "sharp=" + cm.pget("sh", 0), "lock=" + AC.b(cm.lockMoney)); }
    o.push("srv=" + AC.b(ModAPI.net.logged()), "fps=" + AC.fps);
    if (AC.hasUser()) { o.push("dirt=" + _level0.User.getDirtLevel()); }
    o.push("unlock=" + (AC.queue ? AC.queue.length - AC.queueAt : 0));
    return o.join(";");
};
AC.set = function (arg) {
    var f = arg.split("=");
    var k = f[0];
    var v = Number(f[1]);
    var cm = _global.CheatMenu;
    var m = null;
    if (k.substr(0, 3) == "dn.") { m = _global.DayNight; }
    else if (k.substr(0, 3) == "we.") { m = _global.Weather; }
    else if (k.substr(0, 3) == "se.") { m = _global.Seasons; }
    else if (k.substr(0, 3) == "co.") { m = _global.Comfort; }
    else { m = cm; }
    if (!m) { return "none"; }
    if (k == "dn.mode") { m.setMode(v); }
    else if (k == "dn.fixed") { m.setFixed(v); }
    else if (k == "dn.minutes") { m.setMinutes(v); }
    else if (k == "dn.strength") { m.setStrength(v); }
    else if (k == "we.type") { m.setType(v); }
    else if (k == "we.int") { m.setIntensity(v); }
    else if (k == "we.wind") { m.setWind(v); }
    else if (k == "we.dark") { m.setDark(v == 1); }
    else if (k == "we.light") { m.setLightning(v == 1); }
    else if (k == "se.mode") { m.setMode(v); }
    else if (k == "se.dens") { m.setDensity(v); }
    else if (k == "se.tint") { m.setTint(v == 1); }
    else if (k == "co.clock") { m.setClock(v == 1); }
    else if (k == "q") { var qs = ["BEST", "HIGH", "MEDIUM", "LOW"]; m.pset("q", v); ModAPI.setQuality(qs[v]); }
    else if (k == "sharp") { m.pset("sh", v); ModAPI.sharpen(v == 1); }
    else if (k == "lock") { m.lockMoney = (v == 1); m.pset("lock", v); if (v == 1 && AC.hasUser()) { ModAPI.setMoney(999999); ModAPI.saveProfile(); } }
    else { return "none"; }
    return "ok";
};
// ---- several houses (cribs mod): "active|trash|name~name~..."
AC.houses = function () {
    var C = _global.Cribs;
    if (!C || !C.ready()) { return "none"; }
    var o = [];
    var i = 0;
    while (i < C.MAX) { o.push(C.name(i)); i++; }
    return C.active() + "|" + C.trashCount() + "|" + o.join("~");
};
AC.house = function (arg) {
    var C = _global.Cribs;
    var sm = _level0.screenMng_mc;
    if (!C || !C.ready()) { return "none"; }
    var f = arg.split(":");
    var n = Number(f[1]);
    var ok = false;
    if (f[0] == "go") {
        ok = C.slot(n) ? C.go(n) : C.create(n);
        if (ok && !sm.getScreenByType("crib")) { sm.openNewScreen("crib"); }
    }
    else if (f[0] == "dup") { ok = C.dup() >= 0; }
    else if (f[0] == "del") { ok = C.remove(n); }
    else if (f[0] == "restore") { ok = C.restore() >= 0; }
    return ok ? "ok" : "none";
};
AC.act = function (what) {
    var u = _level0.User;
    var sm = _level0.screenMng_mc;
    if (what == "wash" || what == "dirty") {
        u.setDirtLevel(what == "wash" ? 0 : 5);
        u.forceSaveProfile();
        return "ok";
    }
    if (what == "unlock") {
        if (!_global.CheatMenu) { return "none"; }
        AC.queue = _global.CheatMenu.ids;
        AC.queueAt = 0;
        return "ok";
    }
    if (what == "lab") {
        if (!ModAPI.net.logged()) { return "offline"; }
        var pm = _level0.popupMng_mc;
        if (pm.getPopupByType("wizard_lab") == null) { pm.openSmartPopup("wizard_lab", null); }
        return "ok";
    }
    if (what == "ace" || what == "mulch") {
        if (!_global.FunkeyTools) { return "none"; }
        return FunkeyTools.open(what == "ace" ? "48" : "49") == "" ? "ok" : "busy";
    }
    return "none";
};
AC.run = function (cmd, arg) {
    var sm = _level0.screenMng_mc;
    if (!sm || !_level0.User) { return "wait"; }
    if (cmd == "dbg") {
        var z = sm.getScreenByType("zone").container.container;
        return "srv=" + ModAPI.net.logged() + " zone=" + z.sId + " area=" + z.visibleAreaWidth + " wide=" + _global.Wide.ex + " hush=" + AC.hushed;
    }
    if (cmd == "hush") { AC.hush(); return "ok"; }
    if (cmd == "wide") { if (_global.Wide) { _global.Wide.on = (arg == "1"); if (_global.CheatMenu) { _global.CheatMenu.pset("wd", Number(arg)); } } return "ok"; }
    if (cmd == "state") { return AC.state(); }
    if (cmd == "set") { return AC.set(arg); }
    if (cmd == "funkey") { ModAPI.setFunkey(arg); return "ok"; }
    if (!AC.hasUser()) { return "nouser"; }
    if (cmd == "money") { return "" + ModAPI.getMoney() + "|" + ModAPI.getCoconuts(); }
    if (cmd == "coins" || cmd == "coconuts") {
        if (cmd == "coins") { ModAPI.setMoney(Number(arg)); } else { ModAPI.setCoconuts(Number(arg)); }
        ModAPI.saveProfile();
        return "ok";
    }
    if (sm.getTop().type == "main_menu") { return "menu"; }
    if (cmd == "list") { return AC.listNames(arg); }
    if (cmd == "save") { if (!AC.hasUser()) { return "nouser"; } ModAPI.saveProfile(); return "ok"; }
    if (cmd == "houses") { return AC.houses(); }
    if (cmd == "house") { return AC.house(arg); }
    if (cmd == "act") { return AC.act(arg); }
    if (cmd == "shop") { return AC.shop(arg) ? "ok" : "none"; }
    if (cmd == "jammer" || cmd == "familiar" || cmd == "mood") { return AC.give(cmd, arg) ? "ok" : "none"; }
    if (cmd == "allfamiliar" || cmd == "allmood") {
        var kind = cmd.substr(3);
        var ids = AC.all(kind);
        var n = 0;
        var i = 0;
        while (i < ids.length) { if (AC.give(kind, ids[i])) { n++; } i++; }
        return n > 0 ? "ok" : "none";
    }
    AC.hush();
    if (cmd == "crib") { sm.openNewScreen("crib"); }
    else if (cmd == "ssl") { AC.goHall("ssl", "city"); }
    else if (cmd == "rib") { AC.goHall("rib", "racer"); }
    else if (cmd == "zone") { AC.goZone(arg); }
    return "ok";
};
ModAPI.on("frame", function () { AC.hallTick(); AC.soundTick(); AC.gameTick(); AC.fpsTick(); AC.queueTick(); AC.mobile(); });
flash.external.ExternalInterface.addCallback("h_cheat", null, AC.run);
ModAPI.register({ name: "android", version: "1.0" });
