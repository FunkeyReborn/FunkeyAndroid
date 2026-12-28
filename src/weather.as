// weather: rain, snow, storm and fog over the zone you are walking in.
// Types  (menu F8 > Meteo):  0 none  1 rain  2 snow  3 storm  4 fog  5 auto (changes every 20 real minutes)
// The layer lives inside the zone (never over the HUD, shops, mini-games or the menu), is kept fixed on screen
// and also covers the extra width given by the widescreen mod.  Settings: SharedObject "modsdk_weather".
_global.Weather = {};
Weather.type = 0;
Weather.intensity = 60;   // 0..100
Weather.wind = 25;        // -100..100
Weather.dark = true;      // darken the zone a little (not in snow / fog)
Weather.lightning = true; // flashes in a storm
Weather.eff = 0;          // type really shown (auto resolved)
Weather.n = 0;
Weather.flash = 0;
Weather.nextBolt = 200;
Weather.NAMES = ["Aucune", "Pluie", "Neige", "Orage", "Brouillard", "Auto"];
Weather.MAXR = 140;
Weather.MAXS = 90;

Weather.save = function () {
    var so = SharedObject.getLocal("modsdk_weather");
    so.data.type = Weather.type;
    so.data.intensity = Weather.intensity;
    so.data.wind = Weather.wind;
    so.data.dark = Weather.dark;
    so.data.lightning = Weather.lightning;
    so.flush();
};
Weather.load = function () {
    var so = SharedObject.getLocal("modsdk_weather");
    if (so.data.type != undefined) {
        Weather.type = so.data.type;
        Weather.intensity = so.data.intensity;
        Weather.wind = so.data.wind;
        Weather.dark = so.data.dark;
        Weather.lightning = so.data.lightning;
    }
};
Weather.setType = function (t) { Weather.type = t; Weather.save(); };
Weather.setIntensity = function (v) { Weather.intensity = v; Weather.save(); };
Weather.setWind = function (v) { Weather.wind = v; Weather.save(); };
Weather.setDark = function (b) { Weather.dark = b; Weather.save(); };
Weather.setLightning = function (b) { Weather.lightning = b; Weather.save(); };

// auto: one weather per 20 real minutes, the same for everybody on the same clock
Weather.autoType = function () {
    var d = new Date();
    var slot = Math.floor(d.getTime() / 1200000);
    var r = ((slot * 9301 + 49297) % 233280) / 233280;
    if (r < 0.45) { return 0; }
    if (r < 0.7) { return 1; }
    if (r < 0.82) { return 3; }
    if (r < 0.93) { return 4; }
    return 2;
};
Weather.resolve = function () {
    if (Weather.type == 5) { return Weather.autoType(); }
    return Weather.type;
};

Weather.grad = function (mc, x, y, wd, ht, colors, alphas, ratios) {
    mc.beginGradientFill("linear", colors, alphas, ratios, { matrixType: "box", x: x, y: y, w: wd, h: ht, r: 1.5708 });
    mc.moveTo(x, y); mc.lineTo(x + wd, y); mc.lineTo(x + wd, y + ht); mc.lineTo(x, y + ht); mc.lineTo(x, y);
    mc.endFill();
};
// one round wisp that fades out to nothing
Weather.puff = function (mc, x, y, rw, rh) {
    mc.beginGradientFill("radial", [0xf4f7fa, 0xedf2f6, 0xe6ecf2], [42, 22, 0], [0, 130, 255], { matrixType: "box", x: x - rw, y: y - rh, w: 2 * rw, h: 2 * rh, r: 0 });
    mc.moveTo(x - rw, y);
    mc.curveTo(x - rw, y - rh, x, y - rh); mc.curveTo(x + rw, y - rh, x + rw, y);
    mc.curveTo(x + rw, y + rh, x, y + rh); mc.curveTo(x - rw, y + rh, x - rw, y);
    mc.endFill();
};

