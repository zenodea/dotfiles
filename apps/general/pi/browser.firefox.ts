/**
 * Browser - the agent drives a browser of its own (Zen, the Firefox one).
 *
 * /browser turns it on and off; the choice is remembered in <agent dir>/browser.json.
 * While it is on, the status line says "browser" and the agent has the browser_*
 * tools. While the browser is open, a dot breathes next to that word.
 *
 * The browser opens on the first tool call and closes when the session ends or
 * /browser is turned off. Every time, it starts from nothing: a new, empty profile
 * (<agent dir>/browser-profiles/<pi's pid>) that is deleted when it closes. So the
 * agent never sees my everyday browser, is logged in nowhere, and leaves no
 * cookies or history behind; and each pi session has a browser of its own.
 * Every page in it carries the agent's pointer: an arrow in pi's colour that
 * is always there. It floats while idle, on a path that never repeats,
 * and glides to whatever the agent clicks or types into, so I can follow it by
 * eye. It moves like a hand would: further takes longer, the path bends a
 * little, the page scrolls only when the target is out of view, and text
 * arrives as keystrokes.
 * What it downloads goes to <agent dir>/browser-downloads, not my Downloads folder.
 *
 * There is no window to look at: Zen runs without one, and its page is drawn in
 * a terminal pane beside pi (kitty graphics), several times a second while
 * something on it moves. I can use the page there as well: click, type,
 * scroll, go back; the page reacts to my mouse resting on it, and the mouse
 * cursor takes the shape the page asks for. None of that is recorded or shown to the model, so the pane
 * is where I log in when a site needs it. A pane is something every Rex client
 * can show, so the agent can be watched from wherever the session is open.
 * /browser watch switches between that pane and a real window.
 *
 * A model turn takes seconds and the browser takes milliseconds, so the tools
 * are built to need few turns and few tokens: browser_act runs several clicks
 * and keystrokes in one call, answers with only the lines of the page that
 * changed, and waits for exactly as long as the page is busy.
 *
 * Nothing the window does goes unseen. Each browser_* call in the transcript
 * says what happened since the one before it: the page it went to, how many
 * requests went to how many sites, where data was sent, popups, downloads.
 * ctrl+o lists it. Every request, and all the JavaScript the agent ran, is
 * also written to <agent dir>/browser.log, which keeps a week. What goes into
 * a password field is not recorded there.
 *
 * What it can reach is fenced in four ways. It cannot connect to this machine,
 * my home network or my Tailscale network: its one road out is a proxy in this
 * file that refuses those (/browser allow host:port lets one through for the
 * session, for my own dev server). On Linux it runs in a bubblewrap box that
 * holds none of my files and none of my environment. Nothing shaped like a
 * key, and no value of my environment's secrets, is typed, opened or run. And
 * guard.ts sends its three ways of carrying something out (JavaScript, the
 * first visit to a site, long text typed into a page) to the permission
 * judge, yolo or not.
 *
 * Talks WebDriver BiDi to Zen's --remote-debugging-port over a plain
 * WebSocket: no Playwright, no driver, no packages.
 *
 * Not yet: iframes, file uploads, drag and drop, Zen's own UI (workspaces,
 * split view). Logging in: that needs a way to hand the page a password that
 * the model never sees.
 */

import { type ChildProcess, spawn } from "node:child_process";
import { lookup } from "node:dns/promises";
import { createWriteStream, mkdirSync, readdirSync, readFileSync, readlinkSync, rmSync, type WriteStream, writeFileSync } from "node:fs";
import { rm } from "node:fs/promises";
import { type AddressInfo, BlockList, createServer, isIP, type Server, type Socket, connect as tcp } from "node:net";
import { homedir } from "node:os";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { StringEnum } from "@earendil-works/pi-ai";
import { type ExtensionAPI, type ExtensionContext, getAgentDir, type Theme } from "@earendil-works/pi-coding-agent";
import { hyperlink, Text } from "@earendil-works/pi-tui";
import { type Static, type TSchema, Type } from "typebox";

const STATE_FILE = join(getAgentDir(), "browser.json");
// Each pi has its browser's profile in here, under its own process id. It exists only while that browser runs.
const PROFILES = join(getAgentDir(), "browser-profiles");
const PROFILE = join(PROFILES, String(process.pid));
// Zen writes its remote-control address here once it is listening.
const ENDPOINT = join(PROFILE, "WebDriverBiDiServer.json");
const ZEN_APP = process.env.ZEN_APP ?? (process.platform === "darwin" ? "/Applications/Zen.app" : join(homedir(), ".local/opt/zen"));
const ZEN_BIN = join(ZEN_APP, process.platform === "darwin" ? "Contents/MacOS/zen" : "zen");
const DOWNLOADS = join(getAgentDir(), "browser-downloads");
const LOG_FILE = join(getAgentDir(), "browser.log");
// When the log is opened, entries older than LOG_KEEP_DAYS go, and past LOG_MAX_BYTES its older half goes too.
const LOG_KEEP_DAYS = 7;
const LOG_MAX_BYTES = 2_000_000;
// Addresses that are mine and not the web's: this machine, home networks, link-local (where cloud machines
// keep their keys), Tailscale (100.64/10), and their IPv6 kin. The browser does not connect to these.
const LOCAL = new BlockList();
for (const [net, bits] of [["0.0.0.0", 8], ["10.0.0.0", 8], ["100.64.0.0", 10], ["127.0.0.0", 8], ["169.254.0.0", 16], ["172.16.0.0", 12], ["192.168.0.0", 16], ["224.0.0.0", 3]] as const) {
	LOCAL.addSubnet(net, bits, "ipv4");
}
for (const [net, bits] of [["::", 127], ["fc00::", 7], ["fe80::", 10], ["ff00::", 8]] as const) LOCAL.addSubnet(net, bits, "ipv6");
// What a key or token looks like, and the secrets my own environment holds. Nothing containing one is typed, opened or run.
const KEY_SHAPES =
	/sk-[A-Za-z0-9_-]{20,}|gh[pousr]_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{30,}|AKIA[0-9A-Z]{16}|xox[abprs]-[A-Za-z0-9-]{10,}|AIza[0-9A-Za-z_-]{35}|-----BEGIN [A-Z ]*PRIVATE KEY-----|eyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\./;
const ENV_SECRETS = Object.entries(process.env).flatMap(([name, value]) => (/KEY|TOKEN|SECRET|PASSWORD|PASSWD|CREDENTIAL/i.test(name) && value && value.length >= 12 ? [{ name, value }] : []));
// Inside the box, Zen's home folder: empty, and gone with the box.
const BOX_HOME = "/home/agent";
// What the window reports about itself, beyond tabs opening and closing.
const WATCHED = [
	"browsingContext.navigationStarted",
	"browsingContext.domContentLoaded",
	"browsingContext.navigationFailed",
	"browsingContext.userPromptOpened",
	"browsingContext.downloadWillBegin",
	"network.beforeRequestSent",
	"network.responseCompleted",
	"network.fetchError",
	"log.entryAdded",
];
const COMMAND_MS = 30_000;
// After an action: the page counts as settled once nothing has moved for QUIET_MS.
// A page load gets LOAD_MS to produce its DOM, requests the page then makes get FETCH_MS.
const QUIET_MS = 120;
const FETCH_MS = 2500;
const LOAD_MS = 10_000;
// Requests whose answer can change what the page says. Images, styles and fonts are not waited for.
const CONTENT = new Set(["document", "script", ""]);
const MAX_CHARS = 20_000;
const DOT_COLOR = "#ff8a3d";
// One breath of the status line's dot, and how often it is redrawn.
const BREATH_MS = 2400;
const BREATH_STEP_MS = 300;
// The page's pointer: how long a move takes (a short hop, the longest trip, and what each pixel
// in between adds), and how long typing into one field may take to look typed, not pasted.
// Every step waits for its move, so these are also what the visuals cost.
const GLIDE = { min: 130, max: 340, perPixel: 0.22 };
const TYPING_MS = 150;
// The pointer: its width on the page, and where its tip waits before the agent's first move.
const POINTER_PX = 32;
// Its float: three waves each for sideways, up-and-down and tilt, as [length in ms, size in px or degrees, shift].
// The lengths share no rhythm, so the path does not come round again the way a looped animation's does.
const DRIFT = {
	x: [[700, 1.4, 0], [1130, 1.0, 2], [1870, 0.7, 4]],
	y: [[820, 2.4, 1], [1310, 1.6, 3], [2130, 1.0, 5]],
	turn: [[930, 2.2, 0.5], [1490, 1.4, 2.5], [2410, 0.8, 4.5]],
};
// The browser is handed the float a stretch at a time, as points `step` ms apart; a float that starts swells from nothing over `swell` ms.
const FLOAT = { span: 12_000, step: 120, swell: 1500 };
const REST: [number, number] = [30, 30];
// /browser watch: the page drawn in a terminal pane. The pane runs WATCH_VIEWER, which only passes bytes
// between its terminal and WATCH_SOCKET: what it shows and what I do in it are both handled here.
const WATCH_SOCKET = join(getAgentDir(), `browser-watch-${process.pid}.sock`);
const WATCH_VIEWER = join(getAgentDir(), "browser-watch.mjs");
// How often the pane is redrawn: while the picture keeps changing or somebody just did something (and for BUSY_MS after), and while nothing is.
const FRAME_MS = 40;
const IDLE_FRAME_MS = 250;
const BUSY_MS = 1500;
// The page is laid out at least this wide, so a narrow pane still gets a site's desktop version.
const PAGE_MIN_WIDTH = 1000;
// One notch of the wheel in the pane, as Zen is told it (it moves the page about twice as far).
const WHEEL_PX = 60;
// Clicking a pane to put the keyboard in it also clicks what is under the mouse: a click this soon after is not passed on.
const FOCUS_CLICK_MS = 150;
// In the pane, the pointer comes to rest after this long with nothing to do, so that a page at rest is a picture that stays the same.
const DOZE_MS = 6000;
// The scripts below run in their own JavaScript world: they share the page's DOM but not its globals.
const SANDBOX = "pi";

