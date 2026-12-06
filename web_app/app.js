(() => {
  'use strict';

  const PEER_PREFIX = 'speedshare-web-v1-';
  const CHUNK_SIZE = 64 * 1024;
  const HIGH_WATER_MARK = 1024 * 1024;
  const LOW_WATER_MARK = 256 * 1024;
  const STORAGE_KEY_HISTORY = 'speedshare_web_history_v1';
  const STORAGE_KEY_SETTINGS = 'speedshare_web_settings_v1';
  const TAB_ORDER = ['nearby', 'activity', 'settings'];

  const state = {
    activeTab: 'nearby',
    deviceName: detectBrowserName(),
    darkMode: false,
    autoDownload: true,
    roomCode: generateRoomCode(),
    peer: null,
    peerReady: false,
    conn: null,
    peerName: '',
    queuedFiles: [],
    isSending: false,
    cancelSendFlag: false,
    txProgress: null,
    rxProgress: null,
    rxIncoming: null,
    rxChain: Promise.resolve(),
    sessionReceived: [],
    history: [],
    historyFilter: 'all',
  };

  function generateRoomCode() {
    return String(Math.floor(100000 + Math.random() * 900000));
  }

  function detectBrowserName() {
    const ua = navigator.userAgent || '';
    let os = 'Browser';
    if (/Windows/i.test(ua)) os = 'Windows';
    else if (/Macintosh|Mac OS X/i.test(ua)) os = 'Mac';
    else if (/Android/i.test(ua)) os = 'Android';
    else if (/iPhone|iPad|iPod/i.test(ua)) os = 'iPhone';
    else if (/Linux/i.test(ua)) os = 'Linux';
    const adjectives = ['Swift', 'Bright', 'Silent', 'Rapid', 'Solar', 'Nimbus'];
    const adj = adjectives[Math.floor(Math.random() * adjectives.length)];
    return `${adj} ${os}`;
  }

  function formatBytes(bytes) {
    if (!bytes || bytes <= 0) return '0 B';
    const units = ['B', 'KB', 'MB', 'GB', 'TB'];
    const i = Math.min(units.length - 1, Math.floor(Math.log(bytes) / Math.log(1024)));
    const val = bytes / Math.pow(1024, i);
    return `${val < 10 && i > 0 ? val.toFixed(1) : Math.round(val)} ${units[i]}`;
  }

  function formatSpeed(bps) {
    if (!bps || bps <= 0) return '';
    return `${formatBytes(bps)}/s`;
  }

  function formatEta(sec) {
    if (!sec || sec <= 0) return '';
    if (sec < 60) return `${Math.ceil(sec)}s left`;
    const m = Math.floor(sec / 60);
    const s = Math.round(sec % 60);
    return `${m}m ${s}s left`;
  }

  function escapeHtml(text) {
    return String(text ?? '')
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;')
      .replace(/'/g, '&#39;');
  }

  function showToast(msg, isError = false) {
    const el = document.getElementById('toast');
    if (!el) return;
    el.textContent = msg;
    el.className = `toast show${isError ? ' error' : ''}`;
    clearTimeout(showToast._timer);
    showToast._timer = setTimeout(() => {
      el.classList.remove('show');
    }, isError ? 3600 : 2200);
  }

  function loadPersisted() {
    try {
      const savedSettings = JSON.parse(localStorage.getItem(STORAGE_KEY_SETTINGS) || '{}');
      if (savedSettings.deviceName) state.deviceName = savedSettings.deviceName;
      if (typeof savedSettings.darkMode === 'boolean') state.darkMode = savedSettings.darkMode;
      else if (window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches) {
        state.darkMode = true;
      }
      if (typeof savedSettings.autoDownload === 'boolean') state.autoDownload = savedSettings.autoDownload;
    } catch (_) {}

    try {
      const hist = JSON.parse(localStorage.getItem(STORAGE_KEY_HISTORY) || '[]');
      if (Array.isArray(hist)) state.history = hist.slice(0, 200);
    } catch (_) {}
  }

  function saveSettings() {
    try {
      localStorage.setItem(
        STORAGE_KEY_SETTINGS,
        JSON.stringify({
          deviceName: state.deviceName,
          darkMode: state.darkMode,
          autoDownload: state.autoDownload,
        })
      );
    } catch (_) {}
  }

  function addHistoryEntry(entry) {
    state.history.unshift({
      id: `${Date.now()}_${Math.random().toString(16).slice(2)}`,
      timestamp: Date.now(),
      ...entry,
    });
    state.history = state.history.slice(0, 200);
    try {
      localStorage.setItem(STORAGE_KEY_HISTORY, JSON.stringify(state.history));
    } catch (_) {}
    renderHistory();
  }

  function applyTheme() {
    document.documentElement.setAttribute('data-theme', state.darkMode ? 'dark' : 'light');
    const sw = document.getElementById('switch-dark-mode');
    if (sw) sw.classList.toggle('on', state.darkMode);
  }

  function shareUrlForRoom(code) {
    const url = new URL(window.location.href);
    url.searchParams.set('room', code);
    url.hash = '';
    return url.toString();
  }

  function renderPairingCard() {
    const codeEl = document.getElementById('my-room-code');
    const linkEl = document.getElementById('share-link-text');
    const qrBox = document.getElementById('qr-box');
    const sidebarMeta = document.getElementById('sidebar-room-meta');
    const sidebarName = document.getElementById('sidebar-device-name');
    const badge = document.getElementById('p2p-status-badge');
    const badgeText = document.getElementById('p2p-status-text');

    if (sidebarName) sidebarName.textContent = state.deviceName;
    if (codeEl) codeEl.textContent = state.roomCode;

    const shareUrl = shareUrlForRoom(state.roomCode);
    if (linkEl) linkEl.textContent = shareUrl;

    if (qrBox) {
      if (typeof window.qrcode === 'function') {
        try {
          const qr = window.qrcode(0, 'M');
          qr.addData(shareUrl);
          qr.make();
          qrBox.innerHTML = qr.createSvgTag({ cellSize: 4, margin: 0 });
        } catch (_) {
          qrBox.textContent = shareUrl;
        }
      } else {
        qrBox.innerHTML = `<div style="font-size:12px; color:#566478; max-width:180px; word-break:break-all;">${escapeHtml(shareUrl)}</div>`;
      }
    }

    const connected = Boolean(state.conn && state.conn.open);
    const connectedCard = document.getElementById('connected-peer-card');
    const connectedName = document.getElementById('connected-peer-name');

    if (connected) {
      if (badge) badge.className = 'status-badge connected';
      if (badgeText) badgeText.textContent = `Connected · ${state.peerName || 'Peer'}`;
      if (sidebarMeta) sidebarMeta.textContent = `Connected to ${state.peerName || 'Peer'}`;
      if (connectedCard) connectedCard.classList.remove('hidden');
      if (connectedName) connectedName.textContent = `Connected to ${state.peerName || 'Peer device'}`;
    } else if (state.peerReady) {
      if (badge) badge.className = 'status-badge ready';
      if (badgeText) badgeText.textContent = `Code ${state.roomCode}`;
      if (sidebarMeta) sidebarMeta.textContent = `Code: ${state.roomCode}`;
      if (connectedCard) connectedCard.classList.add('hidden');
    } else {
      if (badge) badge.className = 'status-badge';
      if (badgeText) badgeText.textContent = 'Connecting…';
      if (sidebarMeta) sidebarMeta.textContent = 'Connecting to WebRTC…';
      if (connectedCard) connectedCard.classList.add('hidden');
    }

    renderSendDock();
  }

  function renderSendDock() {
    const listEl = document.getElementById('queued-files-list');
    const sendBtn = document.getElementById('btn-send-now');
    const clearBtn = document.getElementById('btn-clear-queue');
    const txArea = document.getElementById('tx-progress-area');
    const dropzone = document.getElementById('dropzone');
    const subEl = document.getElementById('send-dock-sub');
    const connected = Boolean(state.conn && state.conn.open);

    if (listEl) {
      listEl.innerHTML = state.queuedFiles
        .map((file, idx) => `
          <div class="row-tile">
            <div class="icon-box">📄</div>
            <div class="row-info">
              <div class="row-title" title="${escapeHtml(file.name)}">${escapeHtml(file.name)}</div>
              <div class="row-sub">${formatBytes(file.size)}</div>
            </div>
            <button type="button" class="icon-btn" title="Remove" onclick="removeQueuedFile(${idx})">✕</button>
          </div>
        `)
        .join('');
    }

    const totalSize = state.queuedFiles.reduce((sum, f) => sum + f.size, 0);
    if (subEl) {
      subEl.textContent = state.queuedFiles.length
        ? `${state.queuedFiles.length} file${state.queuedFiles.length > 1 ? 's' : ''} · ${formatBytes(totalSize)}`
        : 'Add or drop files, then connect or send directly';
    }

    if (dropzone) {
      dropzone.classList.toggle('hidden', state.isSending || state.queuedFiles.length > 0);
    }
    if (clearBtn) {
      clearBtn.classList.toggle('hidden', state.isSending || state.queuedFiles.length === 0);
    }

    if (txArea) {
      if (state.txProgress) {
        const p = state.txProgress;
        const pct = Math.round((p.ratio || 0) * 100);
        const meta = [formatSpeed(p.speedBps), formatEta(p.etaSec)].filter(Boolean).join(' · ');
        txArea.classList.remove('hidden');
        txArea.innerHTML = `
          <div class="card" style="background:var(--surface-2); border:none;">
            <div style="display:flex; justify-content:space-between; gap:8px; margin-bottom:8px;">
              <div class="row-title">${escapeHtml(p.label)}</div>
              <div style="font-size:13px; font-weight:700;">${pct}%</div>
            </div>
            <div class="progress-track">
              <div class="progress-fill ${p.done ? 'ok' : ''}" style="width:${pct}%"></div>
            </div>
            <div style="display:flex; justify-content:space-between; margin-top:8px; font-size:12.5px; color:var(--muted);">
              <span>${escapeHtml(p.detail || '')}</span>
              <span>${escapeHtml(meta)}</span>
            </div>
            ${p.done ? '' : '<button type="button" class="btn btn-sm btn-ghost btn-block" style="margin-top:10px;" onclick="cancelSending()">Cancel</button>'}
          </div>
        `;
      } else {
        txArea.classList.add('hidden');
        txArea.innerHTML = '';
      }
    }

    if (sendBtn) {
      if (state.isSending) {
        sendBtn.disabled = true;
        sendBtn.textContent = 'Sending…';
      } else if (!connected) {
        sendBtn.disabled = true;
        sendBtn.textContent = state.queuedFiles.length
          ? 'Connect a device to send'
          : 'Waiting for connection';
      } else if (!state.queuedFiles.length) {
        sendBtn.disabled = true;
        sendBtn.textContent = `Connected to ${state.peerName || 'peer'} — add files`;
      } else {
        sendBtn.disabled = false;
        sendBtn.textContent = `Send to ${state.peerName || 'peer'} (${state.queuedFiles.length})`;
      }
    }
  }

  function renderRxBanner() {
    const host = document.getElementById('rx-banner-host');
    if (!host) return;
    if (!state.rxProgress) {
      host.innerHTML = '';
      return;
    }
    const p = state.rxProgress;
    const pct = Math.round((p.ratio || 0) * 100);
    const meta = [formatSpeed(p.speedBps), formatEta(p.etaSec)].filter(Boolean).join(' · ');
    host.innerHTML = `
      <div class="card card-soft-ok" style="margin-bottom:16px;">
        <div style="display:flex; justify-content:space-between; gap:8px; margin-bottom:8px;">
          <div class="row-title">${escapeHtml(p.label)}</div>
          <div style="font-size:13px; font-weight:700;">${pct}%</div>
        </div>
        <div class="progress-track">
          <div class="progress-fill ok" style="width:${pct}%"></div>
        </div>
        <div style="display:flex; justify-content:space-between; margin-top:8px; font-size:12.5px; color:var(--muted);">
          <span>${escapeHtml(p.detail || '')}</span>
          <span>${escapeHtml(meta)}</span>
        </div>
      </div>
    `;
  }

  function renderSessionReceived() {
    const card = document.getElementById('session-received-card');
    const list = document.getElementById('session-received-list');
    if (!card || !list) return;
    if (!state.sessionReceived.length) {
      card.classList.add('hidden');
      list.innerHTML = '';
      return;
    }
    card.classList.remove('hidden');
    list.innerHTML = state.sessionReceived
      .map(
        (item, idx) => `
        <div class="row-tile">
          <div class="icon-box ok">✓</div>
          <div class="row-info">
            <div class="row-title" title="${escapeHtml(item.name)}">${escapeHtml(item.name)}</div>
            <div class="row-sub">${formatBytes(item.size)} · From ${escapeHtml(item.peer)}</div>
          </div>
          <a class="btn btn-sm btn-ok" href="${item.url}" download="${escapeHtml(item.name)}" data-idx="${idx}">Save</a>
        </div>
      `
      )
      .join('');
  }

  function renderHistory() {
    const container = document.getElementById('history-list');
    if (!container) return;

    document.querySelectorAll('[data-filter]').forEach((btn) => {
      btn.classList.toggle('active', btn.dataset.filter === state.historyFilter);
    });

    const filtered = state.history.filter((h) => {
      if (state.historyFilter === 'out') return h.direction === 'out';
      if (state.historyFilter === 'in') return h.direction === 'in';
      return true;
    });

    if (!filtered.length) {
      container.innerHTML = `
        <div class="card" style="text-align:center; padding:32px 18px;">
          <div class="card-title">No transfers yet</div>
          <div class="card-sub">Files you send or receive in your browser appear here.</div>
        </div>
      `;
      return;
    }

    container.innerHTML = filtered
      .map((item) => {
        const isIn = item.direction === 'in';
        const d = new Date(item.timestamp);
        const timeText = d.toLocaleTimeString([], { hour: '2-digit', minute: '2-digit' });
        return `
          <div class="row-tile">
            <div class="icon-box ${isIn ? 'ok' : ''}">${isIn ? '↓' : '↑'}</div>
            <div class="row-info">
              <div class="row-title" title="${escapeHtml(item.name)}">${escapeHtml(item.name)}</div>
              <div class="row-sub">${isIn ? 'From' : 'To'} ${escapeHtml(item.peer)} · ${formatBytes(item.size)} · ${timeText}</div>
            </div>
          </div>
        `;
      })
      .join('');
  }

  function switchTab(tab) {
    if (!TAB_ORDER.includes(tab)) return;
    state.activeTab = tab;
    document.querySelectorAll('.tab-view').forEach((sec) => {
      sec.classList.toggle('hidden', sec.id !== `tab-${tab}`);
    });
    document.querySelectorAll('[data-tab]').forEach((btn) => {
      btn.classList.toggle('active', btn.dataset.tab === tab);
    });
  }

  async function ensureExternalScripts() {
    function loadScript(src) {
      return new Promise((resolve) => {
        const s = document.createElement('script');
        s.src = src;
        s.async = true;
        s.onload = () => resolve(true);
        s.onerror = () => resolve(false);
        document.head.appendChild(s);
      });
    }
    if (typeof window.Peer !== 'function') {
      await loadScript('https://cdn.jsdelivr.net/npm/peerjs@1.5.4/dist/peerjs.min.js');
    }
    if (typeof window.qrcode !== 'function') {
      await loadScript('https://unpkg.com/qrcode-generator@1.4.4/qrcode.js');
    }
  }

  async function initPeer(roomToAutoJoin = null) {
    await ensureExternalScripts();
    if (typeof window.Peer !== 'function') {
      showToast('Could not load WebRTC signaling client', true);
      return;
    }

    try {
      state.peer?.destroy();
    } catch (_) {}

    state.peerReady = false;
    renderPairingCard();

    const peer = new window.Peer(PEER_PREFIX + state.roomCode, {
      debug: 1,
      config: {
        iceServers: [
          { urls: 'stun:stun.l.google.com:19302' },
          { urls: 'stun:stun1.l.google.com:19302' },
          { urls: 'stun:global.stun.twilio.com:3478' },
        ],
      },
    });
    state.peer = peer;

    peer.on('open', () => {
      state.peerReady = true;
      renderPairingCard();
      if (roomToAutoJoin && /^\d{6}$/.test(roomToAutoJoin) && roomToAutoJoin !== state.roomCode) {
        const inp = document.getElementById('join-code-input');
        if (inp) inp.value = roomToAutoJoin;
        connectToRoom(roomToAutoJoin);
      }
    });

    peer.on('connection', (incomingConn) => {
      attachConnection(incomingConn);
    });

    peer.on('error', (err) => {
      if (err && err.type === 'unavailable-id') {
        state.roomCode = generateRoomCode();
        initPeer(roomToAutoJoin);
        return;
      }
      if (err && err.type === 'peer-unavailable') {
        showToast('No device found for that room code', true);
      } else {
        showToast(`Connection notice: ${err?.message || err?.type || 'Network error'}`, true);
      }
      const btn = document.getElementById('btn-join-room');
      if (btn) {
        btn.disabled = false;
        btn.textContent = 'Connect';
      }
    });

    peer.on('disconnected', () => {
      if (!peer.destroyed) {
        try {
          peer.reconnect();
        } catch (_) {}
      }
    });
  }

  function attachConnection(conn) {
    if (state.conn && state.conn !== conn) {
      try {
        state.conn.close();
      } catch (_) {}
    }

    state.conn = conn;
    state.peerName = 'Peer device';

    const onOpen = () => {
      if (conn.dataChannel) {
        conn.dataChannel.binaryType = 'arraybuffer';
      }
      sendControl(conn, { t: 'hello', name: state.deviceName });
      const btn = document.getElementById('btn-join-room');
      if (btn) {
        btn.disabled = false;
        btn.textContent = 'Connect';
      }
      renderPairingCard();
      showToast('Connected! Ready to share files.');
    };

    if (conn.open) {
      onOpen();
    } else {
      conn.on('open', onOpen);
    }

    conn.on('data', (payload) => {
      state.rxChain = state.rxChain.then(() => handleIncomingData(payload)).catch(() => {});
    });

    conn.on('close', () => {
      if (state.conn === conn) {
        state.conn = null;
        state.peerName = '';
        state.isSending = false;
        state.rxIncoming = null;
        renderPairingCard();
        showToast('Peer disconnected');
      }
    });

    conn.on('error', () => {
      showToast('Peer connection error', true);
    });
  }

  function sendControl(conn, obj) {
    if (!conn || !conn.open) return;
    conn.send(JSON.stringify(obj));
  }

  function connectToRoom(code) {
    const clean = String(code || '').trim();
    if (!/^\d{6}$/.test(clean)) {
      showToast('Enter a valid 6-digit code', true);
      return;
    }
    if (!state.peerReady || !state.peer) {
      showToast('Still connecting to signaling network…', true);
      return;
    }
    if (clean === state.roomCode) {
      showToast('That is this browser’s own code', true);
      return;
    }
    const btn = document.getElementById('btn-join-room');
    if (btn) {
      btn.disabled = true;
      btn.textContent = 'Connecting…';
    }
    const conn = state.peer.connect(PEER_PREFIX + clean, {
      reliable: true,
      serialization: 'raw',
    });
    attachConnection(conn);
  }

  async function waitForBufferDrain(dc) {
    if (!dc || dc.bufferedAmount <= HIGH_WATER_MARK) return;
    try {
      dc.bufferedAmountLowThreshold = LOW_WATER_MARK;
    } catch (_) {}
    await new Promise((resolve) => {
      let settled = false;
      const done = () => {
        if (settled) return;
        settled = true;
        dc.removeEventListener('bufferedamountlow', done);
        clearTimeout(timer);
        resolve();
      };
      const timer = setTimeout(done, 40);
      dc.addEventListener('bufferedamountlow', done, { once: true });
    });
  }

  async function sendQueuedFiles() {
    const conn = state.conn;
    if (!conn || !conn.open || !state.queuedFiles.length || state.isSending) return;

    state.isSending = true;
    state.cancelSendFlag = false;
    const files = [...state.queuedFiles];
    const totalBytesAll = files.reduce((a, b) => a + b.size, 0);
    let sentTotalAll = 0;
    let sampleTime = performance.now();
    let sampleBytes = 0;
    let speedBps = 0;
    let etaSec = 0;
    let lastUi = 0;

    renderSendDock();

    try {
      for (let i = 0; i < files.length; i++) {
        const file = files[i];
        const transferId = `${Date.now()}_${i}`;
        sendControl(conn, {
          t: 'meta',
          id: transferId,
          name: file.name,
          size: file.size,
          mime: file.type || 'application/octet-stream',
          index: i,
          total: files.length,
        });

        let offset = 0;
        while (offset < file.size) {
          if (state.cancelSendFlag || !conn.open) {
            sendControl(conn, { t: 'cancel', id: transferId });
            throw new Error('Transfer cancelled');
          }

          await waitForBufferDrain(conn.dataChannel);

          const end = Math.min(offset + CHUNK_SIZE, file.size);
          const buf = await file.slice(offset, end).arrayBuffer();
          conn.send(buf);

          const len = end - offset;
          offset = end;
          sentTotalAll += len;
          sampleBytes += len;

          const now = performance.now();
          if (now - sampleTime >= 300 && sampleBytes > 0) {
            speedBps = sampleBytes / ((now - sampleTime) / 1000);
            const rem = totalBytesAll - sentTotalAll;
            etaSec = speedBps > 0 ? rem / speedBps : 0;
            sampleTime = now;
            sampleBytes = 0;
          }

          if (now - lastUi >= 60 || offset === file.size) {
            lastUi = now;
            state.txProgress = {
              label: `Sending to ${state.peerName || 'peer'}`,
              detail: `${file.name} (${i + 1}/${files.length})`,
              ratio: totalBytesAll > 0 ? sentTotalAll / totalBytesAll : 1,
              speedBps,
              etaSec,
              done: false,
            };
            renderSendDock();
          }
        }

        await waitForBufferDrain(conn.dataChannel);
        sendControl(conn, { t: 'eof', id: transferId });

        addHistoryEntry({
          name: file.name,
          size: file.size,
          direction: 'out',
          peer: state.peerName || 'Peer browser',
        });
      }

      state.txProgress = {
        label: `Sent ${files.length} file${files.length > 1 ? 's' : ''} to ${state.peerName || 'peer'}`,
        detail: formatBytes(totalBytesAll),
        ratio: 1,
        speedBps: 0,
        etaSec: 0,
        done: true,
      };
      state.queuedFiles = [];
      showToast('All files sent');
    } catch (e) {
      state.txProgress = null;
      showToast(e?.message || 'Transfer interrupted', true);
    } finally {
      state.isSending = false;
      state.cancelSendFlag = false;
      renderSendDock();
    }
  }

  async function handleIncomingData(data) {
    if (typeof data === 'string') {
      let msg;
      try {
        msg = JSON.parse(data);
      } catch (_) {
        return;
      }

      if (msg.t === 'hello') {
        state.peerName = String(msg.name || 'Peer device').slice(0, 60);
        renderPairingCard();
        return;
      }

      if (msg.t === 'meta') {
        state.rxIncoming = {
          id: msg.id,
          name: String(msg.name || 'file'),
          size: Number(msg.size || 0),
          mime: String(msg.mime || 'application/octet-stream'),
          index: Number(msg.index || 0),
          total: Number(msg.total || 1),
          chunks: [],
          received: 0,
          sampleTime: performance.now(),
          sampleBytes: 0,
          speedBps: 0,
          etaSec: 0,
          lastUi: 0,
        };
        state.rxProgress = {
          label: `Receiving from ${state.peerName || 'peer'}`,
          detail: `${state.rxIncoming.name} (${state.rxIncoming.index + 1}/${state.rxIncoming.total})`,
          ratio: 0,
          speedBps: 0,
          etaSec: 0,
        };
        renderRxBanner();
        return;
      }

      if (msg.t === 'eof' && state.rxIncoming && state.rxIncoming.id === msg.id) {
        const cur = state.rxIncoming;
        state.rxIncoming = null;
        state.rxProgress = null;
        renderRxBanner();

        const blob = new Blob(cur.chunks, { type: cur.mime });
        const url = URL.createObjectURL(blob);
        state.sessionReceived.unshift({
          name: cur.name,
          size: cur.received,
          url,
          peer: state.peerName || 'Peer device',
        });
        state.sessionReceived = state.sessionReceived.slice(0, 40);
        renderSessionReceived();

        addHistoryEntry({
          name: cur.name,
          size: cur.received,
          direction: 'in',
          peer: state.peerName || 'Peer browser',
        });

        if (state.autoDownload) {
          const a = document.createElement('a');
          a.href = url;
          a.download = cur.name;
          document.body.appendChild(a);
          a.click();
          document.body.removeChild(a);
        }

        showToast(`Received ${cur.name}`);
        return;
      }

      if (msg.t === 'cancel') {
        state.rxIncoming = null;
        state.rxProgress = null;
        renderRxBanner();
        showToast('Sender cancelled transfer', true);
      }
      return;
    }

    if (!state.rxIncoming) return;
    let buf = data;
    if (data instanceof Blob) {
      buf = await data.arrayBuffer();
    } else if (data && data.buffer instanceof ArrayBuffer) {
      buf = data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength);
    }
    if (!(buf instanceof ArrayBuffer)) return;

    const cur = state.rxIncoming;
    cur.chunks.push(buf);
    cur.received += buf.byteLength;
    cur.sampleBytes += buf.byteLength;

    const now = performance.now();
    if (now - cur.sampleTime >= 300 && cur.sampleBytes > 0) {
      cur.speedBps = cur.sampleBytes / ((now - cur.sampleTime) / 1000);
      cur.etaSec = cur.speedBps > 0 && cur.size > cur.received ? (cur.size - cur.received) / cur.speedBps : 0;
      cur.sampleTime = now;
      cur.sampleBytes = 0;
    }

    if (now - cur.lastUi >= 60 || cur.received >= cur.size) {
      cur.lastUi = now;
      state.rxProgress = {
        label: `Receiving from ${state.peerName || 'peer'}`,
        detail: `${cur.name} (${cur.index + 1}/${cur.total})`,
        ratio: cur.size > 0 ? Math.min(0.999, cur.received / cur.size) : 1,
        speedBps: cur.speedBps,
        etaSec: cur.etaSec,
      };
      renderRxBanner();
    }
  }

  // Expose handlers to HTML buttons cleanly
  window.switchTab = switchTab;
  window.sendQueuedFiles = sendQueuedFiles;
  window.cancelSending = () => {
    state.cancelSendFlag = true;
  };
  window.removeQueuedFile = (idx) => {
    if (state.isSending) return;
    state.queuedFiles.splice(idx, 1);
    renderSendDock();
  };
  window.clearQueuedFiles = () => {
    if (state.isSending) return;
    state.queuedFiles = [];
    state.txProgress = null;
    renderSendDock();
  };
  window.connectWithCode = () => {
    const inp = document.getElementById('join-code-input');
    connectToRoom(inp ? inp.value : '');
  };
  window.disconnectPeer = () => {
    try {
      state.conn?.close();
    } catch (_) {}
    state.conn = null;
    state.peerName = '';
    renderPairingCard();
  };
  window.regenerateRoomCode = () => {
    state.roomCode = generateRoomCode();
    initPeer();
  };
  window.copyShareLink = async () => {
    const link = shareUrlForRoom(state.roomCode);
    try {
      await navigator.clipboard.writeText(link);
      showToast('Link copied');
    } catch (_) {
      showToast(link);
    }
  };
  window.setHistoryFilter = (f) => {
    state.historyFilter = f;
    renderHistory();
  };
  window.clearHistory = () => {
    state.history = [];
    try {
      localStorage.removeItem(STORAGE_KEY_HISTORY);
    } catch (_) {}
    renderHistory();
    showToast('History cleared');
  };
  window.updateDeviceName = (name) => {
    const clean = String(name || '').trim();
    if (!clean) return;
    state.deviceName = clean;
    saveSettings();
    renderPairingCard();
    if (state.conn && state.conn.open) {
      sendControl(state.conn, { t: 'hello', name: state.deviceName });
    }
  };
  window.shuffleDeviceName = () => {
    state.deviceName = detectBrowserName();
    const inp = document.getElementById('device-name-input');
    if (inp) inp.value = state.deviceName;
    saveSettings();
    renderPairingCard();
  };
  window.toggleDarkMode = () => {
    state.darkMode = !state.darkMode;
    saveSettings();
    applyTheme();
  };
  window.toggleAutoDownload = () => {
    state.autoDownload = !state.autoDownload;
    saveSettings();
    const sw = document.getElementById('switch-auto-dl');
    if (sw) sw.classList.toggle('on', state.autoDownload);
  };

  function setupListeners() {
    const picker = document.getElementById('file-picker');
    if (picker) {
      picker.addEventListener('change', (e) => {
        const picked = Array.from(e.target.files || []);
        if (picked.length) {
          state.txProgress = null;
          state.queuedFiles.push(...picked);
          renderSendDock();
        }
        e.target.value = '';
      });
    }

    const dz = document.getElementById('dropzone');
    const mainPane = document.getElementById('main-pane');
    [dz, mainPane].forEach((target) => {
      if (!target) return;
      ['dragenter', 'dragover'].forEach((evt) =>
        target.addEventListener(evt, (e) => {
          e.preventDefault();
          e.stopPropagation();
          if (dz) dz.classList.add('dragover');
        })
      );
      ['dragleave', 'drop'].forEach((evt) =>
        target.addEventListener(evt, (e) => {
          e.preventDefault();
          e.stopPropagation();
          if (dz) dz.classList.remove('dragover');
        })
      );
    });

    if (mainPane) {
      mainPane.addEventListener('drop', (e) => {
        const dropped = Array.from(e.dataTransfer?.files || []);
        if (dropped.length) {
          state.txProgress = null;
          state.queuedFiles.push(...dropped);
          switchTab('nearby');
          renderSendDock();
          showToast(`Added ${dropped.length} file${dropped.length > 1 ? 's' : ''}`);
        }
      });

      // Swipe navigation on mobile viewports
      let touchStartX = 0;
      let touchStartY = 0;
      mainPane.addEventListener(
        'touchstart',
        (e) => {
          if (e.touches.length !== 1) return;
          touchStartX = e.touches[0].clientX;
          touchStartY = e.touches[0].clientY;
        },
        { passive: true }
      );
      mainPane.addEventListener(
        'touchend',
        (e) => {
          if (window.innerWidth >= 720 || e.changedTouches.length !== 1) return;
          const dx = e.changedTouches[0].clientX - touchStartX;
          const dy = e.changedTouches[0].clientY - touchStartY;
          if (Math.abs(dx) < 64 || Math.abs(dx) < Math.abs(dy) * 1.4) return;
          const curIdx = TAB_ORDER.indexOf(state.activeTab);
          if (dx < 0 && curIdx + 1 < TAB_ORDER.length) {
            switchTab(TAB_ORDER[curIdx + 1]);
          } else if (dx > 0 && curIdx - 1 >= 0) {
            switchTab(TAB_ORDER[curIdx - 1]);
          }
        },
        { passive: true }
      );
    }

    const joinInp = document.getElementById('join-code-input');
    if (joinInp) {
      joinInp.addEventListener('keydown', (e) => {
        if (e.key === 'Enter') window.connectWithCode();
      });
    }
  }

  document.addEventListener('DOMContentLoaded', () => {
    loadPersisted();
    applyTheme();

    const nameInp = document.getElementById('device-name-input');
    if (nameInp) nameInp.value = state.deviceName;
    const dlSw = document.getElementById('switch-auto-dl');
    if (dlSw) dlSw.classList.toggle('on', state.autoDownload);

    setupListeners();
    renderHistory();
    renderPairingCard();

    const params = new URLSearchParams(window.location.search);
    const autoRoom = params.get('room');
    initPeer(autoRoom);
  });
})();