// ---- build the layer for a zone container
Weather.build = function (c, t) {
    c.wx_mc.removeMovieClip();
    c.wxType = t;
    if (t == 0) { return; }
    var w = c.createEmptyMovieClip("wx_mc", 1040000);
    var ex = 0;
    if (ModAPI.ex > 0) { ex = ModAPI.ex; }
    w.x0 = -ex - 60;
    w.x1 = 800 + ex + 60;
    w.y1 = 600;
    var i = 0;
    w.dark = w.createEmptyMovieClip("dark", 1);
    ModAPI.rect(w.dark, w.x0, 0, w.x1 - w.x0, 600, 0x16202e, 100);
    w.dark._alpha = 0;
    if (t == 1 || t == 3) {
        w.drops = [];
        while (i < Weather.MAXR) {
            var d = w.createEmptyMovieClip("r" + i, 10 + i);
            d.lineStyle(1.7, 0x9fc0ee, 100);
            d.moveTo(0, 0);
            d.lineTo(0, 14 + Math.random() * 8);
            d.vy = 15 + Math.random() * 9;
            d.z = 0.6 + Math.random() * 0.4;
            d._x = w.x0 + Math.random() * (w.x1 - w.x0);
            d._y = Math.random() * 600;
            w.drops.push(d);
            i++;
        }
    }
    if (t == 2) {
        w.flakes = [];
        while (i < Weather.MAXS) {
            var f = w.createEmptyMovieClip("s" + i, 10 + i);
            var s = 2 + Math.random() * 2.8;
            f.lineStyle(1, 0x9fb0d8, 70);
            f.beginFill(0xffffff, 100);
            f.moveTo(-s, 0); f.curveTo(-s, -s, 0, -s); f.curveTo(s, -s, s, 0);
            f.curveTo(s, s, 0, s); f.curveTo(-s, s, -s, 0);
            f.endFill();
            f.vy = 1.2 + Math.random() * 1.8;
            f.ph = Math.random() * 6.28;
            f.sw = 0.6 + Math.random() * 1.4;
            f._x = w.x0 + Math.random() * (w.x1 - w.x0);
            f._y = Math.random() * 600;
            w.flakes.push(f);
            i++;
        }
    }
    if (t == 4 || t == 3) {
        var span = w.x1 - w.x0;
        // a thin veil over the whole zone, thicker towards the bottom
        var v = w.createEmptyMovieClip("veil", 390);
        Weather.grad(v, w.x0, 0, span, 600, [0xdfe7ee, 0xdfe7ee, 0xe9eef3], [55, 32, 80], [0, 110, 255]);
        v._alpha = 0;
        w.veil = v;
        // soft wisps: radial gradients only, so there is no visible edge
        w.fogs = [];
        var nf = 18;
        if (t == 3) { nf = 8; }
        i = 0;
        while (i < nf) {
            var g = w.createEmptyMovieClip("f" + i, 400 + i);
            var depth = i / nf;
            var rw = 150 + Math.random() * 130 + depth * 60;
            var rh = rw * (0.26 + Math.random() * 0.12);
            var k = 0;
            while (k < 3) {
                var ox = (k - 1) * rw * 0.6 + (Math.random() - 0.5) * 60;
                var oy = (Math.random() - 0.5) * rh * 0.8;
                var sc = 0.65 + Math.random() * 0.45;
                Weather.puff(g, ox, oy, rw * sc, rh * sc);
                k++;
            }
            g._x = w.x0 + Math.random() * span;
            g.by = 30 + ((i * 7) % nf) * 560 / nf;
            g._y = g.by;
            g.vx = (0.15 + depth * 0.55) * (i % 5 == 0 ? -0.6 : 1);
            g.ph = Math.random() * 6.28;
            g._alpha = 0;
            w.fogs.push(g);
            i++;
        }
    }
    w.flashMc = w.createEmptyMovieClip("flash", 900);
    ModAPI.rect(w.flashMc, w.x0, 0, w.x1 - w.x0, 600, 0xffffff, 100);
    w.flashMc._alpha = 0;
};