// Written to the profile's user.js on every start, so this is the place to change them.
// A new profile would otherwise open on Zen's welcome tour, and a killed one on "restore session?".
const prefs = (proxyPort: number) =>
	Object.entries({
		"zen.welcome-screen.seen": true,
		"browser.sessionstore.resume_from_crash": false,
		// 2: save into browser.download.dir, without asking.
		"browser.download.folderList": 2,
		"browser.download.dir": DOWNLOADS,
		"browser.download.useDownloadDir": true,
		// Everything goes out through the proxy in this file, names unresolved, this machine's own addresses included.
		"network.proxy.type": 1,
		"network.proxy.socks": "127.0.0.1",
		"network.proxy.socks_port": proxyPort,
		"network.proxy.socks_version": 5,
		"network.proxy.socks_remote_dns": true,
		"network.proxy.no_proxies_on": "",
		"network.proxy.allow_hijacking_localhost": true,
		// The roads that would go around a proxy: calls between browsers, and name lookups of Zen's own.
		"media.peerconnection.enabled": false,
		"network.dns.disablePrefetch": true,
		"network.trr.mode": 5,
	})
		.map(([name, value]) => `user_pref(${JSON.stringify(name)}, ${JSON.stringify(value)});\n`)
		.join("");

// pointerAt(x, y): pi's pointer on this page, made with its tip at (x, y) if the page has none yet.
// It lives in a shadow tree of its own, where the page's style sheets do not reach: a page that
// resizes every svg or animates every div would otherwise bend it. Nested boxes, each moved by one
// thing: sideways travel, downwards travel, the float, the press of a click. Built with DOM calls
// and the CSSOM only, which a strict CSP allows. Returns its handle: at (where the tip is), the
// boxes, float() and still(ms).
const POINTER = `const pointerAt = (x, y) => {
		if (!document.getElementById("pi-browser-pointer") && document.documentElement && window.top === window) {
			const make = (tag, attrs, css) => {
				const node = document.createElementNS("http://www.w3.org/2000/svg", tag);
				for (const name in attrs) node.setAttribute(name, attrs[name]);
				if (css) node.style.cssText = css;
				return node;
			};
			const box = (css) => {
				const node = document.createElement("div");
				node.style.cssText = "width:0;height:0;" + css;
				return node;
			};
			const host = document.createElement("pi-pointer");
			host.id = "pi-browser-pointer";
			host.style.cssText = "all:initial;position:fixed;top:0;left:0;width:0;height:0;z-index:2147483647;pointer-events:none";
			const across = box("transform:translateX(" + x + "px)");
			const down = box("transform:translateY(" + y + "px)");
			const float = box("");
			const press = box("transform-origin:0 0");
			// An arrow, drawn 64 by 72 with its tip at (8, 3); the margins put that tip on the point.
			const art = make("svg", { viewBox: "0 0 64 72" }, "display:block;width:${POINTER_PX}px;height:${(POINTER_PX * 72) / 64}px;margin:${(-3 * POINTER_PX) / 64}px 0 0 ${(-8 * POINTER_PX) / 64}px;overflow:visible;filter:drop-shadow(0 2px 3px #0007)");
			art.append(make("path", { d: "M8 6 L8 54 Q8 59 12 55.5 L22 46.5 L30.5 64 Q32 67.5 35.5 66 L41 63.5 Q44.5 62 43 58.5 L34.5 41.5 L48.5 41.5 Q53 41.5 49.5 38 L12.5 4 Q8 0.5 8 6 Z", fill: "${DOT_COLOR}", stroke: "white", "stroke-width": 3.5, "stroke-linejoin": "round" }));
			press.append(art);
			float.append(press);
			down.append(float);
			across.append(down);
			host.attachShadow({ mode: "closed" }).append(across);
			document.documentElement.append(host);
			const me = (globalThis.piPointer = { at: [x, y], across, down, press });

			// Where the float has it at clock time t, at a strength from 0 to 1. It is worked out from the
			// clock, not played from a recording, so it carries on unbroken on the next page.
			const DRIFT = ${JSON.stringify(DRIFT)};
			const wave = (t, parts) => parts.reduce((sum, [length, size, shift]) => sum + Math.sin(t / length + shift) * size, 0);
			const drift = (t, strength) => "translate(" + (wave(t, DRIFT.x) * strength).toFixed(2) + "px," + (wave(t, DRIFT.y) * strength).toFixed(2) + "px) rotate(" + (wave(t, DRIFT.turn) * strength).toFixed(2) + "deg)";
			// The next stretch of it, handed to the browser as points to pass through, so it stays smooth while a page is busy.
			let began = 0;
			const stretch = () => {
				const from = Date.now();
				const points = [];
				for (let at = 0; at <= ${FLOAT.span}; at += ${FLOAT.step}) {
					const swell = Math.min(1, (from + at - began) / ${FLOAT.swell});
					points.push({ transform: drift(from + at, swell * swell * (3 - 2 * swell)) });
				}
				me.drift = float.animate(points, { duration: ${FLOAT.span} });
				me.drift.onfinish = stretch;
			};
			// float(): afloat, and (where piDoze says so) at rest again after that long with nothing to do.
			me.float = () => {
				clearTimeout(me.doze);
				if (!me.drift) {
					began = Date.now();
					stretch();
				}
				if (globalThis.piDoze) me.doze = setTimeout(() => me.still(900), globalThis.piDoze);
			};
			// still(ms): eases back onto its tip from wherever the float had it, and stays there.
			me.still = (ms) => {
				clearTimeout(me.doze);
				if (!me.drift) return;
				const now = getComputedStyle(float).transform;
				me.drift.onfinish = null;
				me.drift.cancel();
				me.drift = undefined;
				float.animate({ transform: [now, "none"] }, { duration: ms, easing: "ease-out" });
			};
			me.float();
		}
		return globalThis.piPointer;
	};`;

// What every page gets before its own scripts run: the pointer, where it was on the page before.
// doze: in the pane, how long the pointer floats with nothing to do before it rests; 0 in a window, where it never rests.
const markers = (x: number, y: number, doze: number) => `() => {
	${POINTER}
	const add = () => {
		if (window.top !== window || !document.documentElement) return;
		globalThis.piDoze = ${doze};
		pointerAt(${x}, ${y});
	};
	add();
	document.addEventListener("DOMContentLoaded", add);
}`;

// The mouse cursor a page asks for at (x, y), by its CSS name. "auto" is the page leaving it to the
// browser: a bar where text is typed, an arrow elsewhere.
const CURSOR = `(x, y) => {
	const el = document.elementFromPoint(x, y);
	const asked = el ? getComputedStyle(el).cursor.split(",").pop().trim() : "default";
	if (asked !== "auto") return /^[a-z-]+$/.test(asked) ? asked : "default";
	return el.isContentEditable || (el.matches("input,textarea") && typeof el.selectionStart === "number") ? "text" : "default";
}`;

// Runs beside the browser, given pi's process id, Zen's, the profile and the pane's socket. A pi that
// dies without closing its browser would leave it running where nobody can see it, with its cookies
// on disk: this ends it and deletes them. It leaves by itself once pi has closed the browser.
const WATCHDOG = `const [pi, zen, ...leftovers] = process.argv.slice(1);
const alive = (pid) => {
	try {
		return process.kill(Number(pid), 0);
	} catch {
		return false;
	}
};
setInterval(() => {
	if (alive(pi) && alive(zen)) return;
	if (alive(pi)) process.exit();
	try {
		process.kill(Number(zen), "SIGKILL");
	} catch {}
	setTimeout(() => {
		for (const path of leftovers) require("node:fs").rmSync(path, { recursive: true, force: true, maxRetries: 5, retryDelay: 300 });
		process.exit();
	}, 1000);
}, 2000);`;

// The pane's program, given the socket to join. It puts its terminal back the way it was when the browser, or I, end it.
const VIEWER = `import { connect } from "node:net";
const pipe = connect(process.argv[2]);
const bye = (why) => {
	process.stdout.write("\\x1b]22;\\x07\\x1b[?1003l\\x1b[?1004l\\x1b[?1006l\\x1b[?2048l\\x1b[?25h\\x1b[?1049l" + why);
	process.exit(0);
};
pipe.on("error", () => bye("The agent's browser is not open: it opens on the agent's first browser_ call.\\n"));
pipe.on("close", () => bye(""));
process.stdin.setRawMode(true);
process.stdin.pipe(pipe).pipe(process.stdout);
`;

