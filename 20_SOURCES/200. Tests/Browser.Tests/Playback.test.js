// Exercise the public interop entry points and real DOM events with no camera or network.
const web = location.search === '?web';
const app = web ? 'DreamineVMS.Web' : 'DreamineVMS';
let video = document.getElementById('test-stream');
const stream = 'https://stream.invalid/index.m3u8';
const report = [];
const failures = [];
const reported = [];
const timer = window.setTimeout.bind(window);
let watchdog;
let retry;
let deferred;
let playback;
let fault;
let paused;
let ready;
let calls;
let played;
let rejectPlay;
let rejectLoad;

window.addEventListener('unhandledrejection', event => failures.push(event.reason));
window.addEventListener('error', event => failures.push(event.error));
console.warn = (...args) => reported.push(...args.filter(x => x instanceof Error));
window.fetch = async () => new Response('#EXTM3U\n#EXTINF:5,\nfragment.ts');
window.setInterval = action => { watchdog = action; return 1; };
window.clearInterval = () => { watchdog = null; };
window.setTimeout = (action, milliseconds) => {
    if (milliseconds === 0) { deferred = action; return 2; }
    retry = action;
    return 3;
};
window.clearTimeout = id => { if (id === 3) retry = null; };

class TestPlayer {
    static Events = {
        MEDIA_ATTACHED: 'attached', MANIFEST_PARSED: 'manifest', LEVEL_LOADED: 'level',
        FRAG_BUFFERED: 'fragment', ERROR: 'error'
    };
    static isSupported() { return true; }
    handlers = new Map();
    on(event, action) { this.handlers.set(event, action); }
    attachMedia() { playback = this; }
    startLoad() { if (rejectLoad) throw new Error('Loader stopped'); }
    stopLoad() { this.stopped = true; }
    destroy() { this.handlers.clear(); }
}

window.Hls = TestPlayer;
function replaceVideo() {
    const next = video.cloneNode();
    video.replaceWith(next);
    video = next;
    Object.defineProperties(video, {
        readyState: { get: () => ready },
        paused: { get: () => paused },
        muted: {
            set(value) {
                calls++;
                if (fault) throw fault;
                this.defaultMuted = value;
            }
        }
    });
    video.play = async () => {
        played++;
        if (rejectPlay) throw rejectPlay;
    };
}

function tick(count) {
    for (let i = 0; i < count; i++) watchdog();
}

function fire(name) {
    video.dispatchEvent(new Event(name));
}

const stagnant = web ? 61 : 36;
const cases = [
    ['deferred', () => { tick(stagnant); deferred(); }],
    ['suspend', () => fire('suspend')],
    [web ? 'stalled' : 'waiting', () => fire(web ? 'stalled' : 'waiting')],
    ['paused', () => { paused = true; tick(1); }],
    ['low', () => { ready = 0; tick(web ? 45 : 24); }],
    ['fallback', () => { rejectLoad = true; tick(stagnant); }],
    ['retry', () => { fire('error'); retry(); }],
    ['manifest', () => playback.handlers.get('manifest')()],
    ['level', () => playback.handlers.get('level')()],
    ['fragment', () => playback.handlers.get('fragment')()],
    ['visibility', () => document.dispatchEvent(new Event('visibilitychange'))]
];

async function test(name, action, policyRejection = false) {
    const api = window.dreamineVmsHls;
    replaceVideo();
    const start = failures.length;
    ready = 4;
    paused = false;
    rejectLoad = false;
    deferred = null;
    await api.init(video.id, stream);
    const expected = new Error(name);
    if (policyRejection) rejectPlay = expected;
    else fault = expected;
    calls = 0;
    played = 0;
    action();
    // Cross a browser task boundary so unhandled rejections become observable.
    await new Promise(resolve => timer(resolve, 40));
    const attempts = calls;
    const warnings = reported.filter(error => error === expected).length;
    const rejected = failures.length - start;
    fault = null;
    rejectPlay = null;
    rejectLoad = false;
    played = 0;
    fire('suspend');
    await Promise.resolve();
    const recovered = played === 1;
    api.destroy(video.id);
    const disposed = !watchdog && !retry && !video.onsuspend;
    const pass = attempts === 1 && warnings === 1 && rejected === 0 && recovered && disposed;
    report.push({ app, name, pass, attempts, warnings, rejected, recovered, disposed });
}

async function testDeferredPlayback(restartFails) {
    const api = window.dreamineVmsHls;
    const name = restartFails ? 'failed-restart' : 'destroy-before-replay';
    replaceVideo();
    ready = 4;
    paused = false;
    deferred = null;
    await api.init(video.id, stream);
    played = 0;
    rejectLoad = restartFails;
    tick(stagnant);
    const pending = deferred;
    api.destroy(video.id);
    rejectLoad = false;
    if (pending) pending();
    await new Promise(resolve => timer(resolve, 40));
    const pass = restartFails ? played === 1 && !pending : Boolean(pending) && played === 0;
    report.push({ app, name, pass, played, scheduled: Boolean(pending) });
}

async function run() {
    for (const [name, action] of cases) await test(name, action);
    await test('play-policy', () => fire('suspend'), true);
    await testDeferredPlayback(false);
    await testDeferredPlayback(true);
    if (web) {
        const style = getComputedStyle(document.querySelector('.w-hero-crop-editor__selection'));
        const image = style.backgroundImage;
        const layers = image.split('linear-gradient(').length - 1;
        const pass = layers === 2 && image.includes('90deg') && image.includes('0deg')
            && image.includes('33%') && image.includes('66%')
            && style.backgroundColor === 'rgba(200, 168, 130, 0.08)';
        report.push({ app: 'WeddingPlatform.Web', name: 'crop-grid', pass, layers });
    }
    document.getElementById('results').textContent = JSON.stringify({ report, errors: failures.length });
}

const script = document.createElement('script');
script.src = '../../000. Project/010. App/' + app + '/wwwroot/js/hls-interop.js';
script.onload = () => run().catch(error => {
    document.getElementById('results').textContent = JSON.stringify({ fatal: error.message });
});
document.head.appendChild(script);
