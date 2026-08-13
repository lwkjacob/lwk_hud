(function () {
    'use strict';

    var RES = (typeof GetParentResourceName === 'function')
        ? GetParentResourceName()
        : 'lwk_hud';

    function post(name, data) {
        return fetch('https://' + RES + '/' + name, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(data || {})
        }).catch(function () {});
    }

    // ---------- geometry ----------
    // Angles are clock degrees: 0 = 12 o'clock, increasing clockwise.

    var CX = 120, CY = 120;
    var R_MAIN = 104, R_TICK_IN = 92, R_TICK_OUT = 100;
    var RPM_START = 225, RPM_SWEEP = 270;      // open at the bottom
    var REDLINE_AT = 0.85;                      // fraction where the band starts
    var FUEL_START = 183, FUEL_END = 217;       // lower-left, inside the gap
    var ENG_START = 177, ENG_END = 143;         // lower-right, mirrored

    function polar(r, deg) {
        var rad = (deg - 90) * Math.PI / 180;
        return { x: CX + r * Math.cos(rad), y: CY + r * Math.sin(rad) };
    }

    function arcPath(r, startDeg, endDeg) {
        var a = polar(r, startDeg), b = polar(r, endDeg);
        var delta = endDeg - startDeg;
        var large = Math.abs(delta) > 180 ? 1 : 0;
        var sweep = delta >= 0 ? 1 : 0;
        return 'M ' + a.x.toFixed(2) + ' ' + a.y.toFixed(2) +
               ' A ' + r + ' ' + r + ' 0 ' + large + ' ' + sweep +
               ' ' + b.x.toFixed(2) + ' ' + b.y.toFixed(2);
    }

    var $ = function (id) { return document.getElementById(id); };

    var hud = $('hud');
    var gauge = document.querySelector('.gauge');
    var el = {
        speed: $('speed'), unit: $('unit'), gear: $('gear'),
        lights: $('lights'), belt: $('belt'), brake: $('brake'),
        doors: $('doors'), engine: $('engine'), anchor: $('anchor'),
        landingGear: $('landing-gear'), horizon: $('horizon-inner'),
        alt: $('alt'), altUnit: $('alt-unit'),
        indLeft: $('ind-left'), indRight: $('ind-right'),
        rpmFill: $('rpm-fill'), fuelFill: $('fuel-fill'), engFill: $('eng-fill')
    };

    // Build the static arcs and ticks once.
    $('rpm-track').setAttribute('d', arcPath(R_MAIN, RPM_START, RPM_START + RPM_SWEEP));
    $('rpm-redline').setAttribute('d',
        arcPath(R_MAIN, RPM_START + RPM_SWEEP * REDLINE_AT, RPM_START + RPM_SWEEP));
    el.rpmFill.setAttribute('d', arcPath(R_MAIN, RPM_START, RPM_START + RPM_SWEEP));

    $('fuel-track').setAttribute('d', arcPath(R_MAIN, FUEL_START, FUEL_END));
    el.fuelFill.setAttribute('d', arcPath(R_MAIN, FUEL_START, FUEL_END));
    $('eng-track').setAttribute('d', arcPath(R_MAIN, ENG_START, ENG_END));
    el.engFill.setAttribute('d', arcPath(R_MAIN, ENG_START, ENG_END));

    (function labels() {
        var f = polar(R_MAIN - 14, (FUEL_START + FUEL_END) / 2);
        var e = polar(R_MAIN - 14, (ENG_START + ENG_END) / 2);
        $('fuel-label').setAttribute('x', f.x.toFixed(1));
        $('fuel-label').setAttribute('y', f.y.toFixed(1));
        $('eng-label').setAttribute('x', e.x.toFixed(1));
        $('eng-label').setAttribute('y', e.y.toFixed(1));
    })();

    (function ticks() {
        var g = $('ticks'), NS = 'http://www.w3.org/2000/svg';
        for (var i = 0; i <= 12; i++) {
            var deg = RPM_START + (RPM_SWEEP / 12) * i;
            var major = i % 3 === 0;
            var a = polar(major ? R_TICK_IN : R_TICK_IN + 4, deg);
            var b = polar(R_TICK_OUT, deg);
            var line = document.createElementNS(NS, 'line');
            line.setAttribute('x1', a.x.toFixed(2));
            line.setAttribute('y1', a.y.toFixed(2));
            line.setAttribute('x2', b.x.toFixed(2));
            line.setAttribute('y2', b.y.toFixed(2));
            if (major) line.setAttribute('class', 'major');
            g.appendChild(line);
        }
    })();

    // Dash lengths, measured after the paths exist.
    function prime(path) {
        var len = path.getTotalLength();
        path.style.strokeDasharray = len;
        path.style.strokeDashoffset = len;
        return len;
    }
    var LEN = {
        rpm: prime(el.rpmFill),
        fuel: prime(el.fuelFill),
        eng: prime(el.engFill)
    };

    function clamp01(n) {
        if (typeof n !== 'number' || isNaN(n)) return 0;
        return n < 0 ? 0 : n > 1 ? 1 : n;
    }

    function setArc(path, len, value, lowAt) {
        var v = clamp01(value);
        path.style.strokeDashoffset = len * (1 - v);
        if (lowAt !== undefined) path.classList.toggle('low', v <= lowAt);
    }

    // ---------- audio ----------

    var sounds = {
        click: new Audio('audio/seatbeltclick.ogg'),
        alarm: new Audio('audio/seatbeltalarm.ogg')
    };
    sounds.alarm.loop = true;
    for (var k in sounds) { sounds[k].preload = 'auto'; sounds[k].load(); }

    function play(sound, volume, fallbackVol) {
        sound.volume = clamp01(typeof volume === 'number' ? volume : fallbackVol);
        var p = sound.play();
        if (p && p.catch) {
            p.catch(function (err) {
                post('log', { message: 'audio blocked: ' + (err && err.name) });
                note('Audio playback was refused: ' + (err && err.name));
            });
        }
    }

    // One-shots play on a clone. Reusing the same element only fires reliably
    // the first time -- once it has played through, seeking it back to 0 and
    // calling play() again is unreliable in CEF, which is why the click worked
    // exactly once per session.
    function playClick(volume) {
        var shot = sounds.click.cloneNode(true);
        play(shot, volume, 0.5);
    }

    function setAlarm(on, volume) {
        if (on) {
            play(sounds.alarm, volume, 0.35);
        } else {
            sounds.alarm.pause();
            sounds.alarm.currentTime = 0;
        }
        el.belt.classList.toggle('warn', !!on);
    }

    function note(text) {
        $('audio-note').textContent = text || '';
    }

    // ---------- hud update ----------

    function toggle(node, on) { node.classList.toggle('on', !!on); }

    // Bit order matches DOOR_BITS in client/vehicle.lua.
    var DOOR_PANELS = ['fl', 'fr', 'rl', 'rr', 'hood', 'boot'];
    var doorBits = null;

    function setDoors(bits) {
        bits = bits || 0;
        if (bits === doorBits) return;   // this arrives every tick; most are the same
        doorBits = bits;

        for (var i = 0; i < DOOR_PANELS.length; i++) {
            el.doors.classList.toggle('open-' + DOOR_PANELS[i], (bits & (1 << i)) !== 0);
        }
        toggle(el.doors, bits !== 0);
    }

    // Pixels of horizon travel per degree of pitch. The ladder marks are drawn
    // at 16 and 32, so at this scale they land on 10 and 20 degrees.
    var PITCH_PX = 1.6;

    function clampNum(n, lo, hi) {
        if (typeof n !== 'number' || isNaN(n)) return 0;
        return n < lo ? lo : n > hi ? hi : n;
    }

    function setAircraft(d) {
        el.alt.textContent = d.alt != null ? d.alt : 0;
        if (d.altUnit) el.altUnit.textContent = d.altUnit;

        // The instrument banks against the aircraft -- roll right and the
        // horizon tips left -- which is why this is negated.
        var roll = clampNum(d.roll, -180, 180);
        var pitch = clampNum(d.pitch, -90, 90);
        el.horizon.setAttribute('transform',
            'translate(120,120) rotate(' + (-roll).toFixed(1) + ') ' +
            'translate(0,' + (pitch * PITCH_PX).toFixed(1) + ')');

        // Helicopters have no gear to raise, so Lua leaves gearHas unset and
        // the lamp goes away entirely rather than sitting dark and meaningless.
        el.landingGear.style.display = d.gearHas ? '' : 'none';
        toggle(el.landingGear, d.gearDown);
        el.landingGear.classList.toggle('warn', !!d.gearMoving);
    }

    function update(d) {
        // Swaps the car tell-tales for the anchor and drops the gear pill; see
        // the boat rules in style.css.
        hud.classList.toggle('boat', !!d.boat);
        hud.classList.toggle('air', !!d.air);
        if (d.air) setAircraft(d);

        el.speed.textContent = d.speed != null ? d.speed : 0;
        if (d.unit) el.unit.textContent = d.unit;
        el.gear.textContent = d.gear != null ? d.gear : 'N';

        var rpm = clamp01(d.rpm);
        setArc(el.rpmFill, LEN.rpm, rpm);
        gauge.classList.toggle('redline', rpm >= 0.97);

        setArc(el.fuelFill, LEN.fuel, d.fuel, 0.15);
        setArc(el.engFill, LEN.eng, d.engine, 0.3);

        toggle(el.lights, d.lights && d.lights !== 'off');
        el.lights.classList.toggle('beam', d.lights === 'high');

        el.belt.style.display = d.beltEnabled === false ? 'none' : '';
        toggle(el.belt, d.belt);

        toggle(el.brake, d.handbrake);
        toggle(el.anchor, d.anchored);

        setDoors(d.doors);

        // Blinks below the critical threshold, the way the belt lamp does
        // while the alarm is sounding.
        toggle(el.engine, d.engineWarn);
        el.engine.classList.toggle('warn', !!d.engineCritical);

        // The blink phase is driven by the game clock, not CSS, so the arrows
        // stay in step with the vehicle's own indicator lamps.
        var lit = d.blink !== false;
        var left = d.indicator === 'left' || d.indicator === 'hazard';
        var right = d.indicator === 'right' || d.indicator === 'hazard';
        toggle(el.indLeft, left && lit);
        toggle(el.indRight, right && lit);
    }

    // ---------- player hud ----------

    var playerHud = $('player-hud');
    var POD_R = 17;
    var POD_LEN = 2 * Math.PI * POD_R;

    var pods = {};
    ['voice', 'health', 'armour', 'stamina', 'breath'].forEach(function (name) {
        var node = $('pod-' + name);
        var ring = node.querySelector('.pod-value');
        ring.style.strokeDasharray = POD_LEN;
        ring.style.strokeDashoffset = POD_LEN;
        pods[name] = { node: node, ring: ring };
    });

    // ---------- interaction prompt ----------

    function setPrompt(d) {
        var node = $('prompt');

        // The toast stack lives in the same corner, so it moves down while a
        // prompt is up.
        $('toasts').classList.toggle('below-prompt', !!d.show);

        if (!d.show) {
            node.classList.add('hidden');
            return;
        }

        node.classList.remove('hidden');
        $('prompt-key').textContent = d.key || '';
        $('prompt-text').textContent = d.text || '';

        var bar = $('prompt-bar');
        var has = typeof d.progress === 'number';
        bar.classList.toggle('hidden', !has);
        if (has) $('prompt-fill').style.width = (clamp01(d.progress) * 100) + '%';
    }

    function setPod(name, value, lowAt) {
        var pod = pods[name];
        var v = clamp01(value);
        pod.ring.style.strokeDashoffset = POD_LEN * (1 - v);
        pod.node.classList.toggle('active', v > 0);
        if (lowAt !== undefined) pod.ring.classList.toggle('low', v > 0 && v <= lowAt);
    }

    function updatePlayer(d) {
        setPod('health', d.health, 0.25);
        setPod('armour', d.armour);
        setPod('stamina', d.stamina);

        // Breath only matters underwater, so the pod appears when it does.
        pods.breath.node.classList.toggle('hidden', !d.swimming);
        if (d.swimming) setPod('breath', d.underwater, 0.3);

        // Voice is on/off, so the ring is either full or empty.
        setPod('voice', d.voice ? 1 : 0);

        $('street').textContent = d.street || ' ';
        $('zone').textContent = d.zone || ' ';
        $('compass').textContent = d.compass || 'N';
        $('bearing').textContent = ('00' + (d.bearing || 0)).slice(-3) + '°';
        $('clock').textContent = d.time || '00:00';
    }

    // ---------- weapon ----------

    var WEAPON_KINDS = ['pistol', 'smg', 'rifle', 'shotgun', 'sniper',
                        'heavy', 'thrown', 'melee'];

    // Tracked so closing the settings panel can put the pod back to whatever
    // is actually in hand, rather than leaving the preview up.
    var weaponShown = false;

    function setWeapon(d) {
        var node = $('weapon');
        var editing = node.classList.contains('draggable');
        weaponShown = !!d.show;

        if (!d.show) {
            // While /hud is open the pod stays put so it can be dragged, even
            // if you're unarmed.
            if (!editing) node.classList.add('hidden');
            return;
        }

        var kind = WEAPON_KINDS.indexOf(d.kind) === -1 ? 'pistol' : d.kind;
        WEAPON_KINDS.forEach(function (name) {
            node.classList.toggle('kind-' + name, name === kind);
        });

        // Thrown weapons carry one count, so the reserve half is dropped
        // rather than shown as an empty "/0".
        node.classList.toggle('single', d.reserve == null);

        $('ammo').classList.toggle('hidden', !d.showAmmo);
        if (d.showAmmo) {
            $('ammo-clip').textContent = d.clip != null ? d.clip : 0;
            $('ammo-reserve').textContent = d.reserve != null ? d.reserve : 0;
        }

        node.classList.remove('hidden');
    }

    // ---------- speed limit ----------

    // Kept so the flash can be switched on mid-drive and pick up straight away
    // instead of waiting for the next limit change to come down from Lua.
    var limitOver = false;

    function setLimit(d) {
        var node = $('limit');

        if (!d.show) {
            node.classList.add('hidden');
            return;
        }

        limitOver = !!d.over;
        $('limit-val').textContent = d.value != null ? d.value : 0;
        node.classList.toggle('over', limitOver && settings.limitFlash);
        node.classList.remove('hidden');
    }

    // ---------- toasts ----------

    var TOAST_MS = 5000;
    var toastBox = $('toasts');

    function drop(node) {
        if (node.parentNode) node.parentNode.removeChild(node);
    }

    function dismiss(node) {
        if (node.dataset.going) return;
        node.dataset.going = '1';
        node.classList.add('out');

        // animationend from the life-bar child bubbles up here too, so the
        // handler checks the target before removing anything.
        node.addEventListener('animationend', function (e) {
            if (e.target === node) drop(node);
        });

        // If the animation never fires (element hidden, CEF throttling the
        // page), the node would otherwise sit in the DOM forever.
        setTimeout(function () { drop(node); }, 600);
    }

    function toast(title, body, ms) {
        var life = ms || TOAST_MS;

        var node = document.createElement('div');
        node.className = 'toast';
        node.innerHTML =
            '<div class="toast-title"></div>' +
            '<div class="toast-body"></div>' +
            '<div class="toast-life"></div>';
        node.querySelector('.toast-title').textContent = title || 'HUD';
        node.querySelector('.toast-body').textContent = body || '';
        node.querySelector('.toast-life').style.animationDuration = life + 'ms';

        toastBox.appendChild(node);

        // Anything past the cap is removed outright rather than dismissed:
        // dismiss() only starts an animation, so the node stays in the DOM for
        // another 260ms. Looping on children.length while calling it never
        // terminates -- that lockup is what hung the whole NUI.
        var live = [];
        for (var i = 0; i < toastBox.children.length; i++) {
            if (!toastBox.children[i].dataset.going) live.push(toastBox.children[i]);
        }
        for (var j = 0; j < live.length - 4; j++) {
            drop(live[j]);
        }

        setTimeout(function () { dismiss(node); }, life);
    }

    // ---------- server state ----------

    // What each status row last displayed, so a change can flash and the first
    // payload after a join can't. Keys are added as rows appear rather than
    // listed up front, because the priority rows are built from the server's
    // zone list and there may be one of them or several.
    var shown = {};

    // Re-adding the class in the same frame won't restart a CSS animation --
    // the layout read between the remove and the add is what forces it to.
    function replay(node) {
        node.classList.remove('changed');
        void node.offsetWidth;
        node.classList.add('changed');
    }

    // `id` is the element the text goes in; `wrapId` is the one that carries the
    // lit state and gets flashed. They differ for priority, whose value is a
    // label plus a separately-updated countdown. Either may be an element
    // instead of an id, because the priority rows are built at runtime and
    // never get ids of their own.
    function statusNode(x) {
        return typeof x === 'string' ? $(x) : x;
    }

    function setStatus(key, id, text, active, wrapId) {
        var node = statusNode(id);
        var wrap = wrapId ? statusNode(wrapId) : node;

        node.textContent = text;
        wrap.classList.toggle('active', !!active);

        // First payload after a join is the current state, not a change, so it
        // shouldn't flash the whole panel at the player.
        if (shown[key] !== undefined && shown[key] !== text) {
            replay(wrap);
            replay(wrap.parentNode);
        }
        shown[key] = text;
    }

    // Postal arrives on its own message, not with the rest of the state: it
    // changes as you drive, while priority/AOP/peacetime only change on command.
    var postalShown = false;

    function updatePostal(d) {
        postalShown = !!d.code;

        if (postalShown) {
            $('st-postal').textContent = d.code;
            $('st-postal-dist').textContent =
                d.distance >= 0 ? '(' + d.distance + 'm)' : '';
        }

        $('row-postal').classList.toggle('hidden', !postalShown);

        // Losing the postal can empty the panel, which changes whether the
        // panel itself should be on screen at all.
        applyPanelRows();
    }

    function clock(seconds) {
        var m = Math.floor(seconds / 60);
        var s = seconds % 60;
        return m + ':' + (s < 10 ? '0' + s : s);
    }

    var PRIORITY_LABEL = { none: 'Inactive', hold: 'On Hold', cooldown: 'Cooldown' };

    // ---------- priority rows ----------
    //
    // The server sends a list of priority zones -- one entry on a normal
    // server, one per zone when Config.Priority.dual is on -- and the rows are
    // built from it rather than sitting in the markup, so both cases are the
    // same code path and a server can rename or re-order its zones without
    // anything here knowing about it.

    var priorityRows = {};   // zone id -> { row, label, sub, wrap }
    var prioritySig = '';    // the zone list we last built from

    function titleCase(text) {
        return String(text).toLowerCase().replace(/\b[a-z]/g, function (c) {
            return c.toUpperCase();
        });
    }

    function buildPriorityRows(list) {
        // Rebuilding on every state message would throw away the mid-flight
        // flash animations, so it only happens when the zones themselves
        // change -- a resource restart, or dual being switched on.
        var sig = list.map(function (z) { return z.id + ':' + z.label; }).join('|');
        if (sig === prioritySig) return;
        prioritySig = sig;

        var host = $('priority-rows');
        host.textContent = '';
        priorityRows = {};

        list.forEach(function (zone) {
            var row = document.createElement('div');
            row.className = 'status-row';

            var key = document.createElement('span');
            key.className = 'status-key';
            // Each row still has to say what it is -- a bare "CITY" beside the
            // AOP and peacetime rows doesn't read as a priority at all. The
            // rows are narrow, though, so the second word is abbreviated once
            // there is a zone name in front of it. The label is title-cased on
            // the way in because the config writes it in caps for the toasts,
            // and the other keys in this panel are not shouted.
            key.textContent = list.length > 1
                ? titleCase(zone.label) + ' Prio'
                : 'Priority';

            var wrap = document.createElement('span');
            wrap.className = 'status-val';

            var label = document.createElement('span');

            var sub = document.createElement('span');
            sub.className = 'status-sub';

            wrap.appendChild(label);
            wrap.appendChild(sub);
            row.appendChild(key);
            row.appendChild(wrap);
            host.appendChild(row);

            priorityRows[zone.id] = { row: row, label: label, sub: sub, wrap: wrap };
        });
    }

    function updateState(d) {
        // Anything older than the zone list -- or a server mid-restart -- still
        // gets a row, built from the flat fields that have always been sent.
        var list = d.priorities && d.priorities.length ? d.priorities : [{
            id: 'main',
            label: 'PRIORITY',
            mode: d.priorityMode || (d.priority ? 'active' : 'none'),
            holder: d.priorityHolder,
            cooldown: d.cooldown
        }];

        buildPriorityRows(list);

        list.forEach(function (zone) {
            var row = priorityRows[zone.id];
            if (!row) return;

            var mode = zone.mode || 'none';

            // A running priority shows who holds it -- more use than "Active".
            var label = mode === 'active'
                ? (zone.holder || 'Active')
                : PRIORITY_LABEL[mode];

            setStatus('priority:' + zone.id, row.label, label,
                mode !== 'none', row.wrap);

            // The clock is set outside setStatus on purpose: it changes every
            // second, and putting it through the change detection would leave
            // the row flashing non-stop for the whole cooldown.
            row.sub.textContent =
                (mode === 'cooldown' && zone.cooldown > 0) ? clock(zone.cooldown) : '';
        });

        setStatus('aop', 'st-aop', d.aop || 'None', !!d.aop);
        setStatus('peacetime', 'st-peacetime',
            d.peacetime ? 'Active' : 'Inactive', d.peacetime);
    }

    // The rect is measured from the game's own minimap components and arrives
    // in NUI pixels, so the frame can never drift away from the map.
    function applyMinimap(geo) {
        if (!geo || !geo.width) return;
        var style = playerHud.style;
        style.setProperty('--map-left', Math.round(geo.left) + 'px');
        style.setProperty('--map-top', Math.round(geo.top) + 'px');
        style.setProperty('--map-width', Math.round(geo.width) + 'px');
        style.setProperty('--map-height', Math.round(geo.height) + 'px');
    }

    // Lua scales the rect into whatever the page is actually sized at, so it
    // needs to be told -- on load and whenever the window changes.
    function reportViewport() {
        post('viewport', {
            width: window.innerWidth,
            height: window.innerHeight
        });
    }
    window.addEventListener('resize', reportViewport);

    // ---------- settings ----------

    var panel = $('settings');
    var settings = {
        x: 43.75, y: 73, scale: 1, opacity: 1,
        unit: 'mph', alarmVolume: 0.35, clickVolume: 0.5,
        weaponX: 92.2, weaponY: 86.1, weaponScale: 1,
        mapOffX: 0, mapOffY: 0,
        primaryColour: '#ffffff', accentColour: '#ffffff',
        showPriority: true, showAop: true, showPeacetime: true,
        showPostal: true, showLocation: true, showPods: true,
        showWeapon: true, showLimit: true, limitFlash: false
    };

    var SLIDERS = ['scale', 'opacity', 'alarmVolume', 'clickVolume',
                   'weaponScale', 'mapOffX', 'mapOffY'];

    // Every one of these is a plain on/off switch in the panel, so they share
    // their sync and click handling.
    var TOGGLES = ['showWeapon', 'showPriority', 'showAop', 'showPeacetime',
                   'showPostal', 'showLimit', 'limitFlash', 'showLocation',
                   'showPods'];

    // ---------- colour ----------
    //
    // Kept as hex in settings, because that is what a server would write into
    // config.lua and what a player recognises when they see it. The controls
    // work in HSL instead: three sliders only cover the whole space in that
    // shape, and hue/saturation/brightness is what someone reaching for "make
    // it amber" is actually thinking in.

    var PRESETS = ['#ffffff', '#ff3b30', '#ff9f0a', '#ffd60a',
                   '#32d74b', '#64d2ff', '#0a84ff', '#bf5af2'];

    // key: where the hex lives in settings. prefix: the id stem shared by the
    // three sliders, the chip and the preset strip. cssVar / onVar: the two
    // custom properties the stylesheet reads for this colour.
    var COLOURS = [
        { key: 'primaryColour', prefix: 'primary',
          cssVar: '--primary-rgb', onVar: '--on-primary' },
        { key: 'accentColour', prefix: 'accent',
          cssVar: '--accent-rgb', onVar: '--on-accent' }
    ];

    var root = document.documentElement;

    function hexToRgb(hex) {
        var m = /^#?([0-9a-fA-F]{6})$/.exec(String(hex || ''));
        if (!m) return null;
        var n = parseInt(m[1], 16);
        return [(n >> 16) & 255, (n >> 8) & 255, n & 255];
    }

    function rgbToHex(rgb) {
        var out = '#';
        for (var i = 0; i < 3; i++) {
            out += ('0' + Math.round(rgb[i]).toString(16)).slice(-2);
        }
        return out;
    }

    function hslToRgb(h, s, l) {
        h = ((h % 360) + 360) % 360;
        s /= 100;
        l /= 100;

        var c = (1 - Math.abs(2 * l - 1)) * s;
        var x = c * (1 - Math.abs((h / 60) % 2 - 1));
        var m = l - c / 2;

        var t = h < 60 ? [c, x, 0] : h < 120 ? [x, c, 0] : h < 180 ? [0, c, x]
              : h < 240 ? [0, x, c] : h < 300 ? [x, 0, c] : [c, 0, x];

        return [(t[0] + m) * 255, (t[1] + m) * 255, (t[2] + m) * 255];
    }

    function rgbToHsl(rgb) {
        var r = rgb[0] / 255, g = rgb[1] / 255, b = rgb[2] / 255;
        var max = Math.max(r, g, b), min = Math.min(r, g, b);
        var d = max - min;
        var l = (max + min) / 2;
        var h = 0, s = 0;

        if (d !== 0) {
            s = d / (1 - Math.abs(2 * l - 1));
            if (max === r)      h = 60 * (((g - b) / d) % 6);
            else if (max === g) h = 60 * ((b - r) / d + 2);
            else                h = 60 * ((r - g) / d + 4);
        }

        return [((h % 360) + 360) % 360, s * 100, l * 100];
    }

    // Perceived brightness, the usual 601 weighting. Whatever is drawn *on* a
    // filled block of this colour -- the speed-limit sign's number, the DONE
    // button's label -- has to flip to white once the colour goes dark, or it
    // ends up black on black.
    function inkOn(rgb) {
        var lum = (0.299 * rgb[0] + 0.587 * rgb[1] + 0.114 * rgb[2]) / 255;
        return lum > 0.55 ? '#000000' : '#ffffff';
    }

    function colourOf(c) {
        return hexToRgb(settings[c.key]) || [255, 255, 255];
    }

    function applyColours() {
        COLOURS.forEach(function (c) {
            var rgb = colourOf(c);
            // Bare channels, not a finished colour: the stylesheet takes its
            // own alphas off these for the dim/faint/edge/glow tints.
            root.style.setProperty(c.cssVar, rgb.join(', '));
            root.style.setProperty(c.onVar, inkOn(rgb));
        });
    }

    function colourSliders(c) {
        return [$(c.prefix + 'Hue'), $(c.prefix + 'Sat'), $(c.prefix + 'Level')];
    }

    // Chip and preset ring only. Deliberately does not touch the sliders: a
    // fully desaturated colour has no hue to convert back, so re-deriving the
    // slider positions mid-drag would snap HUE to 0 on every input event and
    // the control would look broken.
    function paintColour(c) {
        var hex = rgbToHex(colourOf(c));
        $(c.prefix + '-chip').style.background = hex;

        var strip = $(c.prefix + '-swatches').children;
        for (var i = 0; i < strip.length; i++) {
            strip[i].classList.toggle('on', strip[i].dataset.hex === hex);
        }
    }

    function syncColours() {
        COLOURS.forEach(function (c) {
            var hsl = rgbToHsl(colourOf(c));
            var sliders = colourSliders(c);
            var names = ['Hue', 'Sat', 'Level'];

            for (var i = 0; i < 3; i++) {
                sliders[i].value = Math.round(hsl[i]);
                $(c.prefix + names[i] + '-val').textContent = sliders[i].value;
            }

            paintColour(c);
        });
    }

    COLOURS.forEach(function (c) {
        var strip = $(c.prefix + '-swatches');

        PRESETS.forEach(function (hex) {
            var swatch = document.createElement('button');
            swatch.className = 'swatch';
            swatch.style.background = hex;
            swatch.dataset.hex = hex;

            swatch.addEventListener('click', function () {
                settings[c.key] = hex;
                // A preset is a jump, not a drag, so the sliders do want
                // moving to wherever it landed.
                syncColours();
                applySettings();
                saveSettings();
            });

            strip.appendChild(swatch);
        });

        colourSliders(c).forEach(function (slider, index) {
            var label = $(c.prefix + ['Hue', 'Sat', 'Level'][index] + '-val');

            slider.addEventListener('input', function () {
                var s = colourSliders(c);
                settings[c.key] = rgbToHex(hslToRgb(
                    parseFloat(s[0].value),
                    parseFloat(s[1].value),
                    parseFloat(s[2].value)));

                label.textContent = Math.round(parseFloat(this.value));
                paintColour(c);
                applySettings();
            });

            slider.addEventListener('change', saveSettings);
        });
    });

    function setOff(node, hide) {
        node.classList.toggle('off', !!hide);
    }

    function applyPanelRows() {
        // One switch covers every priority row: a player who has turned the
        // priority display off doesn't want half of it back because the server
        // runs two.
        setOff($('priority-rows'), !settings.showPriority);
        setOff($('row-aop'), !settings.showAop);
        setOff($('row-peacetime'), !settings.showPeacetime);
        setOff($('row-postal'), !settings.showPostal);

        // With every row switched off the panel would still hold a column of
        // gaps beside the map, so it goes too.
        var any = settings.showPriority || settings.showAop
            || settings.showPeacetime || (settings.showPostal && postalShown);
        setOff($('status-panel'), !any);
    }

    function applySettings() {
        applyColours();

        hud.style.left = settings.x + '%';
        hud.style.top = settings.y + '%';
        hud.style.transform = 'scale(' + settings.scale + ')';
        hud.style.opacity = settings.opacity;

        // The pod carries the dial's opacity too, so the two don't drift apart
        // when someone dims the HUD.
        var pod = $('weapon');
        pod.style.left = settings.weaponX + '%';
        pod.style.top = settings.weaponY + '%';
        pod.style.transform = 'scale(' + settings.weaponScale + ')';
        pod.style.opacity = settings.opacity;

        setOff(pod, !settings.showWeapon);
        setOff($('location'), !settings.showLocation);
        setOff($('pods'), !settings.showPods);
        setOff($('limit'), !settings.showLimit);
        $('limit').classList.toggle('over', limitOver && settings.limitFlash);
        applyPanelRows();
    }

    // The map nudges are whole pixels; everything else is a 0-1 amount.
    function decimals(key) {
        return key.indexOf('mapOff') === 0 ? 0 : 2;
    }

    function syncControls() {
        SLIDERS.forEach(function (key) {
            $(key).value = settings[key];
            $(key + '-val').textContent =
                Number(settings[key]).toFixed(decimals(key));
        });
        TOGGLES.forEach(function (key) {
            $(key).classList.toggle('on', !!settings[key]);
        });
        $('unit-mph').classList.toggle('active', settings.unit === 'mph');
        $('unit-kmh').classList.toggle('active', settings.unit === 'kmh');
        syncColours();
    }

    function saveSettings() {
        post('settings:save', settings);
    }

    SLIDERS.forEach(function (key) {
        $(key).addEventListener('input', function () {
            settings[key] = parseFloat(this.value);
            $(key + '-val').textContent = settings[key].toFixed(decimals(key));
            applySettings();
        });
        $(key).addEventListener('change', saveSettings);
    });

    TOGGLES.forEach(function (key) {
        $(key).addEventListener('click', function () {
            settings[key] = !settings[key];
            syncControls();
            applySettings();
            saveSettings();
        });
    });

    ['mph', 'kmh'].forEach(function (u) {
        $('unit-' + u).addEventListener('click', function () {
            settings.unit = u;
            syncControls();
            saveSettings();
        });
    });

    $('reset').addEventListener('click', function () {
        post('settings:reset', {});
    });

    function close() {
        saveSettings();
        post('settings:close', {});
    }

    $('done').addEventListener('click', close);
    $('close').addEventListener('click', close);

    document.addEventListener('keyup', function (e) {
        if (e.key === 'Escape' && !panel.classList.contains('hidden')) close();
    });

    // ---------- drag to move ----------

    var drag = null;

    // The dial and the weapon pod drag identically; only the pair of settings
    // keys they write differs.
    function draggable(node, xKey, yKey) {
        node.addEventListener('mousedown', function (e) {
            if (!node.classList.contains('draggable')) return;
            var rect = node.getBoundingClientRect();
            drag = {
                xKey: xKey, yKey: yKey,
                dx: e.clientX - rect.left,
                dy: e.clientY - rect.top
            };
            e.preventDefault();
        });
    }

    draggable(hud, 'x', 'y');
    draggable($('weapon'), 'weaponX', 'weaponY');

    document.addEventListener('mousemove', function (e) {
        if (!drag) return;
        var x = (e.clientX - drag.dx) / window.innerWidth * 100;
        var y = (e.clientY - drag.dy) / window.innerHeight * 100;
        settings[drag.xKey] = Math.min(98, Math.max(0, x));
        settings[drag.yKey] = Math.min(96, Math.max(0, y));
        applySettings();
    });

    document.addEventListener('mouseup', function () {
        if (!drag) return;
        drag = null;
        saveSettings();
    });

    function openPanel(incoming) {
        if (incoming) Object.assign(settings, incoming);
        syncControls();
        applySettings();
        panel.classList.remove('hidden');
        hud.classList.add('draggable');
        $('weapon').classList.add('draggable');
        $('map-frame').classList.add('adjust');
        hud.classList.remove('hidden');      // preview while editing
        $('weapon').classList.remove('hidden');
        note('');
    }

    function closePanel() {
        panel.classList.add('hidden');
        hud.classList.remove('draggable');
        $('weapon').classList.remove('draggable');
        $('map-frame').classList.remove('adjust');

        // The pod was force-shown as a preview, so put it back to whatever the
        // player is actually holding. The dial's own visibility comes back down
        // from Lua (HudRefreshVisible), which is why only this one is local.
        $('weapon').classList.toggle('hidden', !weaponShown);
    }

    // ---------- message pump ----------

    window.addEventListener('message', function (event) {
        var data = event.data || {};

        switch (data.action) {
            case 'vehicle':
                update(data);
                break;
            case 'player':
                updatePlayer(data);
                break;
            case 'minimap':
                applyMinimap(data.geo);
                break;
            case 'state':
                updateState(data);
                break;
            case 'postal':
                updatePostal(data);
                break;
            case 'notify':
                toast(data.title, data.message, data.duration);
                break;
            case 'prompt':
                setPrompt(data);
                break;
            case 'weapon':
                setWeapon(data);
                break;
            case 'limit':
                setLimit(data);
                break;
            case 'visible':
                if (!hud.classList.contains('draggable')) {
                    hud.classList.toggle('hidden', !data.value);
                }
                break;
            case 'alarm':
                setAlarm(data.value, data.volume);
                break;
            case 'sound':
                if (data.name === 'seatbeltclick') playClick(data.volume);
                break;
            case 'settings':
                Object.assign(settings, data.settings || {});
                syncControls();
                applySettings();
                break;
            case 'settings:open':
                openPanel(data.settings);
                break;
            case 'settings:close':
                closePanel();
                break;
        }
    });

    applySettings();
    reportViewport();
})();