// The page as text, in document order. Everything that can be clicked or typed
// into gets a number, and the elements are kept in piRefs for the next call.
// An element keeps its number for as long as its page lives, so two snapshots
// of one page can be compared line by line.
const SNAPSHOT = String.raw`(px, py) => {
	${POINTER}
	pointerAt(px, py);
	const INTERACTIVE = "a[href],button,input:not([type=hidden]),select,textarea,summary,[contenteditable=''],[contenteditable=true],[role=button],[role=link],[role=checkbox],[role=radio],[role=tab],[role=menuitem],[role=option],[role=switch],[role=combobox],[role=textbox],[role=searchbox]";
	const BLOCK = /^(P|DIV|LI|TR|H[1-6]|SECTION|ARTICLE|HEADER|FOOTER|MAIN|NAV|ASIDE|UL|OL|TABLE|FORM|BLOCKQUOTE|PRE|DT|DD|FIGCAPTION|BR|HR|DETAILS|FIELDSET|LABEL)$/;
	const ids = (globalThis.piIds ||= new WeakMap());
	const refs = (globalThis.piRefs = new Map());
	const out = [];
	let line = "";
	const squash = (text) => (text || "").replace(/\s+/g, " ").trim();
	const flush = () => {
		const text = squash(line);
		if (text) out.push(text);
		line = "";
	};
	const walk = (node) => {
		if (node.nodeType === 3) line += node.nodeValue;
		if (node.nodeType !== 1) return;
		const el = node;
		const tag = el.tagName.toUpperCase();
		if (/^(SCRIPT|STYLE|NOSCRIPT|TEMPLATE|SVG|HEAD)$/.test(tag) || el.id.startsWith?.("pi-browser-") || el.getAttribute("aria-hidden") === "true") return;
		// display:contents has no box of its own, so checkVisibility calls it hidden.
		if (!el.checkVisibility({ visibilityProperty: true }) && getComputedStyle(el).display !== "contents") return;
		if (tag === "IMG") {
			if (el.alt) line += " [image: " + el.alt + "] ";
			return;
		}
		if (tag === "IFRAME") {
			flush();
			out.push("(iframe, not read: " + el.src + ")");
			return;
		}
		if (el.matches(INTERACTIVE) && !el.disabled) {
			flush();
			let id = ids.get(el);
			if (!id) ids.set(el, (id = globalThis.piNext = (globalThis.piNext || 0) + 1));
			refs.set(id, el);
			const role = el.getAttribute("role") || { A: "link", BUTTON: "button", SUMMARY: "button", SELECT: "select" }[tag] || (/^(checkbox|radio|submit|button|reset|file|range)$/.test(el.type) ? el.type : "textbox");
			const pressable = /^(button|submit|reset)$/.test(role);
			const ticked = /^(checkbox|radio|switch)$/.test(role);
			const name = squash(el.getAttribute("aria-label") || (tag === "SELECT" ? "" : el.innerText) || (pressable && el.value) || el.labels?.[0]?.innerText || el.placeholder || el.title || el.name || el.querySelector("img[alt]")?.alt).slice(0, 100);
			let entry = "[" + id + "] " + role + ' "' + name + '"';
			if (tag === "SELECT") entry += " = " + squash(el.selectedOptions[0]?.text) + " (options: " + [...el.options].slice(0, 12).map((o) => squash(o.text)).join(" | ") + ")";
			else if (ticked) entry += el.checked || el.getAttribute("aria-checked") === "true" ? " (checked)" : "";
			else if (!pressable && typeof el.value === "string" && el.value) entry += el.type === "password" ? " (filled)" : " = " + el.value.slice(0, 80);
			out.push(entry);
			return;
		}
		// A label's text is already the name of its field; saying it twice costs tokens.
		if (tag === "LABEL" && el.control?.checkVisibility()) {
			flush();
			for (const field of el.querySelectorAll(INTERACTIVE)) walk(field);
			return;
		}
		const block = BLOCK.test(tag);
		if (block) flush();
		if (/^H[1-6]$/.test(tag)) line = "#".repeat(Number(tag[1])) + " ";
		if (tag === "LI") line = "- ";
		const slotted = tag === "SLOT" ? el.assignedNodes() : [];
		for (const child of slotted.length ? slotted : (el.shadowRoot || el).childNodes) walk(child);
		if (block) flush();
	};
	if (document.body) walk(document.body);
	flush();
	return "# " + document.title + "\n" + location.href + "\n\n" + out.join("\n");
}`;

// Shared start of the two scripts that act on a numbered element.
const REF = `const el = globalThis.piRefs?.get(n);
	if (!el?.isConnected) throw new Error("No element " + n + " on this page: take a new browser_snapshot");`;

// Brings the element into view and moves pi's pointer onto it, before anything is done to it.
// (fromX, fromY): where to draw the pointer if this page somehow has none. Leaves x, y: where it is now, and me: its handle.
const POINT = `${POINTER}
	let box = el.getBoundingClientRect();
	const out = () => box.top + box.height / 2 < 40 || box.top + box.height / 2 > innerHeight - 40 || box.left + box.width / 2 < 0 || box.left + box.width / 2 > innerWidth;
	// A target already in view stays where it is: a page that recentres on every step is hard to watch.
	if (out()) {
		const seen = document.visibilityState === "visible";
		el.scrollIntoView({ block: "center", inline: "nearest", behavior: seen ? "smooth" : "instant" });
		// Wait for the scroll to end; it may also never start, when the page is already as far as it goes.
		if (seen) await new Promise((done) => {
			let moving = false;
			addEventListener("scroll", () => (moving = true), { once: true, capture: true });
			addEventListener("scrollend", done, { once: true, capture: true });
			setTimeout(() => moving || done(), 120);
			setTimeout(done, 900);
		});
		box = el.getBoundingClientRect();
	}
	const x = Math.round(Math.min(Math.max(box.left + box.width / 2, 0), innerWidth - 1));
	const y = Math.round(Math.min(Math.max(box.top + box.height / 2, 0), innerHeight - 1));
	const me = pointerAt(fromX, fromY);
	const [wasX, wasY] = me.at;
	const far = Math.hypot(x - wasX, y - wasY);
	// It stops floating, so its tip lands exactly on the point.
	clearTimeout(me.resume);
	me.still(160);
	if (far > 1) {
		// Sideways and downwards run on different curves, which bends the path the way a hand's does.
		const duration = Math.round(Math.min(Math.max(${GLIDE.min} + far * ${GLIDE.perPixel}, ${GLIDE.min}), ${GLIDE.max}));
		const glide = me.across.animate({ transform: ["translateX(" + wasX + "px)", "translateX(" + x + "px)"] }, { duration, easing: "cubic-bezier(.25,.1,.25,1)" });
		me.down.animate({ transform: ["translateY(" + wasY + "px)", "translateY(" + y + "px)"] }, { duration, easing: "cubic-bezier(.5,0,.3,1)" });
		me.across.style.transform = "translateX(" + x + "px)";
		me.down.style.transform = "translateY(" + y + "px)";
		me.at = [x, y];
		// The timeout is for a tab in the background, where animations stand still.
		await Promise.race([glide.finished, new Promise((done) => setTimeout(done, duration + 80))]);
	}
	me.resume = setTimeout(me.float, 700);`;

// The pointer squashes as it presses, and a soft disc spreads from its tip.
const PRESS = `me.press.animate({ transform: ["scale(1)", "scale(0.78,0.86)", "scale(1.07,1.03)", "scale(1)"] }, { duration: 300, easing: "ease-out" });
	const ring = document.createElement("div");
	ring.id = "pi-browser-ripple";
	ring.style.cssText = "position:fixed;left:" + (x - 16) + "px;top:" + (y - 16) + "px;width:32px;height:32px;border-radius:50%;background:${DOT_COLOR}66;z-index:2147483646;pointer-events:none";
	document.documentElement.append(ring);
	ring.animate({ transform: ["scale(0.2)", "scale(1.5)"], opacity: [0.8, 0] }, { duration: 420, easing: "ease-out" }).finished.then(() => ring.remove(), () => ring.remove());
	setTimeout(() => ring.remove(), 1500);`;

const TARGET = `async (n, fromX, fromY) => {
	${REF}
	${POINT}
	${PRESS}
	return [el, x, y];
}`;

// Gets a field ready to be typed over. A <select> can't be typed into, so its option is picked here instead.
const FOCUS = `async (n, text, fromX, fromY) => {
	${REF}
	${POINT}
	// The field it is about to fill glows for a moment.
	el.animate({ boxShadow: ["0 0 0 3px ${DOT_COLOR}99", "0 0 0 3px ${DOT_COLOR}00"] }, { duration: 900, easing: "ease-out" });
	if (el.tagName === "SELECT") {
		const option = [...el.options].find((o) => o.text.trim() === text || o.value === text);
		if (!option) throw new Error("No such option. Choices: " + [...el.options].map((o) => o.text.trim()).join(" | "));
		el.value = option.value;
		el.dispatchEvent(new Event("input", { bubbles: true }));
		el.dispatchEvent(new Event("change", { bubbles: true }));
		return ["picked", x, y, false];
	}
	el.focus();
	if (el.select) el.select();
	else getSelection().selectAllChildren(el);
	return ["focused", x, y, el.type === "password"];
}`;

// WebDriver's codes for the keys that are not characters.
const ENTER = "\uE007";
const KEYS: Record<string, string> = { "\n": ENTER, "\t": "\uE004" };
const DELETE = "\uE017";
const [SHIFT, CONTROL, ALT] = ["\uE008", "\uE009", "\uE00A"];
// The keys of the pane that are not characters: as a terminal sends them, and as WebDriver names them.
const PANE_KEYS: Record<string, string> = {
	"\r": ENTER,
	"\n": ENTER,
	"\t": "\uE004",
	"\x7f": "\uE003",
	"\b": "\uE003",
	"\x1b": "\uE00C",
	"\x1b[A": "\uE013",
	"\x1b[B": "\uE015",
	"\x1b[C": "\uE014",
	"\x1b[D": "\uE012",
	"\x1b[H": "\uE011",
	"\x1b[F": "\uE010",
	"\x1b[5~": "\uE00E",
	"\x1b[6~": "\uE00F",
	"\x1b[3~": DELETE,
};

type Link = { send: (method: string, params?: object, signal?: AbortSignal) => Promise<any>; close: () => void; alive: () => boolean };
// One thing the window did. "request" carries what is needed to group it; the rest are just text.
type Seen = { kind: "opened" | "request" | "failed" | "error" | "popup" | "download"; text: string; host?: string; sends?: boolean };
// What happened between two browser_* calls, already counted and trimmed for the transcript.
type Activity = { opened?: string; requests: number; sites: [string, number][]; sent: string[]; failed: string[]; errors: string[]; popups: string[]; downloads: string[] };
type Result = { content: ({ type: "text"; text: string } | { type: "image"; data: string; mimeType: string })[]; details: { chars?: number; activity?: Activity } };

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));

function clip(text: string): string {
	return text.length <= MAX_CHARS ? text : `${text.slice(0, MAX_CHARS)}\n\n[… cut at ${MAX_CHARS} of ${text.length} characters]`;
}

// "shop.example.com/cart": a URL without its scheme or query, short enough for one line.
function brief(url: string): string {
	try {
		const { host, pathname } = new URL(url);
		const short = host + (pathname === "/" ? "" : pathname);
		return short.length > 70 ? `${short.slice(0, 69)}…` : short;
	} catch {
		return url.slice(0, 70);
	}
}

const tilde = (path: string) => path.replace(homedir(), "~");

// What is new in a page since it was last read: the new lines, each run led by the
// unchanged line above it, then the lines that went away. undefined when so much
// changed that the whole page reads better.
function changes(before: string[], after: string[]): string | undefined {
	const left = new Map<string, number>();
	for (const line of before) left.set(line, (left.get(line) ?? 0) + 1);
	const fresh = after.map((line) => {
		const had = left.get(line) ?? 0;
		if (had) left.set(line, had - 1);
		return !had;
	});
	// A numbered element whose line changed shows up as new; its old line would only say it twice.
	const renewed = new Set(after.filter((_line, i) => fresh[i]).map((line) => /^\[\d+\]/.exec(line)?.[0]));
	const gone = [...left].flatMap(([line, times]) => Array<string>(times).fill(line)).filter((line) => !renewed.has(/^\[\d+\]/.exec(line)?.[0] ?? line));
	const added = fresh.filter(Boolean).length;
	if (!added && !gone.length) return "Nothing on the page changed.";
	if (added > after.length / 2) return undefined;
	const out = ["Changed since you last read this page (the rest is as it was):"];
	after.forEach((line, i) => {
		if (!fresh[i]) return;
		if (i && !fresh[i - 1]) out.push(`  ${after[i - 1]}`);
		out.push(`+ ${line}`);
	});
	for (const line of gone.slice(0, 40)) out.push(`- ${line}`);
	return out.join("\n");
}

