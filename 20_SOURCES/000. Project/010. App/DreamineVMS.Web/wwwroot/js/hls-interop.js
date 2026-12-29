(function () {
    const players = new Map();
    const LOG = '[dreamine-vms-hls]';
    const READY_TIMEOUT_MS = 12000;
    const READY_INTERVAL_MS = 500;
    const RESTART_DELAY_MS = 2500;
    const WATCHDOG_INTERVAL_MS = 1000;
    const LOW_READY_LIMIT = 45;
    const STAGNANT_LIMIT = 60;

    const messages = {
        en: ['Waiting for stream…', 'Recovering stream…', 'Buffering stream…', 'Stream stopped.', 'Preparing stream…', 'Loading stream…', 'Starting playback…', 'Stream is not ready. Retrying…', 'Streaming is unavailable.'],
        es: ['Esperando la transmisión…', 'Recuperando la transmisión…', 'Almacenando la transmisión…', 'Transmisión detenida.', 'Preparando la transmisión…', 'Cargando la transmisión…', 'Iniciando reproducción…', 'La transmisión no está lista. Reintentando…', 'La transmisión no está disponible.'],
        fr: ['En attente du flux…', 'Récupération du flux…', 'Mise en mémoire du flux…', 'Flux arrêté.', 'Préparation du flux…', 'Chargement du flux…', 'Démarrage de la lecture…', 'Le flux n’est pas prêt. Nouvelle tentative…', 'Le streaming est indisponible.'],
        it: ['In attesa dello streaming…', 'Ripristino dello streaming…', 'Buffering dello streaming…', 'Streaming interrotto.', 'Preparazione dello streaming…', 'Caricamento dello streaming…', 'Avvio della riproduzione…', 'Streaming non pronto. Nuovo tentativo…', 'Streaming non disponibile.'],
        pt: ['Aguardando a transmissão…', 'Recuperando a transmissão…', 'Armazenando a transmissão…', 'Transmissão interrompida.', 'Preparando a transmissão…', 'Carregando a transmissão…', 'Iniciando reprodução…', 'A transmissão não está pronta. Tentando novamente…', 'Transmissão indisponível.'],
        ko: ['스트림을 기다리는 중…', '스트림 복구 중…', '스트림 버퍼링 중…', '스트림이 중지되었습니다.', '스트림 준비 중…', '스트림 불러오는 중…', '재생 시작 중…', '스트림이 준비되지 않았습니다. 다시 시도 중…', '스트리밍을 사용할 수 없습니다.'],
        ja: ['ストリームを待機中…', 'ストリームを復旧中…', 'ストリームをバッファリング中…', 'ストリームが停止しました。', 'ストリームを準備中…', 'ストリームを読み込み中…', '再生を開始中…', 'ストリームの準備ができていません。再試行中…', 'ストリーミングを利用できません。'],
        'zh-hans': ['正在等待视频流…', '正在恢复视频流…', '正在缓冲视频流…', '视频流已停止。', '正在准备视频流…', '正在加载视频流…', '正在开始播放…', '视频流尚未就绪，正在重试…', '视频流不可用。'],
        'zh-hant': ['正在等待串流…', '正在復原串流…', '正在緩衝串流…', '串流已停止。', '正在準備串流…', '正在載入串流…', '正在開始播放…', '串流尚未就緒，正在重試…', '串流無法使用。'],
        vi: ['Đang chờ luồng…', 'Đang khôi phục luồng…', 'Đang tải bộ đệm…', 'Luồng đã dừng.', 'Đang chuẩn bị luồng…', 'Đang tải luồng…', 'Đang bắt đầu phát…', 'Luồng chưa sẵn sàng. Đang thử lại…', 'Không thể phát trực tuyến.']
    };
    const messageKeys = ['waiting', 'recovering', 'buffering', 'stopped', 'preparing', 'loading', 'starting', 'retrying', 'unavailable'];
    function ui(key) {
        let language = (document.documentElement.lang || 'ko').toLowerCase();
        if (language === 'zh' || language === 'zh-cn' || language === 'zh-sg') language = 'zh-hans';
        if (language === 'zh-tw' || language === 'zh-hk' || language === 'zh-mo') language = 'zh-hant';
        const values = messages[language] || messages.ko;
        return values[messageKeys.indexOf(key)] || key;
    }

    function sleep(ms) {
        return new Promise(resolve => setTimeout(resolve, ms));
    }

    function toAbsoluteUrl(source) {
        return new URL(source, window.location.href).toString();
    }

    function addCacheBuster(url) {
        const absolute = new URL(url, window.location.href);
        absolute.searchParams.set('_', Date.now().toString());
        return absolute.toString();
    }

    function canUseNativeHls(video) {
        return video.canPlayType('application/vnd.apple.mpegurl') !== '';
    }

    function getTile(video) {
        return video ? video.closest('.video-tile') : null;
    }

    function setTileStatus(video, message, recovering) {
        const tile = getTile(video);
        if (!tile) {
            return;
        }

        if (message) {
            tile.setAttribute('data-status', message);
        } else {
            tile.removeAttribute('data-status');
        }

        if (recovering) {
            tile.classList.add('recovering');
        } else {
            tile.classList.remove('recovering');
        }
    }

    function getSegmentUrls(playlistUrl, playlistText) {
        const base = new URL(playlistUrl, window.location.href);
        return playlistText
            .split(/\r?\n/)
            .map(line => line.trim())
            .filter(line => line.length > 0 && !line.startsWith('#'))
            .map(line => new URL(line, base).toString());
    }

    async function canReadSegment(segmentUrl) {
        try {
            const response = await fetch(addCacheBuster(segmentUrl), {
                method: 'GET',
                cache: 'no-store',
                headers: { 'Range': 'bytes=0-188' }
            });

            return response.ok || response.status === 206;
        } catch (err) {
            console.warn(LOG, 'segment not ready:', segmentUrl, err);
            return false;
        }
    }

    async function waitUntilReady(source, timeoutMs, intervalMs, video) {
        const started = Date.now();
        const playlistUrl = toAbsoluteUrl(source);

        while (Date.now() - started < timeoutMs) {
            try {
                setTileStatus(video, ui('waiting'), true);

                const response = await fetch(addCacheBuster(playlistUrl), {
                    method: 'GET',
                    cache: 'no-store'
                });

                if (!response.ok) {
                    await sleep(intervalMs);
                    continue;
                }

                const text = await response.text();
                if (!text.includes('#EXTM3U')) {
                    await sleep(intervalMs);
                    continue;
                }

                const segments = getSegmentUrls(playlistUrl, text);
                if (segments.length === 0) {
                    await sleep(intervalMs);
                    continue;
                }

                const candidates = segments.slice(-4).reverse();
                for (const segmentUrl of candidates) {
                    if (await canReadSegment(segmentUrl)) {
                        return true;
                    }
                }
            } catch (err) {
                console.warn(LOG, 'playlist not ready:', source, err);
            }

            await sleep(intervalMs);
        }

        return false;
    }

    function configureVideo(video) {
        video.muted = true;
        video.autoplay = true;
        video.playsInline = true;
        video.preload = 'auto';
    }

    async function safePlay(video, elementId) {
        configureVideo(video);

        try {
            const promise = video.play();
            if (promise && typeof promise.catch === 'function') {
                await promise;
            }
        } catch (err) {
            console.warn(LOG, 'play() rejected:', elementId, err);
        }
    }

    // Event and timer callbacks have no caller awaiting the playback task.
    function requestPlay(video, elementId) {
        safePlay(video, elementId).catch(error => {
            console.warn(LOG, 'Playback setup failed:', elementId, error);
        });
    }

    function awaitMicrotaskSafePlay(video, elementId) {
        setTimeout(() => { requestPlay(video, elementId); }, 0);
    }

    function wireVideoRecoveryEvents(elementId, source, video) {
        const restart = function (reason) {
            console.warn(LOG, 'video recovery event:', elementId, reason);
            setTileStatus(video, ui('recovering'), true);
            scheduleRetry(elementId, source, RESTART_DELAY_MS);
        };

        video.onstalled = function () {
            setTileStatus(video, ui('buffering'), true);
            requestPlay(video, elementId);
        };
        video.onerror = function () { restart('video error'); };
        video.onemptied = function () { restart('emptied'); };
        video.onsuspend = function () { requestPlay(video, elementId); };
        video.onwaiting = function () {
            setTileStatus(video, ui('buffering'), true);
        };
        video.onplaying = function () { setTileStatus(video, null, false); };
        video.oncanplay = function () { setTileStatus(video, null, false); };
        video.ontimeupdate = function () {
            if (video.readyState >= 2 && video.videoWidth > 0) {
                setTileStatus(video, null, false);
            }
        };
        video.onloadeddata = function () { setTileStatus(video, null, false); };
    }

    function destroy(elementId, reason) {
        const player = players.get(elementId);
        if (!player) {
            const video = document.getElementById(elementId);
            if (video) {
                setTileStatus(video, reason || ui('stopped'), false);
            }
            return;
        }

        if (player.watchdogId) {
            clearInterval(player.watchdogId);
        }

        if (player.retryTimerId) {
            clearTimeout(player.retryTimerId);
        }

        if (player.hls) {
            try { player.hls.destroy(); } catch { }
        }

        if (player.video) {
            try {
                player.video.onstalled = null;
                player.video.onerror = null;
                player.video.onemptied = null;
                player.video.onsuspend = null;
                player.video.onwaiting = null;
                player.video.onplaying = null;
                player.video.oncanplay = null;
                player.video.ontimeupdate = null;
                player.video.onloadeddata = null;
                setTileStatus(player.video, reason || ui('stopped'), false);
                player.video.pause();
                player.video.removeAttribute('src');
                player.video.load();
            } catch { }
        }

        players.delete(elementId);
    }

    function startPlaybackWatchdog(elementId, source) {
        const player = players.get(elementId);
        if (!player || !player.video) {
            return;
        }

        let lastTime = -1;
        let stagnantCount = 0;
        let lowReadyCount = 0;

        player.watchdogId = setInterval(() => {
            const current = players.get(elementId);
            if (!current || !current.video) {
                return;
            }

            const video = current.video;

            if (document.hidden) {
                return;
            }

            if (video.paused && video.readyState >= 2) {
                requestPlay(video, elementId);
            }

            if (video.readyState < 2) {
                lowReadyCount++;

                if (video.videoWidth <= 0) {
                    setTileStatus(video, ui('waiting'), true);
                }

                if (lowReadyCount >= LOW_READY_LIMIT) {
                    lowReadyCount = 0;
                    console.warn(LOG, 'video readyState stayed low. nudging loader:', elementId, video.readyState);
                    if (current.hls) {
                        try { current.hls.startLoad(-1); } catch { }
                    }
                    requestPlay(video, elementId);
                }
                return;
            }

            lowReadyCount = 0;

            if (Math.abs(video.currentTime - lastTime) < 0.05) {
                stagnantCount++;
            } else {
                stagnantCount = 0;
                lastTime = video.currentTime;
            }

            if (stagnantCount < STAGNANT_LIMIT) {
                return;
            }

            stagnantCount = 0;
            console.warn(LOG, 'playback stagnant. recovering player:', elementId);

            if (current.hls) {
                try {
                    setTileStatus(video, ui('recovering'), true);
                    current.hls.startLoad(-1);
                    awaitMicrotaskSafePlay(video, elementId);
                    return;
                } catch (err) {
                    console.warn(LOG, 'hls startLoad recovery failed:', elementId, err);
                }
            }

            requestPlay(video, elementId);
        }, WATCHDOG_INTERVAL_MS);
    }

    function scheduleRetry(elementId, source, delayMs) {
        const existing = players.get(elementId);
        if (existing && existing.retryTimerId) {
            clearTimeout(existing.retryTimerId);
            existing.retryTimerId = null;
        }

        const retryTimerId = setTimeout(() => {
            init(elementId, source).catch(error => {
                console.warn(LOG, 'Player recovery failed:', elementId, error);
            });
        }, delayMs);

        const player = players.get(elementId);
        if (player) {
            player.retryTimerId = retryTimerId;
        }
    }

    async function init(elementId, source) {
        console.log(LOG, 'init called:', elementId, source);

        const video = document.getElementById(elementId);
        if (!video) {
            console.warn(LOG, 'video element not found:', elementId);
            return;
        }

        const existing = players.get(elementId);
        if (existing && existing.source === source && existing.video === video) {
            if (existing.hls) {
                try { existing.hls.startLoad(-1); } catch { }
            }

            if (video.readyState < 2) {
                setTileStatus(video, ui('waiting'), true);
            }

            await safePlay(video, elementId);
            return;
        }

        destroy(elementId);
        configureVideo(video);
        wireVideoRecoveryEvents(elementId, source, video);
        setTileStatus(video, ui('preparing'), true);

        const ready = await waitUntilReady(source, READY_TIMEOUT_MS, READY_INTERVAL_MS, video);
        if (!ready) {
            console.warn(LOG, 'playlist or segment was not ready. Starting hls.js anyway with retry:', source);
            setTileStatus(video, ui('retrying'), true);
        }

        const playbackSource = addCacheBuster(source);

        if (window.Hls && window.Hls.isSupported()) {
            const hls = new window.Hls({
                lowLatencyMode: false,
                enableWorker: true,
                backBufferLength: 60,
                liveSyncDurationCount: 6,
                liveMaxLatencyDurationCount: 18,
                initialLiveManifestSize: 3,
                maxLiveSyncPlaybackRate: 1.15,
                manifestLoadingTimeOut: 30000,
                manifestLoadingMaxRetry: 999,
                manifestLoadingRetryDelay: 1000,
                manifestLoadingMaxRetryTimeout: 10000,
                levelLoadingTimeOut: 30000,
                levelLoadingMaxRetry: 999,
                fragLoadingTimeOut: 30000,
                fragLoadingMaxRetry: 999,
                fragLoadingRetryDelay: 2000,
                appendErrorMaxRetry: 10
            });

            players.set(elementId, { video: video, hls: hls, source: source, watchdogId: null, retryTimerId: null });

            hls.attachMedia(video);

            hls.on(window.Hls.Events.MEDIA_ATTACHED, function () {
                console.log(LOG, 'media attached, loading source:', playbackSource);
                setTileStatus(video, ui('loading'), true);
                hls.loadSource(playbackSource);
                hls.startLoad(-1);
            });

            hls.on(window.Hls.Events.MANIFEST_PARSED, function (_event, data) {
                const levelCount = data && data.levels ? data.levels.length : 'n/a';
                console.log(LOG, 'manifest parsed:', elementId, 'levels:', levelCount);
                setTileStatus(video, ui('starting'), true);
                requestPlay(video, elementId);
            });

            hls.on(window.Hls.Events.LEVEL_LOADED, function () {
                requestPlay(video, elementId);
            });

            hls.on(window.Hls.Events.FRAG_BUFFERED, function (_event, data) {
                setTileStatus(video, null, false);
                requestPlay(video, elementId);
            });

            hls.on(window.Hls.Events.ERROR, function (_event, data) {
                if (!data) {
                    return;
                }

                console.warn(LOG, 'hls error:', elementId,
                    'type:', data.type,
                    'details:', data.details,
                    'fatal:', data.fatal);

                setTileStatus(video, ui('recovering'), true);

                if (!data.fatal) {
                    try { hls.startLoad(-1); } catch { }
                    return;
                }

                if (data.type === window.Hls.ErrorTypes.NETWORK_ERROR) {
                    try {
                        hls.startLoad(-1);
                    } catch {
                        scheduleRetry(elementId, source, RESTART_DELAY_MS);
                    }
                    return;
                }

                if (data.type === window.Hls.ErrorTypes.MEDIA_ERROR) {
                    try {
                        hls.recoverMediaError();
                    } catch {
                        scheduleRetry(elementId, source, RESTART_DELAY_MS);
                    }
                    return;
                }

                scheduleRetry(elementId, source, RESTART_DELAY_MS);
            });

            startPlaybackWatchdog(elementId, source);
            return;
        }

        if (canUseNativeHls(video)) {
            console.log(LOG, 'using native HLS:', elementId);
            video.src = playbackSource;
            players.set(elementId, { video: video, hls: null, source: source, watchdogId: null, retryTimerId: null });
            await safePlay(video, elementId);
            startPlaybackWatchdog(elementId, source);
            return;
        }

        console.error(LOG, 'hls.js is not available and native HLS is not supported:', elementId);
        players.set(elementId, { video: video, hls: null, source: source, watchdogId: null, retryTimerId: null });
        setTileStatus(video, ui('unavailable'), true);
        scheduleRetry(elementId, source, 5000);
    }

    async function ensure(elementId, source) {
        const video = document.getElementById(elementId);
        if (!video) {
            console.warn(LOG, 'video element not found for ensure:', elementId);
            return;
        }

        const player = players.get(elementId);
        if (!player || player.source !== source) {
            await init(elementId, source);
            return;
        }

        if (player.hls) {
            try { player.hls.startLoad(-1); } catch { }
        }

        if (video.readyState < 2) {
            setTileStatus(video, ui('waiting'), true);
        }

        await safePlay(video, elementId);
    }

    document.addEventListener('visibilitychange', function () {
        if (document.hidden) {
            return;
        }

        for (const [elementId, player] of players.entries()) {
            if (!player || !player.video) {
                continue;
            }

            requestPlay(player.video, elementId);
            if (player.hls) {
                try { player.hls.startLoad(-1); } catch { }
            }
        }
    });

    window.dreamineVmsHls = {
        version: '2026.12.29.1',
        init: init,
        ensure: ensure,
        ensureOrInit: ensure,
        destroy: destroy
    };
})();
