(() => {
  'use strict';

  const PEER_PREFIX = 'speedshare-web-v1-';
  const CHUNK_SIZE = 64 * 1024;
  const HIGH_WATER_MARK = 1024 * 1024;
  const LOW_WATER_MARK = 256 * 1024;
  const MAX_RECEIVE_FILE_BYTES = 500 * 1024 * 1024; // 500 MiB browser memory guard
  const STORAGE_KEY_HISTORY = 'speedshare_web_history_v1';
  const STORAGE_KEY_SETTINGS = 'speedshare_web_settings_v1';
  const TAB_ORDER = ['nearby', 'activity', 'settings'];
  const ACTIVE_MIME_TYPES = new Set([
    'text/html',
    'application/xhtml+xml',
    'image/svg+xml',
    'text/xml',
    'application/xml',
    'application/javascript',
    'text/javascript',
  ]);

  const state = {
    activeTab: 'nearby',
    deviceName: detectBrowserName(),
    darkMode: prefersDarkScheme(),
    autoDownload: false,
    roomCode: generateRoomCode(),
    peer: null,
    peerReady: false,
    conn: null,
    isOutgoing: false,
    peerApproved: false,
    pendingIncoming: null, // { conn, peerName }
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

  function prefersDarkScheme() {
    return Boolean(window.matchMedia && window.matchMedia('(prefers-color-scheme: dark)').matches);
  }

  function generateRoomCode() {
    if (window.crypto && typeof window.crypto.getRandomValues === 'function') {
      const buf = new Uint32Array(1);
      window.crypto.getRandomValues(buf);
      return String(100000 + (buf[0] % 900000));
    }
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

  function sanitizeFilename(rawName) {
    const base = String(rawName || 'file')
      .replace(/^.*[\\/]/, '')
      .replace(/[\u0000-\u001F\u007F]/g, '')
      .replace(/^\.+/, '')
      .trim();
    return (base || 'received-file').slice(0, 180);
  }

  function safeDownloadMime(rawMime) {
    const normalized = String(rawMime || '')
      .split(';')[0]
      .trim()
      .toLowerCase();
    if (!normalized || ACTIVE_MIME_TYPES.has(normalized)) {
      return 'application/octet-stream';
    }
    return normalized;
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
      if (savedSettings.deviceName) {
        state.deviceName = String(savedSettings.deviceName).slice(0, 40);
      }
      if (typeof savedSettings.darkMode === 'boolean') {
        state.darkMode = savedSettings.darkMode;
      }
      if (typeof savedSettings.autoDownload === 'boolean') {
        state.autoDownload = savedSettings.autoDownload;
      }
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

  function syncSettingsUi() {
    document.documentElement.setAttribute('data-theme', state.darkMode ? 'dark' : 'light');

    const nameInp = document.getElementById('device-name-input');
    if (nameInp && document.activeElement !== nameInp) {
      nameInp.value = state.deviceName;
    }

    const darkSw = document.getElementById('switch-dark-mode');
    if (darkSw) {
      darkSw.classList.toggle('on', state.darkMode);
      darkSw.setAttribute('aria-checked', String(state.darkMode));
    }

    const dlSw = document.getElementById('switch-auto-dl');
    if (dlSw) {
      dlSw.classList.toggle('on', state.autoDownload);
      dlSw.setAttribute('aria-checked', String(state.autoDownload));
    }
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

  function shareUrlForRoom(code) {
    const url = new URL(window.location.href);
    url.search = '';
    url.hash = '';
    url.searchParams.set('room', code);
    return url.toString();
  }

  function renderPendingRequestBanner() {
    const host = document.getElementById('incoming-request-host');
    if (!host) return;

    const pending = state.pendingIncoming;
    if (!pending) {
      host.innerHTML = '';
      return;
    }

    const name = escapeHtml(pending.peerName || 'Unknown device');
    host.innerHTML = `
      <div class="card card-soft-warn" role="region" aria-label="Incoming connection request" style="margin-bottom:16px;">
        <div style="display:flex; align-items:center; justify-content:space-between; gap:12px; flex-wrap:wrap;">
          <div style="min-width:0; flex:1;">
            <div class="card-title">${name} wants to connect</div>
            <div class="card-sub">Only accept connections from devices you recognize.</div>
          </div>
          <div style="display:flex; gap:8px;">
            <button type="button" class="btn btn-sm btn-ghost" data-action="decline-peer">Decline</button>
            <button type="button" class="btn btn-sm btn-primary" data-action="accept-peer">Accept</button>
          </div>
        </div>
      </div>
    `;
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

    const openConn = Boolean(state.conn && state.conn.open);
    const readyTransfer = openConn && state.peerApproved;
    const connectedCard = document.getElementById('connected-peer-card');
    const connectedName = document.getElementById('connected-peer-name');
    const connectedSub = document.getElementById('connected-peer-sub');

    if (readyTransfer) {
      if (badge) badge.className = 'status-badge connected';
      if (badgeText) badgeText.textContent = `Connected · ${state.peerName || 'Peer'}`;
      if (sidebarMeta) sidebarMeta.textContent = `Connected to ${state.peerName || 'Peer'}`;
      if (connectedCard) connectedCard.classList.remove('hidden');
      if (connectedName) connectedName.textContent = `Connected to ${state.peerName || 'Peer device'}`;
      if (connectedSub) connectedSub.textContent = 'Approved · ready to send & receive';
    } else if (openConn && !state.peerApproved) {
      if (badge) badge.className = 'status-badge ready';
      if (badgeText) badgeText.textContent = 'Awaiting approval…';
      if (sidebarMeta) sidebarMeta.textContent = 'Waiting for peer approval';
      if (connectedCard) connectedCard.classList.remove('hidden');
      if (connectedName) connectedName.textContent = 'Waiting for peer approval…';
      if (connectedSub) connectedSub.textContent = 'Ask the other device to tap Accept';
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

    renderPendingRequestBanner();
    renderSendDock();
  }

  function renderSendDock() {
    const listEl = document.getElementById('queued-files-list');
    const sendBtn = document.getElementById('btn-send-now');
    const clearBtn = document.getElementById('btn-clear-queue');
    const txArea = document.getElementById('tx-progress-area');
    const dropzone = document.getElementById('dropzone');
    const subEl = document.getElementById('send-dock-sub');
    const connected = Boolean(state.conn && state.conn.open && state.peerApproved);

    if (listEl) {
      listEl.innerHTML = state.queuedFiles
        .map((file, idx) => `
          <div class="row-tile">
            <div class="icon-box" aria-hidden="true">📄</div>
            <div class="row-info">
              <div class="row-title" title="${escapeHtml(file.name)}">${escapeHtml(file.name)}</div>
              <div class="row-sub">${formatBytes(file.size)}</div>
            </div>
            <button type="button" class="icon-btn" title="Remove file" aria-label="Remove ${escapeHtml(file.name)}" data-action="remove-file" data-idx="${idx}">✕</button>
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
            ${p.done ? '' : '<button type="button" class="btn btn-sm btn-ghost btn-block" style="margin-top:10px;" data-action="cancel-send">Cancel</button>'}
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
      } else if (state.conn && state.conn.open && !state.peerApproved) {
        sendBtn.disabled = true;
        sendBtn.textContent = 'Waiting for peer approval…';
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
          <div class="icon-box ok" aria-hidden="true">✓</div>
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
      const isSelected = btn.dataset.filter === state.historyFilter;
      btn.classList.toggle('active', isSelected);
      btn.setAttribute('aria-selected', String(isSelected));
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
            <div class="icon-box ${isIn ? 'ok' : ''}" aria-hidden="true">${isIn ? '↓' : '↑'}</div>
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
      const active = btn.dataset.tab === tab;
      btn.classList.toggle('active', active);
      if (active) btn.setAttribute('aria-current', 'page');
      else btn.removeAttribute('aria-current');
    });
  }

  function resetJoinButton() {
    const btn = document.getElementById('btn-join-room');
    if (btn) {
      btn.disabled = false;
      btn.textContent = 'Connect';
    }
  }

  function clearPendingIncoming(sendRejection = false) {
    const pending = state.pendingIncoming;
    state.pendingIncoming = null;
    if (!pending) return;
    if (sendRejection && pending.conn && pending.conn.open) {
      sendControl(pending.conn, { t: 'rejected' });
    }
    setTimeout(() => {
      try {
        pending.conn.close();
      } catch (_) {}
    }, 50);
  }

  function initPeer(roomToAutoJoin = null) {
    if (typeof window.Peer !== 'function') {
      showToast('Could not load local WebRTC signaling module', true);
      return;
    }

    try {
      clearPendingIncoming(false);
      state.peer?.destroy();
    } catch (_) {}

    state.peerReady = false;
    state.conn = null;
    state.peerApproved = false;
    state.isOutgoing = false;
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
      handleIncomingConnectionRequest(incomingConn);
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
      resetJoinButton();
    });

    peer.on('disconnected', () => {
      if (!peer.destroyed) {
        try {
          peer.reconnect();
        } catch (_) {}
      }
    });
  }

  function handleIncomingConnectionRequest(incomingConn) {
    clearPendingIncoming(false);

    const entry = {
      conn: incomingConn,
      peerName: 'Incoming browser',
      accepted: false,
    };
    state.pendingIncoming = entry;
    renderPendingRequestBanner();

    if (incomingConn.dataChannel) {
      incomingConn.dataChannel.binaryType = 'arraybuffer';
    }

    incomingConn.on('data', (payload) => {
      if (entry.accepted) {
        state.rxChain = state.rxChain.then(() => handleIncomingData(incomingConn, payload)).catch(() => {});
        return;
      }
      if (typeof payload !== 'string') return;
      try {
        const msg = JSON.parse(payload);
        if (msg && msg.t === 'hello' && msg.name) {
          entry.peerName = String(msg.name).slice(0, 60);
          renderPendingRequestBanner();
        }
      } catch (_) {}
    });

    incomingConn.on('close', () => {
      if (state.pendingIncoming === entry) {
        state.pendingIncoming = null;
        renderPendingRequestBanner();
      }
      if (state.conn === incomingConn) {
        handleActiveClose(incomingConn);
      }
    });

    incomingConn.on('error', () => {
      if (state.pendingIncoming === entry) {
        state.pendingIncoming = null;
        renderPendingRequestBanner();
      }
      if (state.conn === incomingConn) {
        showToast('Peer connection error', true);
      }
    });
  }

  function acceptPendingIncoming() {
    const pending = state.pendingIncoming;
    if (!pending) return;

    state.pendingIncoming = null;
    pending.accepted = true;

    if (state.conn && state.conn !== pending.conn) {
      try {
        state.conn.close();
      } catch (_) {}
    }

    state.conn = pending.conn;
    state.isOutgoing = false;
    state.peerApproved = true;
    state.peerName = pending.peerName || 'Peer device';

    if (pending.conn.dataChannel) {
      pending.conn.dataChannel.binaryType = 'arraybuffer';
    }
    sendControl(pending.conn, { t: 'hello', name: state.deviceName, approved: true });
    resetJoinButton();
    renderPairingCard();
    showToast(`Connected to ${state.peerName}`);
  }

  function declinePendingIncoming() {
    if (!state.pendingIncoming) return;
    clearPendingIncoming(true);
    renderPendingRequestBanner();
    showToast('Declined connection request');
  }

  function attachOutgoingConnection(conn) {
    if (state.conn && state.conn !== conn) {
      try {
        state.conn.close();
      } catch (_) {}
    }

    state.conn = conn;
    state.isOutgoing = true;
    state.peerApproved = false;
    state.peerName = 'Peer device';
    let wasRejected = false;

    const onOpen = () => {
      if (conn.dataChannel) {
        conn.dataChannel.binaryType = 'arraybuffer';
      }
      sendControl(conn, { t: 'hello', name: state.deviceName });
      resetJoinButton();
      renderPairingCard();
      showToast('Connected — waiting for peer to tap Accept');
    };

    if (conn.open) {
      onOpen();
    } else {
      conn.on('open', onOpen);
    }

    conn.on('data', (payload) => {
      if (typeof payload === 'string') {
        try {
          const msg = JSON.parse(payload);
          if (msg && msg.t === 'rejected') {
            wasRejected = true;
            try {
              conn.close();
            } catch (_) {}
            return;
          }
        } catch (_) {}
      }
      state.rxChain = state.rxChain.then(() => handleIncomingData(conn, payload)).catch(() => {});
    });

    conn.on('close', () => {
      if (state.conn === conn) {
        handleActiveClose(conn, wasRejected);
      }
    });

    conn.on('error', () => {
      resetJoinButton();
      showToast('Peer connection error', true);
    });
  }

  function handleActiveClose(conn, wasRejected = false) {
    if (state.conn !== conn) return;
    state.conn = null;
    state.peerName = '';
    state.peerApproved = false;
    state.isOutgoing = false;
    state.isSending = false;
    state.rxIncoming = null;
    state.rxProgress = null;
    resetJoinButton();
    renderRxBanner();
    renderPairingCard();
    showToast(wasRejected ? 'Peer declined the connection request' : 'Peer disconnected', wasRejected);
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
    attachOutgoingConnection(conn);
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
    if (!conn || !conn.open || !state.peerApproved || !state.queuedFiles.length || state.isSending) return;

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
          name: sanitizeFilename(file.name),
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

  function revokeSessionUrls(items) {
    items.forEach((item) => {
      if (item && item.url) {
        try {
          URL.revokeObjectURL(item.url);
        } catch (_) {}
      }
    });
  }

  async function handleIncomingData(conn, data) {
    if (conn !== state.conn) return;

    if (typeof data === 'string') {
      let msg;
      try {
        msg = JSON.parse(data);
      } catch (_) {
        return;
      }

      if (msg.t === 'hello') {
        state.peerName = String(msg.name || 'Peer device').slice(0, 60);
        if (state.isOutgoing && msg.approved === true && !state.peerApproved) {
          state.peerApproved = true;
          showToast(`Connected to ${state.peerName}! Ready to share files.`);
        }
        renderPairingCard();
        return;
      }

      if (!state.peerApproved) return;

      if (msg.t === 'meta') {
        const declaredSize = Number(msg.size || 0);
        if (!Number.isFinite(declaredSize) || declaredSize < 0 || declaredSize > MAX_RECEIVE_FILE_BYTES) {
          sendControl(conn, { t: 'cancel', id: msg.id });
          showToast('Rejected file over 500 MB browser memory limit', true);
          return;
        }
        state.rxIncoming = {
          id: msg.id,
          name: sanitizeFilename(msg.name),
          size: declaredSize,
          mime: safeDownloadMime(msg.mime),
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
        cur.chunks = [];
        const url = URL.createObjectURL(blob);
        state.sessionReceived.unshift({
          name: cur.name,
          size: cur.received,
          url,
          peer: state.peerName || 'Peer device',
        });
        if (state.sessionReceived.length > 40) {
          revokeSessionUrls(state.sessionReceived.slice(40));
          state.sessionReceived = state.sessionReceived.slice(0, 40);
        }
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

    if (!state.peerApproved || !state.rxIncoming) return;
    let buf = data;
    if (data instanceof Blob) {
      buf = await data.arrayBuffer();
    } else if (data && data.buffer instanceof ArrayBuffer) {
      buf = data.buffer.slice(data.byteOffset, data.byteOffset + data.byteLength);
    }
    if (!(buf instanceof ArrayBuffer)) return;

    const cur = state.rxIncoming;
    const nextReceived = cur.received + buf.byteLength;
    const maxExpected = cur.size > 0 ? Math.min(MAX_RECEIVE_FILE_BYTES, cur.size + CHUNK_SIZE) : MAX_RECEIVE_FILE_BYTES;
    if (nextReceived > maxExpected) {
      cur.chunks = [];
      state.rxIncoming = null;
      state.rxProgress = null;
      sendControl(conn, { t: 'cancel', id: cur.id });
      renderRxBanner();
      showToast('Incoming transfer exceeded size limit and was stopped', true);
      return;
    }

    cur.chunks.push(buf);
    cur.received = nextReceived;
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

  function disconnectPeer() {
    clearPendingIncoming(false);
    try {
      state.conn?.close();
    } catch (_) {}
    state.conn = null;
    state.peerName = '';
    state.peerApproved = false;
    state.isOutgoing = false;
    state.isSending = false;
    state.rxIncoming = null;
    state.rxProgress = null;
    resetJoinButton();
    renderRxBanner();
    renderPairingCard();
  }

  function setupListeners() {
    document.querySelectorAll('[data-tab]').forEach((btn) => {
      btn.addEventListener('click', () => switchTab(btn.dataset.tab));
    });

    document.querySelectorAll('[data-filter]').forEach((btn) => {
      btn.addEventListener('click', () => {
        state.historyFilter = btn.dataset.filter;
        renderHistory();
      });
    });

    const picker = document.getElementById('file-picker');
    const openPicker = () => picker && picker.click();

    document.getElementById('btn-add-files')?.addEventListener('click', openPicker);

    const dz = document.getElementById('dropzone');
    if (dz) {
      dz.addEventListener('click', openPicker);
      dz.addEventListener('keydown', (e) => {
        if (e.key === 'Enter' || e.key === ' ') {
          e.preventDefault();
          openPicker();
        }
      });
    }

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

    document.getElementById('queued-files-list')?.addEventListener('click', (e) => {
      const btn = e.target.closest('[data-action="remove-file"]');
      if (!btn || state.isSending) return;
      const idx = Number(btn.dataset.idx);
      if (Number.isInteger(idx) && idx >= 0 && idx < state.queuedFiles.length) {
        state.queuedFiles.splice(idx, 1);
        renderSendDock();
      }
    });

    document.getElementById('tx-progress-area')?.addEventListener('click', (e) => {
      if (e.target.closest('[data-action="cancel-send"]')) {
        state.cancelSendFlag = true;
      }
    });

    document.getElementById('incoming-request-host')?.addEventListener('click', (e) => {
      if (e.target.closest('[data-action="accept-peer"]')) {
        acceptPendingIncoming();
      } else if (e.target.closest('[data-action="decline-peer"]')) {
        declinePendingIncoming();
      }
    });

    document.getElementById('btn-send-now')?.addEventListener('click', sendQueuedFiles);
    document.getElementById('btn-clear-queue')?.addEventListener('click', () => {
      if (state.isSending) return;
      state.queuedFiles = [];
      state.txProgress = null;
      renderSendDock();
    });

    document.getElementById('btn-disconnect-peer')?.addEventListener('click', disconnectPeer);
    document.getElementById('btn-regenerate-code')?.addEventListener('click', () => {
      state.roomCode = generateRoomCode();
      initPeer();
    });

    document.getElementById('btn-copy-link')?.addEventListener('click', async () => {
      const link = shareUrlForRoom(state.roomCode);
      try {
        await navigator.clipboard.writeText(link);
        showToast('Link copied');
      } catch (_) {
        showToast(link);
      }
    });

    document.getElementById('btn-join-room')?.addEventListener('click', () => {
      const inp = document.getElementById('join-code-input');
      connectToRoom(inp ? inp.value : '');
    });

    document.getElementById('join-code-input')?.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        connectToRoom(e.target.value);
      }
    });

    document.getElementById('btn-clear-history')?.addEventListener('click', () => {
      state.history = [];
      try {
        localStorage.removeItem(STORAGE_KEY_HISTORY);
      } catch (_) {}
      renderHistory();
      showToast('History cleared');
    });

    document.getElementById('device-name-input')?.addEventListener('input', (e) => {
      const clean = String(e.target.value || '').trim().slice(0, 40);
      if (!clean) return;
      state.deviceName = clean;
      saveSettings();
      renderPairingCard();
      if (state.conn && state.conn.open && state.peerApproved) {
        sendControl(state.conn, { t: 'hello', name: state.deviceName });
      }
    });

    document.getElementById('btn-shuffle-name')?.addEventListener('click', () => {
      state.deviceName = detectBrowserName();
      saveSettings();
      syncSettingsUi();
      renderPairingCard();
    });

    document.getElementById('switch-dark-mode')?.addEventListener('click', () => {
      state.darkMode = !state.darkMode;
      saveSettings();
      syncSettingsUi();
    });

    document.getElementById('switch-auto-dl')?.addEventListener('click', () => {
      state.autoDownload = !state.autoDownload;
      saveSettings();
      syncSettingsUi();
    });

    document.getElementById('btn-clear-all-data')?.addEventListener('click', () => {
      try {
        localStorage.removeItem(STORAGE_KEY_HISTORY);
        localStorage.removeItem(STORAGE_KEY_SETTINGS);
      } catch (_) {}
      revokeSessionUrls(state.sessionReceived);
      state.sessionReceived = [];
      state.history = [];
      state.deviceName = detectBrowserName();
      state.darkMode = prefersDarkScheme();
      state.autoDownload = false;
      syncSettingsUi();
      renderSessionReceived();
      renderHistory();
      renderPairingCard();
      showToast('Cleared all saved browser data');
    });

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

    window.addEventListener('beforeunload', () => {
      revokeSessionUrls(state.sessionReceived);
    });
  }

  document.addEventListener('DOMContentLoaded', () => {
    loadPersisted();
    syncSettingsUi();
    setupListeners();
    renderHistory();
    renderPairingCard();

    const params = new URLSearchParams(window.location.search);
    const autoRoom = params.get('room');
    if (autoRoom && window.history && typeof window.history.replaceState === 'function') {
      const cleanUrl = new URL(window.location.href);
      cleanUrl.searchParams.delete('room');
      window.history.replaceState({}, '', cleanUrl.pathname + cleanUrl.search + cleanUrl.hash);
    }
    initPeer(autoRoom);
  });
})();