const size = (bytes: number) => (bytes < 1000 ? `${bytes} B` : `${(bytes / 1000).toFixed(1)} kB`);

function summarize(seen: Seen[]): Activity | undefined {
	if (!seen.length) return undefined;
	const sites = new Map<string, number>();
	for (const item of seen) if (item.host) sites.set(item.host, (sites.get(item.host) ?? 0) + 1);
	// Enough to read, not enough to bloat the session file; browser.log has the rest.
	const texts = (kind: Seen["kind"], only?: (item: Seen) => boolean) => seen.filter((item) => item.kind === kind && (!only || only(item))).map((item) => item.text).slice(0, 20);
	return {
		opened: texts("opened").at(-1),
		requests: seen.filter((item) => item.kind === "request").length,
		sites: [...sites].sort((a, b) => b[1] - a[1]).slice(0, 20),
		sent: texts("request", (item) => item.sends === true),
		failed: texts("failed"),
		errors: texts("error"),
		popups: texts("popup"),
		downloads: texts("download"),
	};
}

const textResult = (text: string): Result => ({ content: [{ type: "text", text: clip(text) }], details: { chars: text.length } });

// BiDi describes values as { type, value } trees; this turns one back into plain data.
function plain(remote: any): unknown {
	if (remote.type === "array" || remote.type === "set" || remote.type === "nodelist") return (remote.value ?? []).map(plain);
	if (remote.type === "object" || remote.type === "map") {
		return Object.fromEntries((remote.value ?? []).map(([key, value]: [any, any]) => [typeof key === "string" ? key : String(plain(key)), plain(value)]));
	}
	if (remote.type === "undefined" || remote.type === "null") return null;
	return "value" in remote ? remote.value : `[${remote.type}]`;
}

// Where a name leads, and whether any of that is LOCAL.
async function whereIs(host: string): Promise<{ name: string; addresses: string[]; local: boolean }> {
	const name = host.replace(/^\[|\]$/g, "").toLowerCase();
	const found = isIP(name) ? [{ address: name, family: isIP(name) }] : await lookup(name, { all: true });
	return { name, addresses: found.map(({ address }) => address), local: found.some(({ address, family }) => LOCAL.check(address, family === 6 ? "ipv6" : "ipv4")) };
}

// The browser's one road out: a SOCKS5 proxy in this process. It looks every name up itself and connects to
// the address it checked, so a page cannot show one address to the check and use another for the connection.
// `allowed`: the host:port pairs I let through although they are local. `refused`: told about each one that is not.
function openProxy(allowed: Set<string>, refused: (where: string) => void): Promise<Server> {
	const server = createServer((client) => {
		client.on("error", () => {});
		// First a greeting (answered: no password needed), then the one request: 5, 1 for "connect", 0, the kind of address, the address, the port.
		client.once("data", (hello) => {
			if (hello[0] !== 5) return client.destroy();
			client.write(Buffer.from([5, 0]));
			client.once("data", async (ask) => {
				const answer = (code: number) => client.write(Buffer.from([5, code, 0, 1, 0, 0, 0, 0, 0, 0]));
				try {
					const kind = ask[3];
					const end = kind === 3 ? 5 + (ask[4] ?? 0) : kind === 4 ? 20 : 8;
					const host = kind === 3 ? ask.toString("latin1", 5, end) : kind === 4 ? (ask.toString("hex", 4, 20).match(/.{4}/g) ?? []).join(":") : ask.subarray(4, 8).join(".");
					const port = ask.readUInt16BE(end);
					if (ask[1] !== 1) throw new Error("only connections are carried");
					const { name, addresses, local } = await whereIs(host);
					if (local && !allowed.has(`${name}:${port}`)) {
						refused(`${name}:${port}`);
						answer(2);
						return client.end();
					}
					// A name can have several addresses, and the first need not answer.
					const out = await new Promise<Socket>((resolve, reject) => {
						const next = (at: number) => {
							const socket = tcp(port, addresses[at] ?? "");
							socket.once("error", (error) => (at + 1 < addresses.length ? next(at + 1) : reject(error)));
							socket.once("connect", () => {
								socket.removeAllListeners("error");
								resolve(socket);
							});
						};
						next(0);
					});
					out.on("error", () => client.destroy());
					out.on("close", () => client.destroy());
					client.on("close", () => out.destroy());
					answer(0);
					client.pipe(out).pipe(client);
				} catch {
					answer(4);
					client.end();
				}
			});
		});
	});
	return new Promise((resolve, reject) => server.once("error", reject).listen(0, "127.0.0.1", () => resolve(server)));
}

// How Zen is started. On Linux, inside a bubblewrap box: its own process list, none of my environment (so none
// of my keys), and a file system that holds the system's programs, Zen, its profile and its downloads, and
// nothing else of mine. A page that breaks out of the browser finds no home folder there. The network is
// shared, because the proxy and pi's own line to Zen are on it. macOS has nothing as simple: there Zen runs as me.
function boxed(args: string[], headless: boolean): { command: string; args: string[]; env: NodeJS.ProcessEnv } {
	const shown = headless ? { MOZ_HEADLESS: "1" } : {};
	if (process.platform !== "linux") return { command: ZEN_BIN, args, env: { ...process.env, ...shown } };
	const box = ["--unshare-all", "--share-net", "--die-with-parent", "--new-session", "--clearenv", "--proc", "/proc", "--dev", "/dev", "--tmpfs", "/tmp", "--dir", BOX_HOME, "--ro-bind", "/usr", "/usr"];
	// /bin, /lib and their kin are links into /usr on most systems; where they are folders, they come along as they are.
	for (const name of ["bin", "sbin", "lib", "lib32", "lib64"]) {
		try {
			box.push("--symlink", readlinkSync(`/${name}`), `/${name}`);
		} catch {
			box.push("--ro-bind-try", `/${name}`, `/${name}`);
		}
	}
	for (const path of ["/etc/fonts", "/etc/ssl", "/etc/ca-certificates", "/etc/localtime"]) box.push("--ro-bind-try", path, path);
	box.push("--ro-bind", ZEN_APP, ZEN_APP, "--bind", PROFILE, PROFILE, "--bind", DOWNLOADS, DOWNLOADS);
	const env: Record<string, string> = { HOME: BOX_HOME, PATH: "/usr/bin:/bin", LANG: process.env.LANG ?? "C.UTF-8", ...shown };
	// A real window needs the desktop's socket, and nothing else of the desktop.
	const { XDG_RUNTIME_DIR, WAYLAND_DISPLAY } = process.env;
	if (!headless && XDG_RUNTIME_DIR && WAYLAND_DISPLAY) {
		box.push("--ro-bind", join(XDG_RUNTIME_DIR, WAYLAND_DISPLAY), join(XDG_RUNTIME_DIR, WAYLAND_DISPLAY));
		Object.assign(env, { XDG_RUNTIME_DIR, WAYLAND_DISPLAY });
	}
	for (const [name, value] of Object.entries(env)) box.push("--setenv", name, value);
	return { command: "bwrap", args: [...box, ZEN_BIN, ...args], env: process.env };
}

// Stops anything that carries a secret before it reaches the browser. A tripwire for the obvious case, not a filter: a key cut in two passes.
function noSecret(text: string) {
	let plain = text;
	try {
		plain = decodeURIComponent(text);
	} catch {
		// Not an encoded address: checked as it is.
	}
	const held = ENV_SECRETS.find(({ value }) => text.includes(value) || plain.includes(value));
	const what = held ? `the value of $${held.name}` : KEY_SHAPES.test(text) || KEY_SHAPES.test(plain) ? "something shaped like a key or token" : undefined;
	if (what) throw new Error(`Not sent: this contains ${what}. Secrets do not go into the browser.`);
}

// One WebSocket: commands go out with an id and their replies come back under it; events have no id.
function connect(url: string, onEvent: (method: string, params: any) => void): Promise<Link> {
	return new Promise((resolve, reject) => {
		const ws = new WebSocket(url);
		const pending = new Map<number, { resolve: (value: any) => void; reject: (error: Error) => void }>();
		let lastId = 0;
		ws.onerror = () => reject(new Error(`cannot reach Zen at ${url}`));
		ws.onclose = () => {
			for (const waiter of pending.values()) waiter.reject(new Error("the browser closed"));
			pending.clear();
		};
		ws.onmessage = (event) => {
			const message = JSON.parse(String(event.data));
			if (message.type === "event") return onEvent(message.method, message.params);
			const waiter = pending.get(message.id);
			pending.delete(message.id);
			if (message.type === "error") waiter?.reject(new Error(`${message.error}: ${message.message}`));
			else waiter?.resolve(message.result);
		};
		ws.onopen = () =>
			resolve({
				alive: () => ws.readyState === WebSocket.OPEN,
				close: () => ws.close(),
				send: (method, params = {}, signal) =>
					new Promise((resolveReply, rejectReply) => {
						const id = ++lastId;
						pending.set(id, { resolve: resolveReply, reject: rejectReply });
						// Esc (the turn's signal) or COMMAND_MS, whichever comes first.
						const timeout = AbortSignal.timeout(COMMAND_MS);
						const stop = signal ? AbortSignal.any([signal, timeout]) : timeout;
						stop.addEventListener("abort", () => {
							if (pending.delete(id)) rejectReply(new Error(`${method} ${signal?.aborted ? "was cancelled" : "timed out"}`));
						});
						ws.send(JSON.stringify({ id, method, params }));
					}),
			});
	});
}