// ---- one frame of one layer
Weather.step = function (c, t) {
    var w = c.wx_mc;
    if (!w) { return; }
    // keep fixed on screen even if the zone scrolls
    w._x = -c._x;
    w._y = -c._y;
    var k = Weather.intensity / 100;
    var wind = Weather.wind / 100;
    var i = 0;
    var da = 0;
    if (Weather.dark) {
        if (t == 1) { da = 14 + 34 * k; }
        if (t == 3) { da = 22 + 36 * k; }
        if (t == 4) { da = 6 + 10 * k; }
    }
    w.dark._alpha += (da - w.dark._alpha) * 0.1;
    if (w.drops) {
        var nr = Math.round(Weather.MAXR * (0.15 + 0.85 * k));
        var span = w.x1 - w.x0;
        while (i < w.drops.length) {
            var d = w.drops[i];
            if (i >= nr) { d._visible = false; }
            else {
                d._visible = true;
                var sp = d.vy * (0.8 + 0.5 * k);
                d._y += sp;
                d._x += sp * wind * 0.5;
                d._rotation = -wind * 25;
                d._alpha = 55 + 45 * d.z;
                if (d._y > 600) { d._y = -20; d._x = w.x0 + Math.random() * span; }
                if (d._x > w.x1) { d._x -= span; }
                if (d._x < w.x0) { d._x += span; }
            }
            i++;
        }
    }
    if (w.flakes) {
        var ns = Math.round(Weather.MAXS * (0.15 + 0.85 * k));
        var sp2 = w.x1 - w.x0;
        while (i < w.flakes.length) {
            var f = w.flakes[i];
            if (i >= ns) { f._visible = false; }
            else {
                f._visible = true;
                f.ph += 0.04;
                f._y += f.vy;
                f._x += Math.sin(f.ph) * f.sw + wind * 1.6;
                if (f._y > 606) { f._y = -6; f._x = w.x0 + Math.random() * sp2; }
                if (f._x > w.x1) { f._x -= sp2; }
                if (f._x < w.x0) { f._x += sp2; }
            }
            i++;
        }
    }
    if (w.fogs) {
        i = 0;
        var sp3 = w.x1 - w.x0 + 900;
        var fa = 30 + 70 * k;
        if (t == 3) { fa = 20 + 30 * k; }
        var va = 18 + 55 * k;
        if (t == 3) { va = 10 + 18 * k; }
        w.veil._alpha += (va - w.veil._alpha) * 0.08;
        while (i < w.fogs.length) {
            var g = w.fogs[i];
            g.ph += 0.012;
            g._x += g.vx * (1 + Math.abs(wind) * 2.5) * (wind < 0 ? -1 : 1);
            g._y = g.by + Math.sin(g.ph) * 14;
            if (g._x > w.x1 + 450) { g._x -= sp3; }
            if (g._x < w.x0 - 450) { g._x += sp3; }
            var want = fa * (0.75 + 0.25 * Math.sin(g.ph * 1.7 + i));
            g._alpha += (want - g._alpha) * 0.08;
            i++;
        }
    }
    if (t == 3 && Weather.lightning) { w.flashMc._alpha = Weather.flash; }
    else { w.flashMc._alpha = 0; }
};

Weather.strike = function () {
    Weather.flash = 85;
};

Weather.tick = function () {
    Weather.n++;
    if (Weather.n % 30 == 0) { Weather.eff = Weather.resolve(); }
    if (Weather.flash > 0) { Weather.flash = Weather.flash * 0.82 - 1; if (Weather.flash < 0) { Weather.flash = 0; } }
    if (Weather.eff == 3 && Weather.lightning && Weather.n >= Weather.nextBolt) {
        Weather.strike();
        // sometimes a second flash right after
        if (Math.random() < 0.4) { Weather.nextBolt = Weather.n + 7; }
        else { Weather.nextBolt = Weather.n + 30 * (6 + Math.random() * 8); }
    }
    var sm = _level0.screenMng_mc;
    if (!sm) { return; }
    var sa = sm.screen_array;
    var i = 0;
    while (i < sa.length) {
        var c = sa[i].container.container;
        if (c.grid_mc) {
            if (c.wxType != Weather.eff) { Weather.build(c, Weather.eff); }
            Weather.step(c, Weather.eff);
        }
        i++;
    }
};

Weather.load();
Weather.eff = Weather.resolve();
ModAPI.on("frame", Weather.tick);
ModAPI.register({ name: "weather", version: "1.0.0" });
