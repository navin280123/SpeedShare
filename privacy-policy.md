# Privacy Policy for SpeedShare

Last updated: December 8, 2026

SpeedShare values your privacy. This Privacy Policy explains how both the **SpeedShare native applications** (Android, iOS, macOS, Windows, Linux) and **SpeedShare Web** (hosted via GitHub Pages) handle data when you share files between devices.

---

## 1. Summary
* **No accounts, no ads, no analytics, and no tracking cookies.**
* **Developer-hosted cloud storage:** SpeedShare does **not** upload, store, or inspect your transferred files on any SpeedShare backend server.
* **Two operating modes:**
  * **Native Local Mode (Wi-Fi / Hotspot / LAN Web Portal):** File discovery and transfers occur directly inside your local network.
  * **SpeedShare Web (WebRTC P2P):** Files travel directly browser-to-browser over WebRTC `DataChannel` (DTLS encrypted), while internet-accessible signaling and STUN infrastructure are used strictly to establish the peer connection.

---

## 2. Native Applications (Local Network Mode)
When using the SpeedShare app over local Wi-Fi or a hotspot:
* Transfers, folder browsing, and media streaming happen directly between devices on your local network.
* Settings and optional transfer history remain stored locally on your device.
* External network requests occur only if you manually open an outbound store/download link (e.g., Google Play, Microsoft Store, or GitHub).

---

## 3. SpeedShare Web (GitHub Pages & WebRTC)
When using SpeedShare Web in a browser, no file payload touches a SpeedShare server. However, connecting two browsers over the internet requires third-party network infrastructure that processes standard connection metadata (such as **IP addresses**, UDP/TCP ports, timestamps, and HTTP request headers like `User-Agent`):

1. **GitHub Pages (Hosting):** Serves the static web application (`index.html`, stylesheets, scripts, and legal pages). GitHub may log standard HTTP visitor metadata in accordance with the [GitHub Privacy Statement](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement).
2. **PeerJS Cloud Signaling (`0.peerjs.com`):** Used during pairing to register temporary 6-digit room codes (`speedshare-web-v1-xxxxxx`) and exchange WebRTC SDP offers/answers and ICE candidates (which contain IP addresses) so two peers can find each other.
3. **Public STUN Servers:** SpeedShare Web uses Google (`stun.l.google.com:19302`, `stun1.l.google.com:19302`) and Twilio (`global.stun.twilio.com:3478`) STUN servers solely to determine public IP/port mappings for NAT traversal.
4. **No Third-Party JavaScript CDNs:** Required libraries (`PeerJS` and `qrcode-generator`) are self-hosted directly with the web app so no third-party CDN script requests are made when loading the page.

---

## 4. Browser Local Storage & Device Nicknames
SpeedShare Web uses your browser's `localStorage` purely for functional features:
* `speedshare_web_settings_v1`: stores your chosen browser nickname, theme (light/dark), and auto-download preference. If you have not set a custom name, a default OS label (e.g., `"Swift Mac"`) is generated locally from `navigator.userAgent` and never sent to analytics.
* `speedshare_web_history_v1`: stores up to 200 local transfer records (file name, byte size, send/receive direction, peer nickname, and timestamp).

You can clear transfer history inside the **Activity** tab or delete all site data at any time through your browser settings.

---

## 5. Security & User Responsibility
* WebRTC transfers use DTLS encryption between connected browsers, and incoming connections require explicit recipient confirmation (**Accept / Decline**).
* Only share your 6-digit pairing code or pairing QR/link with people you trust.
* As a client-side browser application, SpeedShare does not scan transferred files for malware; inspect received files before opening them.

---

## 6. Children's Privacy & Regional Rights (GDPR / CCPA / DPDP)
* SpeedShare is not directed at children under 13 (or the applicable age of digital consent in your jurisdiction).
* SpeedShare does not sell personal information, share data for cross-context behavioral advertising, or maintain user profiles.
* Depending on your region (EEA/UK GDPR, California CCPA/CPRA, India DPDP Act, etc.), you have rights to access, delete, or inquire about data processing. Because browser history and preferences stay in your own `localStorage`, you can delete them immediately yourself; for any questions, contact us below.

---

## 7. Changes to This Policy
We may update this Privacy Policy from time to time. Changes take effect when updated in the repository and published on SpeedShare Web.

---

## 8. Contact Us
If you have questions or privacy requests, please contact:
* **Developer:** Navin Kumar Verma
* **Email:** [kumarnavinverma7@gmail.com](mailto:kumarnavinverma7@gmail.com)
* **GitHub:** [https://github.com/navin280123/SpeedShare](https://github.com/navin280123/SpeedShare)