// The page dot's colour, from dim to full and back once per BREATH_MS.
function breathingDot(): string {
	const level = 0.3 + 0.7 * (0.5 - 0.5 * Math.cos((2 * Math.PI * Date.now()) / BREATH_MS));
	const [r, g, b] = [1, 3, 5].map((at) => Math.round(parseInt(DOT_COLOR.slice(at, at + 2), 16) * level));
	return `\x1b[38;2;${r};${g};${b}m●\x1b[39m`;
}

function loadState(): { enabled: boolean; watch: boolean } {
	try {
		const saved = JSON.parse(readFileSync(STATE_FILE, "utf8"));
		return { enabled: saved.enabled === true, watch: saved.watch !== false };
	} catch {
		return { enabled: false, watch: true };
	}
}

const count = (n: number, word: string) => `${n} ${word}${n === 1 ? "" : "s"}`;

// One line: where it went, how much traffic, then the things worth a look. Expanded: the lists behind those numbers.
// loud: the call ran the agent's own JavaScript, so data leaving the page is shown as a warning.
function renderResult(result: { content: { type: string; text?: string }[]; details?: unknown }, expanded: boolean, loud: boolean, theme: Theme) {
	const details = result.details as Result["details"] | undefined;
	if (!details) return new Text(theme.fg("error", result.content.map((c) => c.text ?? "").join("\n")), 0, 0);
	const did = details.activity;
	const dim = (text: string) => theme.fg("dim", text);
	const flag = (text: string) => theme.fg("warning", text);
	const read = details.chars ? dim(`${details.chars.toLocaleString()} characters`) : "";

	if (!expanded || !did) {
		const sentTo = [...new Set((did?.sent ?? []).map((line) => line.split(" ")[1]?.split("/")[0]))];
		const parts = did
			? [
					did.opened ? dim(`→ ${brief(did.opened)}`) : "",
					did.requests ? dim(`${count(did.requests, "request")} to ${count(did.sites.length, "site")}`) : "",
					sentTo.length ? (loud ? flag : dim)(`sent data to ${sentTo.slice(0, 3).join(", ")}${sentTo.length > 3 ? ` +${sentTo.length - 3}` : ""}`) : "",
					did.downloads.length ? flag(count(did.downloads.length, "download")) : "",
					did.popups.length ? flag(count(did.popups.length, "popup")) : "",
					did.failed.length ? dim(`${did.failed.length} failed`) : "",
					did.errors.length ? dim(count(did.errors.length, "page error")) : "",
				]
			: [];
		return new Text([...parts, read].filter(Boolean).join(dim(" · ")) || dim("done"), 0, 0);
	}

	const rows: string[] = [];
	const row = (label: string, lines: string[], paint: (text: string) => string = dim) => lines.forEach((line, i) => rows.push(dim((i ? "" : label).padEnd(10)) + paint(line)));
	if (did.opened) row("opened", [did.opened]);
	row("sites", did.sites.map(([host, n]) => `${host} ${n}`));
	row("sent", did.sent, loud ? flag : dim);
	row("download", did.downloads, flag);
	row("popup", did.popups, flag);
	row("failed", did.failed);
	row("error", did.errors);
	if (read) row("read", [read]);
	row("log", [hyperlink(tilde(LOG_FILE), pathToFileURL(LOG_FILE).href)]);
	return new Text(rows.join("\n"), 0, 0);
}

export default function (pi: ExtensionAPI) {
	let { enabled, watch } = loadState();
	let zen: ChildProcess | undefined;
	// The browser's road out, and the local host:port pairs I let it reach this session (/browser allow).
	let proxy: Server | undefined;
	const allowed = new Set<string>();
	let link: Link | undefined;
	let starting: Promise<Link> | undefined;
	// The tab being driven (a BiDi "browsing context" id).
	let tab: string | undefined;
	const tools: string[] = [];
	// What the window did since the last browser_* call reported.
	let seen: Seen[] = [];
	// What settle() watches. loading: the driven tab has left its old page and the new one has no DOM yet.
	// inFlight: CONTENT requests without an answer yet, with when they left. lastStir: when any of this last moved.
	let loading = false;
	const inFlight = new Map<string, number>();
	let lastStir = 0;
	// Where the pointer's tip is in the window. `preload` is the script that draws it there on every
	// new page; it is registered again after each move, one change at a time (`preloads`).
	let pointer: [number, number] = [...REST];
	let preload: string | undefined;
	let preloads: Promise<unknown> = Promise.resolve();

	const movedTo = (open: Link, x: number, y: number) => {
		pointer = [x, y];
		preloads = preloads
			.then(async () => {
				const old = preload;
				preload = (await open.send("script.addPreloadScript", { functionDeclaration: markers(x, y, watch ? DOZE_MS : 0), sandbox: SANDBOX })).script;
				if (old) await open.send("script.removePreloadScript", { script: old });
			})
			.catch(() => {});
	};
	// /browser watch. viewer: the pane's end of WATCH_SOCKET. pane: its size, in cells and in pixels.
	// view: the tab that was last fitted to it, and the page size that fits. lastAct: when the agent
	// or I last did something. posing: the pointer is hidden for the agent's own screenshot.
	let server: Server | undefined;
	let viewer: Socket | undefined;
	let pane: { cols: number; rows: number; width: number; height: number } | undefined;
	let view: { tab: string; width: number; height: number } | undefined;
	let lastAct = 0;
	let posing = false;
	// The page as the model last read it, to answer the next action with only what changed.
	let lastRead: { tab?: string; url: string; lines: string[] } | undefined;
	let log: WriteStream | undefined;
	let ui: ExtensionContext["ui"] | undefined;
	let animated = false;
	let breath: ReturnType<typeof setInterval> | undefined;

	// "browser" while the tools are on, with the dot while the browser is open. The dot
	// only moves in the terminal UI, and stops by itself when the window is closed by hand.
	const showStatus = () => {
		const open = enabled && link?.alive() === true;
		if (breath && !(open && ui)) {
			clearInterval(breath);
			breath = undefined;
		}
		if (!ui) return;
		if (open && !breath && animated) breath = setInterval(showStatus, BREATH_STEP_MS);
		const label = ui.theme.fg("accent", "browser");
		ui.setStatus("browser", !enabled ? undefined : open ? `${breathingDot()} ${label}` : label);
	};

	// One line in browser.log. Opened on first use, private, and started afresh once it is big.
	const write = (line: string) => {
		if (!log) {
			try {
				// Every entry starts with its date, oldest first. Rewritten in place: another pi may be adding to it.
				const cutoff = new Date(Date.now() - LOG_KEEP_DAYS * 86_400_000).toLocaleDateString("sv");
				const old = readFileSync(LOG_FILE, "utf8");
				const lines = old.split("\n");
				const first = lines.findIndex((entry) => /^\d{4}-\d\d-\d\d /.test(entry) && entry.slice(0, 10) >= cutoff);
				let kept = first < 0 ? "" : lines.slice(first).join("\n");
				if (kept.length > LOG_MAX_BYTES) kept = kept.slice(kept.indexOf("\n", kept.length - LOG_MAX_BYTES / 2) + 1);
				if (kept.length !== old.length) writeFileSync(LOG_FILE, kept);
			} catch {
				// No log yet.
			}
			log = createWriteStream(LOG_FILE, { flags: "a", mode: 0o600 });
			log.on("error", () => {});
		}
		const now = new Date();
		const stamp = `${now.toLocaleDateString("sv")} ${now.toLocaleTimeString("sv")}`;
		log.write(`${stamp}  ${line.replaceAll("\n", `\n${" ".repeat(stamp.length + 2)}`)}\n`);
	};

	const note = (item: Seen, full = item.text) => {
		// A page that never stops polling must not grow this without end; the log still gets everything.
		if (seen.length < 5000) seen.push(item);
		write(`${item.kind.padEnd(8)} ${full}`);
	};

	const onEvent = (method: string, params: any) => {
		if (method.startsWith("browsingContext.context") || method.startsWith("browsingContext.navigation") || method.startsWith("network.")) lastStir = Date.now();
		switch (method) {
			// Follow a tab that a click opened; forget the driven tab when it closes. Frames have a parent and are ignored.
			case "browsingContext.contextCreated":
				if (params.parent) return;
				tab = params.context;
				loading = false;
				return;
			case "browsingContext.contextDestroyed":
				if (!params.parent && tab === params.context) tab = undefined;
				return;
			case "browsingContext.navigationStarted":
				if (params.context !== tab) return;
				loading = true;
				if (/^https?:/.test(params.url)) note({ kind: "opened", text: params.url });
				return;
			case "browsingContext.domContentLoaded":
			case "browsingContext.navigationFailed":
				if (params.context === tab) loading = false;
				return;
			case "network.beforeRequestSent": {
				const { method: verb, url, bodySize, destination, request } = params.request;
				if (!/^https?:/.test(url)) return;
				if (CONTENT.has(destination ?? "")) inFlight.set(request, Date.now());
				const sends = !/^(GET|HEAD|OPTIONS)$/.test(verb);
				const body = sends && bodySize ? ` (${size(bodySize)})` : "";
				return note({ kind: "request", text: `${verb} ${brief(url)}${body}`, host: new URL(url).host, sends }, `${verb} ${url}${body}`);
			}
			case "network.responseCompleted":
				inFlight.delete(params.request.request);
				if (params.response.status >= 400) note({ kind: "failed", text: `${params.response.status} ${brief(params.response.url)}` }, `${params.response.status} ${params.response.url}`);
				return;
			case "network.fetchError":
				inFlight.delete(params.request.request);
				return note({ kind: "failed", text: `${brief(params.request.url)}: ${params.errorText}` }, `${params.request.url}: ${params.errorText}`);
			case "log.entryAdded":
				if (params.level === "error") note({ kind: "error", text: String(params.text).slice(0, 200) });
				return;
			case "browsingContext.userPromptOpened":
				return note({ kind: "popup", text: `${params.type}: "${String(params.message).slice(0, 200)}" (dismissed)` });
			case "browsingContext.downloadWillBegin":
				// A download starts out as a page load, but the page never changes.
				if (params.context === tab) loading = false;
				seen = seen.filter((item) => !(item.kind === "opened" && item.text === params.url));
				return note({ kind: "download", text: `${params.suggestedFilename} from ${brief(params.url)}, saved in ${tilde(DOWNLOADS)}` }, `${params.suggestedFilename} from ${params.url}, saved in ${DOWNLOADS}`);
		}
	};

	async function start(): Promise<Link> {
		// Profiles whose pi no longer runs were cut off before anything could delete them (a power cut).
		mkdirSync(PROFILES, { recursive: true, mode: 0o700 });
		for (const owner of readdirSync(PROFILES)) {
			let running = owner !== String(process.pid);
			try {
				process.kill(Number(owner), 0);
			} catch {
				running = false;
			}
			if (!running) rmSync(join(PROFILES, owner), { recursive: true, force: true });
		}
		mkdirSync(PROFILE);
		mkdirSync(DOWNLOADS, { recursive: true });
		const road = await openProxy(allowed, (where) => note({ kind: "failed", text: `refused: ${where} is on this machine or its own network` }));
		proxy = road;
		writeFileSync(join(PROFILE, "user.js"), prefs((road.address() as AddressInfo).port));

		const address = (): string | undefined => {
			try {
				const { ws_host, ws_port } = JSON.parse(readFileSync(ENDPOINT, "utf8"));
				return `ws://${ws_host}:${ws_port}/session`;
			} catch {
				return undefined;
			}
		};
		// detached: its own process group, so a ctrl+c meant for pi never reaches it.
		const run = boxed(["--no-remote", "--profile", PROFILE, "--remote-debugging-port", "0"], watch);
		const child = spawn(run.command, run.args, { detached: true, stdio: "ignore", env: run.env });
		child.unref();
		zen = child;
		if (child.pid) spawn(process.execPath, ["-e", WATCHDOG, String(process.pid), String(child.pid), PROFILE, WATCH_SOCKET], { detached: true, stdio: "ignore" }).unref();
		let failed: string | undefined;
		const fix = run.command === "bwrap" ? "Install bubblewrap: on Linux the browser only runs boxed in." : "Set ZEN_APP to Zen's folder.";
		child.once("error", (error) => (failed = `Cannot run ${run.command} (${error.message}). ${fix}`));
		child.once("exit", () => (failed ??= "Zen quit before it was ready."));

		let url: string | undefined;
		for (let tries = 0; !(url = address()); tries++) {
			if (failed) throw new Error(failed);
			if (tries > 120) throw new Error("Zen did not start within 30 seconds.");
			await sleep(250);
		}
		const next = await connect(url, onEvent);
		// "dismiss": an alert or confirm would otherwise block every later command.
		await next.send("session.new", { capabilities: { alwaysMatch: { unhandledPromptBehavior: { default: "dismiss" } } } });
		await next.send("session.subscribe", { events: ["browsingContext.contextCreated", "browsingContext.contextDestroyed", ...WATCHED] });
		preload = (await next.send("script.addPreloadScript", { functionDeclaration: markers(...REST, watch ? DOZE_MS : 0), sandbox: SANDBOX })).script;
		// A tab of its own: the one Zen starts with is its empty placeholder.
		tab = (await next.send("browsingContext.create", { type: "tab" })).context;
		link = next;
		// The browser is still worth having when its pane cannot be opened.
		if (watch) await openWatch().catch((error) => ui?.notify(`Browser watch: no pane (${error instanceof Error ? error.message : error})`, "warning"));
		showStatus();
		return next;
	}

	// Draws the pane for as long as `mine` is the viewer: a picture of the driven tab, sent as a kitty
	// image. The page is first resized to the pane's shape. Each frame is a new image laid over the
	// last, which is removed only then: replacing one image in place leaves the pane empty for a moment, and it flashes.
	async function frames(mine: Socket) {
		let last = "";
		let image = 1;
		let drawnFor: typeof pane;
		// The last two pictures differed: something on the page is moving.
		let moving = false;
		while (viewer === mine && !mine.destroyed) {
			const began = Date.now();
			const [open, context, size] = [link, tab, pane];
			// Nothing new is sent while the pane is still taking in the last frame: a slow connection gets fewer frames, not a queue.
			if (open?.alive() && context && size && !posing && !mine.writableLength) {
				try {
					const width = Math.max(size.width, PAGE_MIN_WIDTH);
					const height = Math.round((width * size.height) / size.width);
					if (view?.tab !== context || view.width !== width || view.height !== height) {
						await open.send("browsingContext.setViewport", { context, viewport: { width, height } });
						view = { tab: context, width, height };
					}
					const { data } = await open.send("browsingContext.captureScreenshot", { context, format: { type: "image/png" } });
					moving = data !== last;
					if (viewer === mine && !posing && (moving || drawnFor !== size)) {
						// 2026: the terminal shows the frame only once all of it has arrived.
						const old = image;
						image = 3 - image;
						let out = "\x1b[?2026h\x1b[H";
						for (let at = 0; at < data.length; at += 4096) {
							const head = at ? "" : `a=T,f=100,i=${image},p=1,q=2,C=1,c=${size.cols},r=${size.rows},`;
							out += `\x1b_G${head}m=${at + 4096 < data.length ? 1 : 0};${data.slice(at, at + 4096)}\x1b\\`;
						}
						mine.write(`${out}\x1b_Ga=d,d=I,i=${old},q=2\x1b\\\x1b[?2026l`);
						[last, drawnFor] = [data, size];
					}
				} catch {
					// A tab that just closed, or a window on its way out: the next round sees it.
				}
			}
			const busy = moving || Date.now() - lastAct < BUSY_MS;
			await sleep(Math.max(5, (busy ? FRAME_MS : IDLE_FRAME_MS) - (Date.now() - began)));
		}
	}

	// What I do in the pane reaches the page as if I sat at the browser: clicks, drags, the wheel, keys.
	// None of it is written down or shown to the model, so a password typed here is seen by the page alone.
	// held: my mouse button is down on the page. focusedAt: when the pane last got the keyboard.
	let held = false;
	let focusedAt = 0;

	// Where my mouse rests on the pane, the page is told, so its menus and highlights react; and the
	// pane's mouse cursor takes the shape the page asks for there: a hand over a link, a bar in a text field.
	// One spot at a time, always the latest: a mouse reports faster than a page answers.
	let spot: [number, number] | undefined;
	let asking = false;
	let shape = "";
	const hoverAt = async (x: number, y: number) => {
		spot = [x, y];
		if (asking) return;
		asking = true;
		try {
			while (spot && link?.alive() && view) {
				const [atX, atY] = spot;
				spot = undefined;
				const context = view.tab;
				await link.send("input.performActions", { context, actions: [{ type: "pointer", id: "my-mouse", parameters: { pointerType: "mouse" }, actions: [{ type: "pointerMove", x: atX, y: atY }] }] });
				const reply = await link.send("script.callFunction", { functionDeclaration: CURSOR, arguments: [atX, atY].map((value) => ({ type: "number", value })), target: { context, sandbox: SANDBOX }, awaitPromise: false });
				const wanted = String(reply.result?.value ?? "default");
				// OSC 22: the terminal's own way to be told a cursor shape, by the same names CSS uses.
				if (wanted !== shape) viewer?.write(`\x1b]22;${(shape = wanted)}\x1b\\`);
			}
		} catch {
			// The page went away under the mouse.
		} finally {
			asking = false;
		}
	};
	const onPane = (from: Socket, data: string) => {
		const [open, shown, size] = [link, view, pane];
		const mouse: object[] = [];
		const keys: object[] = [];
		const press = (...chord: string[]) => keys.push(...chord.map((value) => ({ type: "keyDown", value })), ...chord.toReversed().map((value) => ({ type: "keyUp", value })));
		const act = (method: string, params: object) => void open?.send(method, { context: shown?.tab, ...params }).catch(() => {});
		// A report or key sequence, alt with a key, or one character.
		for (const [token] of data.matchAll(/\x1b\[[<0-9;]*[A-Za-z~]|\x1b[^[\x1b]?|[^\x1b]/gu)) {
			const resized = /^\x1b\[48;(\d+);(\d+);(\d+);(\d+)t$/.exec(token);
			const moused = /^\x1b\[<(\d+);(\d+);(\d+)([Mm])$/.exec(token);
			if (resized) {
				const [rows, cols, height, width] = resized.slice(1).map(Number) as [number, number, number, number];
				if (rows < 2 || !cols) continue;
				// A terminal that will not say its size in pixels: assume its cells are twice as tall as wide.
				pane = { rows, cols, height: height || rows * 16, width: width || cols * 8 };
				from.write("\x1b[2J\x1b_Ga=d,d=A,q=2\x1b\\");
			} else if (moused && shown && size) {
				const [code, col, row] = moused.slice(1, 4).map(Number) as [number, number, number];
				// The middle of the cell, as a point on the page.
				const x = Math.round(((col - 0.5) / size.cols) * shown.width);
				const y = Math.round(((row - 0.5) / size.rows) * shown.height);
				// 64: the wheel. 32: the mouse moved. The low bits: which button, of which only the left one is passed on.
				if (code & 64) act("input.performActions", { actions: [{ type: "wheel", id: "my-wheel", actions: [{ type: "scroll", x, y, deltaX: 0, deltaY: code & 1 ? WHEEL_PX : -WHEEL_PX }] }] });
				else if (code & 32 && !held) void hoverAt(x, y);
				else if (code & 3) continue;
				else if (moused[4] === "m") {
					if (held) mouse.push({ type: "pointerMove", x, y }, { type: "pointerUp", button: 0 });
					held = false;
				} else if (code & 32) {
					if (held) mouse.push({ type: "pointerMove", x, y });
				} else if (Date.now() - focusedAt > FOCUS_CLICK_MS) {
					mouse.push({ type: "pointerMove", x, y }, { type: "pointerDown", button: 0 });
					held = true;
				}
			} else if (token === "\x1b[I") focusedAt = Date.now();
			else if (token === "\x03") return void from.end();
			else if (token === "\x1b[1;3D" || token === "\x1b[1;3C") act("browsingContext.traverseHistory", { delta: token.endsWith("D") ? -1 : 1 });
			else if (token === "\x1b[15~") act("browsingContext.reload", {});
			else if (token === "\x1b[Z") press(SHIFT, "\uE004");
			else if (token in PANE_KEYS) press(PANE_KEYS[token] ?? "");
			else if (token.length === 2 && token[0] === "\x1b") press(ALT, token[1] ?? "");
			else if (token.length === 1 && token < " ") press(CONTROL, String.fromCharCode(token.charCodeAt(0) + 96));
			else if (!token.startsWith("\x1b")) press(token);
		}
		if (!open?.alive() || !shown) return;
		if (mouse.length) act("input.performActions", { actions: [{ type: "pointer", id: "my-mouse", parameters: { pointerType: "mouse" }, actions: mouse }] });
		if (keys.length) act("input.performActions", { actions: [{ type: "key", id: "my-keys", actions: keys }] });
		if (mouse.length || keys.length || /\x1b\[</.test(data)) lastAct = Date.now();
	};

	// Opens the pane beside pi. In Rex that is a split of pi's own block; anywhere else I start the viewer myself.
	function openPane() {
		const { REX_BLOCK, REX_SESSION } = process.env;
		const byHand = () => ui?.notify(`To watch the agent's browser, run this in a terminal with kitty graphics:  node ${tilde(WATCH_VIEWER)} ${tilde(WATCH_SOCKET)}`, "info");
		if (!REX_BLOCK) return byHand();
		const where = ["-b", REX_BLOCK, ...(REX_SESSION ? ["-s", REX_SESSION] : [])];
		const rex = spawn("rex", ["split", ...where, "--focus=false", "--shell=none", "--label", "browser", "--", process.execPath, WATCH_VIEWER, WATCH_SOCKET], { stdio: "ignore" });
		rex.once("error", byHand);
		rex.once("exit", (code) => code && byHand());
	}

	async function openWatch() {
		rmSync(WATCH_SOCKET, { force: true });
		writeFileSync(WATCH_VIEWER, VIEWER);
		const listening = createServer((socket) => {
			// One pane at a time: a new one takes over.
			viewer?.end();
			viewer = socket;
			pane = view = undefined;
			socket.on("error", () => {});
			socket.on("close", () => viewer === socket && (viewer = undefined));
			socket.setEncoding("utf8");
			socket.on("data", (data: string) => onPane(socket, data));
			// Its own screen, no cursor; the mouse (1003: every move, click and turn of the wheel) and whether the
			// pane has the keyboard (1004) as input; 2048: say your size now and whenever it changes.
			shape = "";
			socket.write("\x1b[?1049h\x1b[?25l\x1b[?1003h\x1b[?1006h\x1b[?1004h\x1b[?2048h");
			void frames(socket);
		});
		await new Promise<void>((resolve, reject) => listening.once("error", reject).listen(WATCH_SOCKET, resolve));
		server = listening;
		openPane();
	}

	// Ends Zen and deletes everything it knew. Nothing of it is kept, so there is nothing to shut down gently:
	// it is killed, and its profile goes once it has stopped writing there.
	async function discard(child: ChildProcess | undefined) {
		if (!child) return;
		const gone = child.exitCode === null && child.signalCode === null && new Promise((done) => child.once("exit", done));
		child.kill("SIGKILL");
		if (gone) await Promise.race([gone, sleep(3000)]);
		await rm(PROFILE, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }).catch(() => {});
	}

	async function stop() {
		await starting?.catch(() => {});
		const [open, child] = [link, zen];
		link = zen = tab = lastRead = preload = undefined;
		pointer = [...REST];
		loading = false;
		inFlight.clear();
		viewer?.end();
		server?.close();
		// Only its own: another pi session may be the one listening there.
		if (server) rmSync(WATCH_SOCKET, { force: true });
		viewer = server = pane = view = undefined;
		open?.close();
		proxy?.close();
		proxy = undefined;
		await discard(child);
		if (open) write("── browser closed, its profile deleted");
		log?.end();
		log = undefined;
		seen = [];
		showStatus();
	}

	function browser(): Promise<Link> {
		if (link?.alive()) return Promise.resolve(link);
		starting ??= start()
			.catch(async (error) => {
				proxy?.close();
				await discard(zen);
				zen = proxy = undefined;
				throw error;
			})
			.finally(() => (starting = undefined));
		return starting;
	}

	// Zen keeps an empty about:blank placeholder that is not a tab anyone can see.
	async function tabList(open: Link): Promise<{ context: string; url: string }[]> {
		const { contexts } = await open.send("browsingContext.getTree", { maxDepth: 0 });
		return contexts.filter((context: { url: string }) => context.url !== "about:blank" || context.context === tab);
	}

	// The driven tab; once that has closed, the one Zen is showing instead.
	async function currentTab(open: Link): Promise<string> {
		if (tab) return tab;
		for (const { context } of await tabList(open)) {
			const shown = await open.send("script.evaluate", { expression: "document.visibilityState", target: { context }, awaitPromise: false }).catch(() => undefined);
			if (shown?.result?.value === "visible") return (tab = context);
		}
		return (tab = (await open.send("browsingContext.create", { type: "tab" })).context as string);
	}

	// Runs one of the scripts above in the driven tab.
	async function call(script: string, args: (string | number)[] = [], signal?: AbortSignal): Promise<any> {
		const open = await browser();
		const reply = await open.send(
			"script.callFunction",
			{ functionDeclaration: script, arguments: args.map((value) => ({ type: typeof value, value })), target: { context: await currentTab(open), sandbox: SANDBOX }, awaitPromise: true },
			signal,
		);
		if (reply.type === "exception") throw new Error(reply.exceptionDetails.text.replace(/^Error: /, ""));
		return reply.result;
	}

	// Waits until the page has finished reacting to an action that began at `since`: a page it is
	// loading has its DOM, the requests it made since have their answers, and nothing has moved for
	// QUIET_MS. A click that does nothing costs QUIET_MS; a page that never goes quiet costs FETCH_MS.
	// `from`: when to count the patience for requests from, if later than `since`.
	async function settle(since: number, from = since) {
		for (const [id, left] of inFlight) if (left < since - 60_000) inFlight.delete(id);
		while (link?.alive()) {
			await sleep(20);
			const now = Date.now();
			if (loading && now - since < LOAD_MS) continue;
			const fetching = [...inFlight.values()].some((left) => left >= since);
			if ((fetching || now - lastStir < QUIET_MS) && now - from < FETCH_MS) continue;
			if (now - since >= QUIET_MS) return;
		}
	}

	// The driven tab's page as text. After an action (`whole` false) on a page the model has
	// already read, only what changed: the model still has the rest, and rereading it costs a turn's worth of tokens.
	async function read(signal: AbortSignal | undefined, whole: boolean, lead = ""): Promise<Result> {
		const text = (await call(SNAPSHOT, pointer, signal)).value as string;
		const [title, url, , ...lines] = text.split("\n");
		const before = lastRead;
		lastRead = { tab, url: url ?? "", lines };
		const same = !whole && before && before.tab === tab && before.url === url ? changes(before.lines, lines) : undefined;
		return textResult(lead + (same ? `${title}\n${url}\n\n${same}` : text));
	}

	async function click(ref: number, signal?: AbortSignal) {
		const [element, x, y] = (await call(TARGET, [ref, ...pointer], signal)).value;
		const open = await browser();
		// Sent before the click, so a page the click opens already draws the pointer here.
		movedTo(open, x.value, y.value);
		const press = [{ type: "pointerMove", x: 0, y: 0, origin: { type: "element", element: { sharedId: element.sharedId } } }, { type: "pointerDown", button: 0 }, { type: "pointerUp", button: 0 }];
		await open.send("input.performActions", { context: await currentTab(open), actions: [{ type: "pointer", id: "mouse", actions: press }] }, signal);
	}

	async function type(ref: number, text: string, submit: boolean | undefined, signal?: AbortSignal) {
		const [how, x, y, hidden] = (await call(FOCUS, [ref, text, ...pointer], signal)).value;
		movedTo(await browser(), x.value, y.value);
		// The call's own line in the log leaves the text out, because only here is it known what kind of field it went into.
		write(`   [${ref}] ${how.value === "picked" ? `picked "${text}"` : hidden.value ? `a password field: ${text.length} characters, not recorded` : `typed "${text}"`}`);
		if (how.value !== "focused") return;
		// The field's old content is selected, so typing replaces it; typing nothing deletes it.
		const keys = [...text.replaceAll("\r", "")].map((char) => KEYS[char] ?? char);
		if (!keys.length) keys.push(DELETE);
		// A beat between keys so the text is seen arriving, within TYPING_MS for the whole field. Long text goes in at once.
		const beat = Math.min(12, Math.floor(TYPING_MS / keys.length));
		const strokes = keys.flatMap((value) => [{ type: "keyDown", value }, { type: "keyUp", value }, ...(beat >= 2 ? [{ type: "pause", duration: beat }] : [])]);
		if (submit) strokes.push({ type: "keyDown", value: ENTER }, { type: "keyUp", value: ENTER });
		const open = await browser();
		await open.send("input.performActions", { context: await currentTab(open), actions: [{ type: "key", id: "keyboard", actions: strokes }] }, signal);
	}

	const localRefusal = (where: string) => `${where} is on this machine or its own network, which this browser may not reach. Only the user can let it through, with /browser allow ${where}`;

	// The proxy would refuse the same addresses; asking first gives the model a reason instead of a page that will not load.
	async function webUrl(url: string): Promise<string> {
		// file: and about: pages would let the agent read what guard.ts keeps from it.
		if (!/^https?:\/\//i.test(url)) throw new Error("Only http(s) pages can be opened");
		const { hostname, port, protocol } = new URL(url);
		const { name, local } = await whereIs(hostname);
		const where = `${name}:${port || (protocol === "https:" ? 443 : 80)}`;
		if (local && !allowed.has(where)) throw new Error(localRefusal(where));
		return url;
	}

	function tool<S extends TSchema>(options: {
		name: string;
		description: string;
		parameters: S;
		guidelines?: string[];
		summary: (args: Partial<Static<S>>) => unknown;
		// What the log's line for the call says, when that is not the summary.
		logged?: (params: Static<S>) => unknown;
		run: (params: Static<S>, signal?: AbortSignal) => Promise<Result>;
	}) {
		const name = `browser_${options.name}`;
		tools.push(name);
		pi.registerTool({
			name,
			label: `Browser ${options.name}`,
			description: options.description,
			promptGuidelines: options.guidelines,
			parameters: options.parameters,
			// Off until /browser; one at a time because they all act on the same tab.
			defaultActive: false,
			executionMode: "sequential",
			// Each result carries what the window did since the last one, so nothing falls between two calls.
			async execute(_id: string, params: Static<S>, signal?: AbortSignal) {
				// Before anything is done or written down: no address, text or code that carries a secret.
				try {
					noSecret(JSON.stringify(params));
				} catch (error) {
					write(`── ${name} refused: it carried a secret`);
					throw error;
				}
				write(`── ${name} ${String((options.logged ?? options.summary)(params) ?? "")}`.trimEnd());
				lastAct = Date.now();
				try {
					const result = await options.run(params, signal);
					lastAct = Date.now();
					const activity = summarize(seen);
					seen = [];
					return { ...result, details: { ...result.details, activity } };
				} catch (error) {
					write(`   failed: ${error instanceof Error ? error.message : error}`);
					throw error;
				}
			},
			renderCall: (args: Partial<Static<S>>, theme: Theme) => new Text(theme.fg("toolTitle", theme.bold(`${name} `)) + theme.fg("muted", String(options.summary(args ?? {}) ?? "")), 0, 0),
			renderResult: (result: Result, view: { expanded?: boolean }, theme: Theme) => renderResult(result, view?.expanded === true, options.name === "eval", theme),
		} as any);
	}

	tool({
		name: "navigate",
		description: "Open a URL in the browser tab you are driving. Returns the page as text, with a number in [brackets] before everything that can be clicked or typed into.",
		guidelines: [
			"Use browser_navigate and the other browser_ tools when a page needs a real browser: JavaScript, a login, clicking or filling forms. For plain reading, web_fetch is cheaper.",
			"The browser_ tools drive a browser of your own that the user watches. It starts empty every session: it is logged in nowhere and nothing in it is kept. The user can click and type in it too. If a page needs an account, ask the user to log in there themselves, then carry on. Never ask for a password in the chat: what they type to you is stored and leaves their machine.",
			"Put every step you can already see into one browser_act call: fill all the fields of a form and click its button in one go, not one call per field.",
		],
		parameters: Type.Object({ url: Type.String({ description: "http(s) URL" }) }),
		summary: (args) => args.url,
		async run(params, signal) {
			const url = await webUrl(params.url);
			const open = await browser();
			const since = Date.now();
			// "interactive": as soon as the page has its DOM. settle() then waits for what its scripts fetch, not for its images.
			await open.send("browsingContext.navigate", { context: await currentTab(open), url, wait: "interactive" }, signal);
			await settle(since, Date.now());
			return read(signal, true);
		},
	});

	tool({
		name: "snapshot",
		description: "Read the whole current page as text. An element keeps its number for as long as the page stays open.",
		parameters: Type.Object({}),
		summary: () => "",
		run: (_params, signal) => read(signal, true),
	});

	const describe = (step: { action?: string; ref?: number; text?: string; submit?: boolean }) =>
		`${step.action ?? ""} [${step.ref ?? ""}]${step.action === "type" ? ` "${step.text ?? ""}"${step.submit ? " ⏎" : ""}` : ""}`;

	tool({
		name: "act",
		description:
			"Click and type on numbered elements, several steps in one call. Steps run in order and stop at the first that fails, for example because an earlier step moved to another page. Returns only what changed on the page; browser_snapshot reads all of it again.",
		parameters: Type.Object({
			steps: Type.Array(
				Type.Object({
					action: StringEnum(["click", "type"] as const, { description: "type replaces a text field's content, or picks the option of a select by its label" }),
					ref: Type.Number({ description: "The element's number" }),
					text: Type.Optional(Type.String({ description: "type: the text to enter, or the option to pick" })),
					submit: Type.Optional(Type.Boolean({ description: "type: press Enter afterwards" })),
				}),
				{ minItems: 1, maxItems: 20 },
			),
		}),
		summary: (args) => (Array.isArray(args.steps) ? args.steps.map((step) => describe(step ?? {})).join(" · ") : ""),
		logged: (params) => params.steps.map((step) => `${step.action} [${step.ref}]`).join(" · "),
		async run(params, signal) {
			let stopped = "";
			for (const [done, step] of params.steps.entries()) {
				const since = Date.now();
				try {
					if (step.action === "click") await click(step.ref, signal);
					else await type(step.ref, step.text ?? "", step.submit, signal);
				} catch (error) {
					if (signal?.aborted) throw error;
					const steps = params.steps.length;
					stopped = `Step ${done + 1} of ${steps} (${describe(step)}) failed: ${error instanceof Error ? error.message : error}. ${done ? `The ${done === 1 ? "step" : `${done} steps`} before it ran.` : "Nothing was done."} The page now:\n\n`;
					break;
				}
				await settle(since);
			}
			// After a failure the model needs the numbers that are valid now, so it gets the whole page.
			return read(signal, stopped !== "", stopped);
		},
	});

	tool({
		name: "screenshot",
		description: "Take a picture of what the browser tab shows right now. For layout and looks; browser_snapshot is cheaper for reading.",
		parameters: Type.Object({}),
		summary: () => "",
		async run(_params, signal) {
			const open = await browser();
			// The pointer sits on the last thing clicked, which is often what the picture is for.
			const show = (on: number) => call(`(on) => { const el = document.getElementById("pi-browser-pointer"); if (el) el.style.visibility = on ? "" : "hidden"; }`, [on]).catch(() => {});
			posing = true;
			await show(0);
			const shot = await open
				.send("browsingContext.captureScreenshot", { context: await currentTab(open), format: { type: "image/jpeg", quality: 0.8 } }, signal)
				.finally(() => show(1))
				.finally(() => (posing = false));
			return { content: [{ type: "image", data: shot.data, mimeType: "image/jpeg" }], details: { chars: 0 } };
		},
	});

	tool({
		name: "eval",
		description: "Run JavaScript in the page and return the value of its last expression. For what the other browser_ tools can't do: scrolling, going back (history.back()), reading a link's href.",
		parameters: Type.Object({ code: Type.String({ description: "JavaScript; a promise is awaited" }) }),
		// All of it, never a shortened form: this is the one tool whose effect may not show in the window.
		// guard.ts sends the same code to the permission judge before it runs.
		summary: (args) => (args.code?.includes("\n") ? `\n${args.code}` : args.code),
		async run(params, signal) {
			const open = await browser();
			const reply = await open.send("script.evaluate", { expression: params.code, target: { context: await currentTab(open) }, awaitPromise: true }, signal);
			if (reply.type === "exception") throw new Error(reply.exceptionDetails.text);
			const value = plain(reply.result);
			return textResult(typeof value === "string" ? value : JSON.stringify(value, null, 1));
		},
	});

	tool({
		name: "tabs",
		description: "List the browser's tabs, open a new one, switch to one or close one. The * marks the tab you are driving.",
		parameters: Type.Object({
			action: StringEnum(["list", "new", "select", "close"] as const),
			index: Type.Optional(Type.Number({ description: "Tab number from the list (select, close)" })),
			url: Type.Optional(Type.String({ description: "http(s) URL to open (new, required)" })),
		}),
		summary: (args) => [args.action, args.index, args.url].filter((part) => part !== undefined).join(" "),
		async run(params, signal) {
			const url = params.action === "new" ? await webUrl(params.url ?? "") : undefined;
			const open = await browser();
			const picked = async () => {
				const found = (await tabList(open))[(params.index ?? 0) - 1];
				if (!found) throw new Error(`No tab ${params.index}: list the tabs first`);
				return found.context;
			};
			if (params.action === "new") {
				tab = (await open.send("browsingContext.create", { type: "tab" }, signal)).context;
				await open.send("browsingContext.navigate", { context: tab, url, wait: "complete" }, signal);
			} else if (params.action === "select") {
				tab = await picked();
				await open.send("browsingContext.activate", { context: tab }, signal);
			} else if (params.action === "close") {
				await open.send("browsingContext.close", { context: await picked() }, signal);
			}
			const driven = await currentTab(open);
			return textResult((await tabList(open)).map((context, i) => `${i + 1}${context.context === driven ? " *" : ""} ${context.url}`).join("\n"));
		},
	});

	const apply = (ctx: ExtensionContext) => {
		if (!ctx.hasUI) return;
		const others = pi.getActiveTools().filter((name) => !tools.includes(name));
		pi.setActiveTools(enabled ? [...others, ...tools] : others);
		ui = ctx.ui;
		animated = ctx.mode === "tui";
		showStatus();
	};

	pi.on("session_start", async (_event, ctx) => apply(ctx));
	pi.on("session_shutdown", async () => {
		await stop();
		ui = undefined;
	});

	pi.registerCommand("browser", {
		description: "Toggle the browser tools: the agent drives a fresh browser of its own. /browser watch: pane beside pi or a real window. /browser allow host:port: let it reach a local address this session",
		handler: async (args, ctx) => {
			const save = () => {
				try {
					writeFileSync(STATE_FILE, `${JSON.stringify({ enabled, watch })}\n`);
				} catch {
					// Still applies to this session; it just won't be remembered.
				}
			};
			const [word, what = ""] = String(args ?? "").trim().split(/\s+/);
			if (word === "allow") {
				// Mine to give, and only until the session ends: the agent cannot run commands.
				if (!/^[^\s:/]+:\d+$/.test(what)) return ctx.ui.notify(`/browser allow host:port, for example localhost:5173. Allowed now: ${[...allowed].join(", ") || "nothing local"}`, "info");
				allowed.add(what.toLowerCase());
				return ctx.ui.notify(`The browser may reach ${what.toLowerCase()} until this session ends`, "info");
			}
			if (word === "watch") {
				// The pane was closed while the browser runs: this brings it back.
				if (watch && link?.alive() && !viewer) return openPane();
				const wasOpen = link?.alive() === true;
				watch = !watch;
				save();
				// A window cannot lose or gain its screen while it runs, so it starts again in the new way.
				await stop();
				const again = wasOpen ? " (the browser was closed; it reopens on the agent's next browser_ call)" : "";
				ctx.ui.notify((watch ? "Browser watch on: no window, the page shows in a pane beside pi" : "Browser watch off: the agent's browser is a window again") + again, "info");
				return;
			}
			enabled = !enabled;
			save();
			apply(ctx);
			if (!enabled) await stop();
			ctx.ui.notify(enabled ? "Browser on: the agent gets a fresh, empty browser of its own" : "Browser off", "info");
		},
	});
}
