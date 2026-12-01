#pragma once
#include <pgmspace.h>

const char index_html[] PROGMEM = R"rawliteral(
<!doctype html>
<html lang="vi">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<title>ESP32 PhotoFrame — Studio V2.6</title>
<style>
:root{
  --bg:#090b10;
  --panel:#11141c;
  --muted:#8e9ab0;
  --accent:#00c2ff;
  --accent-gradient:linear-gradient(135deg, #00c2ff 0%, #2563eb 100%);
  --card:rgba(19, 23, 33, 0.92);
  --card-border:rgba(255,255,255,0.08);
  --danger:#ef4444;
}
*{box-sizing:border-box;margin:0;padding:0;-webkit-tap-highlight-color:transparent;}
body{font-family:system-ui,-apple-system,"Segoe UI",Roboto,Arial,sans-serif;background:radial-gradient(circle at top right, #101b33 0%, #090b10 55%);color:#eef2f7;padding:12px;display:flex;justify-content:center;min-height:100vh}
.container{width:100%;max-width:1000px;display:flex;flex-direction:column;gap:14px}
.header{background:var(--card);border:1px solid var(--card-border);border-radius:16px;padding:12px 16px;display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:10px;box-shadow:0 8px 24px rgba(0,0,0,0.35);backdrop-filter:blur(10px)}
.hTitle{font-size:17px;font-weight:700;display:flex;align-items:center;gap:8px;letter-spacing:-0.2px}
.badge{padding:5px 10px;background:rgba(0,194,255,0.12);border:1px solid rgba(0,194,255,0.22);color:var(--accent);border-radius:999px;font-size:11.5px;font-weight:600}
.topbar{display:flex;gap:8px;align-items:center;flex-wrap:wrap}
.bright-wrap{display:flex;align-items:center;gap:6px;font-size:12px;color:var(--muted);background:rgba(255,255,255,0.03);padding:4px 10px;border-radius:999px;border:1px solid var(--card-border)}
.bright-wrap input[type=range]{width:82px;accent-color:var(--accent);cursor:pointer}
.langBtn{background:rgba(255,255,255,0.04);border:1px solid var(--card-border);color:#cbd5e1;padding:6px 10px;border-radius:10px;cursor:pointer;font-size:12px;font-weight:600;transition:0.15s}
.langBtn:hover{background:rgba(255,255,255,0.09);color:#fff}
.mainGrid{display:grid;grid-template-columns:345px 1fr;gap:14px}
@media(max-width:768px){.mainGrid{grid-template-columns:1fr}}
.card{background:var(--card);border:1px solid var(--card-border);border-radius:16px;padding:14px;box-shadow:0 8px 24px rgba(0,0,0,0.28)}
.controls label{display:block;margin-top:10px;margin-bottom:4px;color:var(--muted);font-size:11px;font-weight:700;text-transform:uppercase;letter-spacing:0.6px}
.controls input[type=text], .controls select, .controls input[type=color], .controls input[type=number]{
  width:100%;padding:9px 10px;border-radius:10px;border:1px solid var(--card-border);background:#0b0d13;color:#f1f5f9;font-size:13px;outline:none;transition:border-color 0.15s;
}
.controls input[type=text]:focus, .controls select:focus, .controls input[type=number]:focus{border-color:var(--accent)}
.controls input[type=file]{width:100%;padding:8px;border-radius:10px;border:1px dashed rgba(0,194,255,0.35);background:rgba(0,194,255,0.04);color:#cbd5e1;font-size:12px;cursor:pointer}
.controls input[type=file]::file-selector-button{background:var(--accent-gradient);border:none;color:#021223;padding:6px 10px;border-radius:7px;font-weight:700;margin-right:8px;cursor:pointer}
.row{display:flex;gap:8px;margin-top:8px}
.btn{background:var(--accent-gradient);border:none;color:#021223;padding:9px 12px;border-radius:10px;cursor:pointer;font-weight:700;font-size:13px;display:inline-flex;align-items:center;justify-content:center;gap:5px;transition:0.15s;flex:1;box-shadow:0 4px 12px rgba(0,194,255,0.18)}
.btn:hover{filter:brightness(1.08);transform:translateY(-1px)}
.btn:active{transform:scale(0.97)}
.btn.ghost{background:rgba(255,255,255,0.03);border:1px solid var(--card-border);color:#cbd5e1;box-shadow:none}
.btn.ghost:hover{background:rgba(255,255,255,0.07);color:#fff}
.btn.on{outline:2px solid var(--accent);background:rgba(0,194,255,0.14);color:var(--accent)}
.btn.danger{background:var(--danger);color:#fff;box-shadow:0 4px 12px rgba(239,68,68,0.22)}
.small{font-size:12px;color:var(--muted)}
.canvasWrap{flex:1;display:flex;flex-direction:column;justify-content:center;align-items:center;padding:14px;position:relative;background:radial-gradient(circle at center, #151b28 0%, #0d1017 100%)}
#canvas{background:#090b10;border-radius:12px;border:1px solid rgba(255,255,255,0.08);box-shadow:0 12px 32px rgba(0,0,0,0.55);touch-action:none;cursor:default;max-width:100%;height:auto}
.previewBox{margin-top:10px;display:flex;gap:8px;align-items:center}
.previewBox img{border-radius:6px;border:1px solid var(--card-border)}
.storageBox{margin-top:10px;background:#0b0c0d;border-radius:8px;padding:8px 10px;border:1px solid var(--card-border)}
.storageBar{height:5px;background:#1e293b;border-radius:3px;overflow:hidden;margin-top:5px}
.storageFill{height:100%;background:var(--accent);width:0%;transition:width 0.3s}
.galleryList{display:grid;grid-template-columns:repeat(auto-fill, minmax(90px, 1fr));gap:8px;margin-top:8px;max-height:250px;overflow-y:auto;padding-right:3px}
.galleryItem{position:relative;background:#0b0c0d;border:2px solid rgba(255,255,255,0.08);border-radius:8px;overflow:hidden;aspect-ratio:1;cursor:pointer}
.galleryItem.active{border-color:var(--accent);box-shadow:0 0 10px rgba(0,179,255,0.35)}
.galleryItem img{width:100%;height:100%;object-fit:cover;display:block}
.galleryItem .delBtn{position:absolute;top:3px;right:3px;background:rgba(255,77,77,0.88);color:#fff;border:none;width:20px;height:20px;border-radius:50%;font-size:11px;cursor:pointer;display:flex;align-items:center;justify-content:center;z-index:3}
.galleryItem span{position:absolute;bottom:0;left:0;right:0;background:rgba(0,0,0,0.65);font-size:10px;padding:2px 4px;text-align:center;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.footerNote{font-size:12px;color:var(--muted);margin-top:8px;line-height:1.4}
.wifiPanel{display:none;background:var(--card);border:1px solid var(--card-border);border-radius:12px;padding:12px}
.wifiPanel.open{display:block}
.wifiGrid{display:grid;grid-template-columns:repeat(auto-fit,minmax(180px,1fr));gap:8px;margin-top:8px}
.wifiPanel input,.wifiPanel select,.miniSelect{padding:6px 8px;border-radius:8px;border:1px solid var(--card-border);background:#0b0c0d;color:#eef;font-size:12px;outline:none}
.pairPanel{display:none;background:var(--card);border:1px solid rgba(245,158,11,0.45);border-radius:12px;padding:12px;box-shadow:0 6px 20px rgba(0,0,0,0.35)}
.pairPanel.open{display:block}
.pairPanel input{padding:8px 10px;border-radius:8px;border:1px solid rgba(0,194,255,0.35);background:#0b0c0d;color:#fff;font-size:14px;font-weight:700;letter-spacing:2px;outline:none;width:170px}
.pairPanel input:focus{border-color:var(--accent)}
</style>
</head>
<body>
<div class="container">
  <div class="header">
    <div class="hTitle">
      <span>📸 Story Editor</span>
      <span class="badge">V2.6 Ultimate</span>
    </div>
    <div class="topbar">
      <div class="bright-wrap">
        <span>☀️</span>
        <input type="range" id="brightSlider" min="10" max="100" value="100" title="Độ sáng">
      </div>
      <div class="badge" id="apBadge">AP: <b>ESP32S2_Frame</b></div>
      <button id="pairToggleBtn" class="langBtn" title="Ghép đôi mã PIN bảo mật">🔐 PIN</button>
      <button id="qrShowBtn" class="langBtn" title="Hiện mã QR kết nối lên màn hình">📱 QR</button>
      <button id="wifiToggleBtn" class="langBtn">📶 Wi-Fi</button>
      <button id="langBtn" class="langBtn">EN</button>
    </div>
  </div>

  <div id="pairPanel" class="pairPanel">
    <div style="display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:8px">
      <div id="pairTitle" style="font-size:13px;font-weight:700;color:#fbbf24">🔐 Ghép đôi bảo mật với Khung ảnh</div>
      <div id="pairStatusText" class="small" style="color:#fcd34d">Chưa xác thực trình duyệt này</div>
    </div>
    <div id="pairHint" class="small" style="margin-top:6px;line-height:1.45">Trên khung ảnh: giữ nút BOOT 3 giây (hoặc chọn <b>[1. QR Ket noi App]</b>) để hiện mã PIN 6 số trên màn hình, sau đó nhập PIN vào ô dưới:</div>
    <div class="row" style="margin-top:8px;flex-wrap:wrap;align-items:center">
      <input id="pairPinInput" type="tel" inputmode="numeric" maxlength="6" autocomplete="one-time-code" placeholder="PIN 6 số">
      <button id="pairSubmitBtn" class="btn" style="flex:0 0 auto;padding:8px 16px">🔑 Xác nhận PIN</button>
    </div>
  </div>

  <div id="wifiPanel" class="wifiPanel">
    <div style="display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:8px">
      <div id="wifiTitle" style="font-size:13px;font-weight:700">📶 Kết nối Wi-Fi nhà & mDNS (http://photoframe.local)</div>
      <div id="wifiStatusText" class="small">Đang kiểm tra trạng thái...</div>
    </div>
    <div class="wifiGrid">
      <select id="wifiScanSelect"><option value="">-- Bấm Quét Wi-Fi hoặc tự nhập tên --</option></select>
      <input id="wifiSsidInput" type="text" placeholder="Tên Wi-Fi (SSID)">
      <input id="wifiPassInput" type="password" placeholder="Mật khẩu Wi-Fi">
    </div>
    <div class="row" style="margin-top:8px;flex-wrap:wrap">
      <button id="wifiScanBtn" class="btn ghost" style="flex:0 0 auto;padding:6px 12px">🔍 Quét mạng</button>
      <button id="wifiSaveBtn" class="btn" style="flex:0 0 auto;padding:6px 14px">💾 Lưu & Kết nối</button>
      <button id="wifiClearBtn" class="btn danger" style="flex:0 0 auto;padding:6px 12px">✕ Quên Wi-Fi</button>
    </div>
  </div>

  <div class="mainGrid">
    <div class="card controls">
      <label id="labelFile">Chọn file ảnh (jpg/png/webp)</label>
      <input id="file" type="file" accept="image/*">

      <div class="row">
        <button id="rotateBtn" class="btn">⟳ Xoay 90°</button>
        <button id="fitBtn" class="btn ghost">Fit khung</button>
      </div>
      <div class="row">
        <button id="panBtn" class="btn ghost">✋ Kéo ảnh</button>
        <button id="resetViewBtn" class="btn ghost">Reset zoom</button>
      </div>
      <div class="row">
        <button id="undoBtn" class="btn ghost" disabled>↶ Undo</button>
        <button id="redoBtn" class="btn ghost" disabled>↷ Redo</button>
      </div>

      <label id="labelFont">Phông chữ</label>
      <select id="fontSel">
        <option value="sans">Sans (Mặc định)</option>
        <option value="serif">Serif (Cổ điển)</option>
        <option value="mono">Mono (Kỹ thuật)</option>
        <option value="script">Handwriting (Viết tay)</option>
      </select>

      <label id="labelText">Chữ kỷ niệm</label>
      <input id="text" type="text" placeholder="Nhập văn bản...">

      <div class="row">
        <div style="flex:1">
          <label id="labelFontSize" style="margin-top:0">Cỡ chữ</label>
          <input id="fontsize" type="number" min="8" max="100" value="28">
        </div>
        <div style="width:50px">
          <label id="labelTextColor" style="margin-top:0">Màu</label>
          <input id="textcolor" type="color" value="#ffffff" style="height:35px;padding:2px">
        </div>
      </div>

      <label id="labelTextBg">Nền chữ</label>
      <div style="display:flex;gap:8px;align-items:center">
        <input id="textBgToggle" type="checkbox" checked style="width:20px;height:20px">
        <input id="textBgColor" type="color" value="#000000" style="width:40px;height:35px;padding:2px">
        <div class="small" style="margin-left:auto">Radius: <input id="textBgRadius" type="number" value="8" style="width:55px;display:inline-block"></div>
      </div>

      <div style="display:flex;gap:8px;align-items:center;margin-top:10px;background:#0b0c0d;padding:7px 10px;border-radius:8px;border:1px solid var(--card-border)">
        <input id="deepBlackToggle" type="checkbox" checked style="width:18px;height:18px;accent-color:var(--accent);cursor:pointer">
        <span id="labelDeepBlack" style="font-size:12px;color:#e6eef6;font-weight:600;cursor:pointer" onclick="document.getElementById('deepBlackToggle').click()">✨ Tăng độ sâu màu đen (IPS Deep Black)</span>
      </div>

      <div class="row" style="margin-top:12px">
        <button id="uploadBtn" class="btn">⚡ Gửi vào khung ảnh</button>
        <button id="doCrop" class="btn ghost">Xem trước</button>
      </div>

      <div class="storageBox">
        <div style="display:flex;justify-content:space-between;font-size:12px">
          <span id="storageText">Bộ nhớ: Đang kiểm tra...</span>
        </div>
        <div class="storageBar"><div id="storageFill" class="storageFill"></div></div>
      </div>

      <div class="previewBox">
        <div class="small">Preview (240×240)</div>
        <div id="previewArea" style="margin-left:8px"></div>
      </div>

      <div class="footerNote">Kéo góc crop hoặc kéo chữ. Dùng ✋ Kéo ảnh, con lăn chuột hoặc 2 ngón tay để zoom & pan thật.</div>
    </div>

    <div class="card canvasWrap">
      <div style="position:relative">
        <canvas id="canvas" width="480" height="480"></canvas>
      </div>
    </div>
  </div>

  <div class="card">
    <div style="display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:8px">
      <label id="galleryTitle" style="margin:0;font-size:13px;font-weight:700">Bộ sưu tập trên khung ảnh</label>
      <div class="row" style="margin:0;flex-wrap:wrap">
        <select id="slideSecSel" class="miniSelect" title="Thời gian chuyển ảnh">
          <option value="3">3s</option>
          <option value="5" selected>5s</option>
          <option value="10">10s</option>
          <option value="30">30s</option>
          <option value="60">1m</option>
        </select>
        <button id="slideRandomBtn" class="btn ghost" style="padding:5px 10px;font-size:12px;flex:0 0 auto">🔀 Ngẫu nhiên</button>
        <button id="slideshowBtn" class="btn ghost" style="padding:5px 10px;font-size:12px;flex:0 0 auto">▶ Trình chiếu</button>
        <button id="refreshGalleryBtn" class="btn ghost" style="padding:5px 10px;font-size:12px;flex:0 0 auto">↻ Làm mới</button>
      </div>
    </div>
    <div id="galleryList" class="galleryList"></div>
  </div>
</div>

<script>
// Translation (EN/VI) 100% full dictionary
const strings = {
  en: {
    chooseFile: "Choose file (jpg/png/webp)",
    rotate: "⟳ Rotate 90°",
    fit: "Fit canvas",
    pan: "✋ Pan image",
    resetView: "Reset zoom",
    font: "Font",
    text: "Story text",
    fontSize: "Font size",
    textColor: "Color",
    textBg: "Text background",
    deepBlack: "✨ Deep Black & Rich Contrast (IPS)",
    upload: "⚡ Send to Frame",
    preview: "Preview",
    previewNote: "Drag crop box or text. Use ✋ Pan, two fingers or mouse wheel to zoom/pan photo for real export.",
    galleryHeader: "Photos on Frame",
    slideshowOn: "■ Stop slideshow",
    slideshowOff: "▶ Slideshow",
    slideRandom: "🔀 Shuffle",
    wifiTitle: "📶 Home Wi-Fi & mDNS (http://photoframe.local)",
    wifiScanOpt: "-- Click Scan Wi-Fi or type SSID --",
    wifiScanBtn: "🔍 Scan Wi-Fi",
    wifiSaveBtn: "💾 Save & Connect",
    wifiClearBtn: "✕ Forget Wi-Fi",
    wifiSsidPh: "Wi-Fi Name (SSID)",
    wifiPassPh: "Wi-Fi Password",
    wifiConnecting: "Connecting to Wi-Fi... Please wait ~8s",
    wifiCleared: "Saved Wi-Fi cleared (AP mode active).",
    storagePrefix: "Storage: ",
    storagePhotos: " photo(s)",
    noPhotos: "No saved photos on ESP32 yet. Upload your first memory!",
    chooseFirst: "Please choose an image first!",
    uploading: "⏳ Uploading...",
    connError: "Cannot connect to Frame: ",
    deleteConfirm: "Delete photo ",
    deleteError: "Delete error: ",
    pairTitle: "🔐 Frame Security Pairing",
    pairHint: "On the frame: hold BOOT for 3s (or select [1. QR Ket noi App]) to display the 6-digit PIN, then enter it below:",
    pairPinPh: "6-digit PIN",
    pairBtn: "🔑 Verify PIN",
    pairLocked: "🔒 Frame is locked — enter 6-digit PIN to unlock Web Studio",
    pairReady: "✅ Browser paired and authorized",
    pairInvalidPin: "Please enter the 6-digit PIN shown on the frame!",
    pairSuccess: "✅ Paired! Key saved to this browser."
  },
  vi: {
    chooseFile: "Chọn file ảnh (jpg/png/webp)",
    rotate: "⟳ Xoay 90°",
    fit: "Fit khung",
    pan: "✋ Kéo ảnh",
    resetView: "Reset zoom",
    font: "Phông chữ",
    text: "Chữ kỷ niệm",
    fontSize: "Cỡ chữ",
    textColor: "Màu",
    textBg: "Nền chữ",
    deepBlack: "✨ Tăng độ sâu màu đen (IPS Deep Black)",
    upload: "⚡ Gửi vào khung ảnh",
    preview: "Xem trước",
    previewNote: "Kéo góc crop hoặc kéo chữ. Dùng ✋ Kéo ảnh, con lăn chuột hoặc 2 ngón tay để zoom & pan thật.",
    galleryHeader: "Bộ sưu tập trên khung ảnh",
    slideshowOn: "■ Dừng chiếu",
    slideshowOff: "▶ Trình chiếu",
    slideRandom: "🔀 Ngẫu nhiên",
    wifiTitle: "📶 Kết nối Wi-Fi nhà & mDNS (http://photoframe.local)",
    wifiScanOpt: "-- Bấm Quét mạng hoặc tự nhập tên --",
    wifiScanBtn: "🔍 Quét mạng",
    wifiSaveBtn: "💾 Lưu & Kết nối",
    wifiClearBtn: "✕ Quên Wi-Fi",
    wifiSsidPh: "Tên Wi-Fi (SSID)",
    wifiPassPh: "Mật khẩu Wi-Fi",
    wifiConnecting: "Đang thử kết nối Wi-Fi nhà... Đợi khoảng 8 giây",
    wifiCleared: "Đã xóa Wi-Fi nhà (Chỉ chạy AP của khung).",
    storagePrefix: "Bộ nhớ: ",
    storagePhotos: " ảnh",
    noPhotos: "Chưa có ảnh nào trên khung. Hãy tải lên ảnh đầu tiên!",
    chooseFirst: "Chưa chọn ảnh!",
    uploading: "⏳ Đang chuyển...",
    connError: "Lỗi kết nối tới khung ảnh: ",
    deleteConfirm: "Bạn có chắc muốn xóa ảnh ",
    deleteError: "Lỗi xóa: ",
    pairTitle: "🔐 Ghép đôi bảo mật với Khung ảnh",
    pairHint: "Trên khung ảnh: giữ nút BOOT 3 giây (hoặc chọn [1. QR Ket noi App]) để hiện mã PIN 6 số trên màn hình, sau đó nhập PIN vào ô dưới:",
    pairPinPh: "PIN 6 số",
    pairBtn: "🔑 Xác nhận PIN",
    pairLocked: "🔒 Khung ảnh đã khóa bảo mật — nhập PIN 6 số để mở khóa Web",
    pairReady: "✅ Trình duyệt này đã được cấp quyền",
    pairInvalidPin: "Vui lòng nhập đủ mã PIN 6 chữ số hiện trên màn hình khung ảnh!",
    pairSuccess: "✅ Ghép đôi thành công! Đã lưu khóa bảo mật trên trình duyệt."
  }
};
let lang = 'vi';
let isSlideshowActive = false;
let isSlideRandom = false;
let isAuthLocked = false;

// Device key persistence & authenticated fetch
const WEB_KEY_STORAGE = 'pf_web_key';
let fallbackMemKey = '';

function generateRandomWebKey() {
  const chars = 'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
  let out = '';
  if (window.crypto && window.crypto.getRandomValues) {
    const arr = new Uint8Array(24);
    window.crypto.getRandomValues(arr);
    for (let i = 0; i < 24; ++i) out += chars[arr[i] % chars.length];
  } else {
    for (let i = 0; i < 24; ++i) out += chars[Math.floor(Math.random() * chars.length)];
  }
  return out;
}

function getOrCreateWebKey() {
  try {
    let k = localStorage.getItem(WEB_KEY_STORAGE);
    if (!k || k.length < 16) {
      k = generateRandomWebKey();
      localStorage.setItem(WEB_KEY_STORAGE, k);
    }
    return k;
  } catch (_) {
    if (!fallbackMemKey) fallbackMemKey = generateRandomWebKey();
    return fallbackMemKey;
  }
}

// Elements
const langBtn = document.getElementById('langBtn');
const pairToggleBtn = document.getElementById('pairToggleBtn');
const pairPanel = document.getElementById('pairPanel');
const pairTitle = document.getElementById('pairTitle');
const pairHint = document.getElementById('pairHint');
const pairStatusText = document.getElementById('pairStatusText');
const pairPinInput = document.getElementById('pairPinInput');
const pairSubmitBtn = document.getElementById('pairSubmitBtn');
const qrShowBtn = document.getElementById('qrShowBtn');
const wifiToggleBtn = document.getElementById('wifiToggleBtn');
const wifiPanel = document.getElementById('wifiPanel');
const wifiTitle = document.getElementById('wifiTitle');
const wifiStatusText = document.getElementById('wifiStatusText');
const wifiScanSelect = document.getElementById('wifiScanSelect');
const wifiSsidInput = document.getElementById('wifiSsidInput');
const wifiPassInput = document.getElementById('wifiPassInput');
const wifiScanBtn = document.getElementById('wifiScanBtn');
const wifiSaveBtn = document.getElementById('wifiSaveBtn');
const wifiClearBtn = document.getElementById('wifiClearBtn');
const apBadge = document.getElementById('apBadge');
const fileIn = document.getElementById('file');
const canvas = document.getElementById('canvas');
const ctx = canvas.getContext('2d');
const rotateBtn = document.getElementById('rotateBtn');
const fitBtn = document.getElementById('fitBtn');
const panBtn = document.getElementById('panBtn');
const resetViewBtn = document.getElementById('resetViewBtn');
const fontSel = document.getElementById('fontSel');
const textInput = document.getElementById('text');
const fontSizeInput = document.getElementById('fontsize');
const textColorInput = document.getElementById('textcolor');
const textBgToggle = document.getElementById('textBgToggle');
const textBgColor = document.getElementById('textBgColor');
const textBgRadius = document.getElementById('textBgRadius');
const deepBlackToggle = document.getElementById('deepBlackToggle');
const labelDeepBlack = document.getElementById('labelDeepBlack');
const doCropBtn = document.getElementById('doCrop');
const uploadBtn = document.getElementById('uploadBtn');
const previewArea = document.getElementById('previewArea');
const undoBtn = document.getElementById('undoBtn');
const redoBtn = document.getElementById('redoBtn');
const galleryList = document.getElementById('galleryList');
const galleryTitle = document.getElementById('galleryTitle');
const refreshGalleryBtn = document.getElementById('refreshGalleryBtn');
const slideshowBtn = document.getElementById('slideshowBtn');
const slideSecSel = document.getElementById('slideSecSel');
const slideRandomBtn = document.getElementById('slideRandomBtn');
const brightSlider = document.getElementById('brightSlider');
const storageText = document.getElementById('storageText');
const storageFill = document.getElementById('storageFill');

function updateSlideshowButtonUI() {
  slideshowBtn.textContent = isSlideshowActive ? strings[lang].slideshowOn : strings[lang].slideshowOff;
  slideshowBtn.classList.toggle('on', isSlideshowActive);
  slideRandomBtn.textContent = strings[lang].slideRandom;
  slideRandomBtn.classList.toggle('on', isSlideRandom);
}

function applyLang() {
  const s = strings[lang];
  document.getElementById('labelFile').innerText = s.chooseFile;
  rotateBtn.innerText = s.rotate;
  fitBtn.innerText = s.fit;
  panBtn.innerText = s.pan;
  resetViewBtn.innerText = s.resetView;
  document.getElementById('labelFont').innerText = s.font;
  document.getElementById('labelText').innerText = s.text;
  document.getElementById('labelFontSize').innerText = s.fontSize;
  document.getElementById('labelTextColor').innerText = s.textColor;
  document.getElementById('labelTextBg').innerText = s.textBg;
  labelDeepBlack.innerText = s.deepBlack;
  uploadBtn.innerText = s.upload;
  doCropBtn.innerText = s.preview;
  galleryTitle.innerText = s.galleryHeader;
  wifiTitle.innerText = s.wifiTitle;
  wifiScanBtn.innerText = s.wifiScanBtn;
  wifiSaveBtn.innerText = s.wifiSaveBtn;
  wifiClearBtn.innerText = s.wifiClearBtn;
  wifiSsidInput.placeholder = s.wifiSsidPh;
  wifiPassInput.placeholder = s.wifiPassPh;
  if (wifiScanSelect.options.length > 0 && wifiScanSelect.options[0].value === '') {
    wifiScanSelect.options[0].text = s.wifiScanOpt;
  }
  pairTitle.innerText = s.pairTitle;
  pairHint.innerText = s.pairHint;
  pairPinInput.placeholder = s.pairPinPh;
  pairSubmitBtn.innerText = s.pairBtn;
  pairStatusText.innerText = isAuthLocked ? s.pairLocked : s.pairReady;
  document.querySelector('.footerNote').innerText = s.previewNote;
  langBtn.innerText = (lang === 'en') ? 'VI' : 'EN';
  updateSlideshowButtonUI();
}
langBtn.addEventListener('click', ()=>{ lang = (lang === 'en') ? 'vi' : 'en'; applyLang(); refreshGallery(); });

// State
let img = new Image();
let imgLoaded = false;
let rotation = 0;
let sel = { x:40, y:40, w:400, h:400 };
let dragging = null;
let dragOffset = { x:0, y:0 };
let overlay = { text:'', x:80, y:360, size:28, color:'#ffffff', font:'sans', bg:true, bgColor:'#000000', bgRadius:8 };
let textBox = { x:0, y:0, w:0, h:0 };
let panMode = false;
let viewScale = 1.0;
let viewTranslate = { x:0, y:0 };
const VIEW_MIN_SCALE = 0.25;
const VIEW_MAX_SCALE = 6.0;
const PAD_X = 8, PAD_Y = 6, BOX_EXTRA_H = 8, SHADOW = 2, BG_ALPHA = 0.9;

function getRatio() { return 1; } // Chỉ dùng khung vuông 1:1 (240x240)
function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }
function resetView() { viewScale = 1.0; viewTranslate = {x:0, y:0}; }

// History
const HISTORY_LIMIT = 30;
let undoStack = [];
let redoStack = [];
function editorSnapshot() {
  return JSON.stringify({
    rotation, sel: {...sel}, overlay: {...overlay},
    view: { s: viewScale, x: viewTranslate.x, y: viewTranslate.y }
  });
}
function restoreEditorSnapshot(snap) {
  const s = JSON.parse(snap);
  rotation = s.rotation;
  sel = {...s.sel};
  overlay = {...s.overlay};
  viewScale = s.view.s;
  viewTranslate = { x: s.view.x, y: s.view.y };
  textInput.value = overlay.text;
  fontSizeInput.value = overlay.size;
  textColorInput.value = overlay.color;
  fontSel.value = overlay.font;
  textBgToggle.checked = overlay.bg;
  textBgColor.value = overlay.bgColor;
  textBgRadius.value = overlay.bgRadius;
  redraw();
}
function updateHistoryButtons() {
  undoBtn.disabled = undoStack.length === 0;
  redoBtn.disabled = redoStack.length === 0;
}
function pushHistory() {
  const snap = editorSnapshot();
  if (undoStack.length && undoStack[undoStack.length - 1] === snap) return;
  undoStack.push(snap);
  if (undoStack.length > HISTORY_LIMIT) undoStack.shift();
  redoStack = [];
  updateHistoryButtons();
}
let histTimer = null;
function pushHistoryBurst() {
  if (!histTimer) pushHistory();
  clearTimeout(histTimer);
  histTimer = setTimeout(()=>{ histTimer = null; }, 600);
}
undoBtn.addEventListener('click', () => {
  if (!undoStack.length) return;
  redoStack.push(editorSnapshot());
  restoreEditorSnapshot(undoStack.pop());
  updateHistoryButtons();
});
redoBtn.addEventListener('click', () => {
  if (!redoStack.length) return;
  undoStack.push(editorSnapshot());
  restoreEditorSnapshot(redoStack.pop());
  updateHistoryButtons();
});

// Fonts
function getFontCSS(name, size) {
  if (name === 'script') return `${size}px "Segoe Script","Brush Script MT",cursive`;
  if (name === 'serif') return `${size}px Georgia,"Times New Roman",serif`;
  if (name === 'mono') return `${size}px "Courier New",monospace`;
  return `${size}px system-ui,-apple-system,"Segoe UI",Roboto,Arial,sans-serif`;
}

// Rotated cache
let rotCache = { src:null, rot:-1, canvas:null };
function getRotatedSource() {
  if (rotation === 0) return img;
  if (rotCache.src === img && rotCache.rot === rotation) return rotCache.canvas;
  const swap = (rotation % 180 !== 0);
  const iw = img.naturalWidth || img.width, ih = img.naturalHeight || img.height;
  const c = document.createElement('canvas');
  c.width = swap ? ih : iw;
  c.height = swap ? iw : ih;
  const x = c.getContext('2d');
  x.translate(c.width/2, c.height/2);
  x.rotate(rotation * Math.PI/180);
  x.drawImage(img, -iw/2, -ih/2);
  rotCache = { src:img, rot:rotation, canvas:c };
  return c;
}

// Common image rect for preview and export
function imageRect() {
  const s = getRotatedSource();
  const iw = s.naturalWidth || s.width, ih = s.naturalHeight || s.height;
  const cw = canvas.width, ch = canvas.height;
  const ar = iw / ih;
  let dw, dh;
  if (ar > cw/ch) { dh = ch; dw = dh * ar; } else { dw = cw; dh = dw / ar; }
  const dx = (cw - dw) / 2, dy = (ch - dh) / 2;
  return { s, x: viewTranslate.x + viewScale*dx, y: viewTranslate.y + viewScale*dy, w: viewScale*dw, h: viewScale*dh };
}

// Draw canvas
function redraw() {
  const cw = canvas.width, ch = canvas.height;
  ctx.fillStyle = '#0b0c0d'; ctx.fillRect(0, 0, cw, ch);

  if (imgLoaded) {
    const r = imageRect();
    ctx.drawImage(r.s, r.x, r.y, r.w, r.h);

    ctx.fillStyle = 'rgba(0,0,0,0.55)';
    ctx.fillRect(0, 0, cw, sel.y);
    ctx.fillRect(0, sel.y, sel.x, sel.h);
    ctx.fillRect(sel.x + sel.w, sel.y, cw - (sel.x + sel.w), sel.h);
    ctx.fillRect(0, sel.y + sel.h, cw, ch - (sel.y + sel.h));
  } else {
    ctx.fillStyle = '#111'; ctx.fillRect(0, 0, cw, ch);
    ctx.fillStyle = '#888'; ctx.font = '16px system-ui, sans-serif'; ctx.textBaseline = 'top';
    ctx.fillText('Chọn ảnh để bắt đầu...', 16, 16);
  }

  // Border
  ctx.strokeStyle = '#00b3ff';
  ctx.lineWidth = 2;
  ctx.strokeRect(sel.x, sel.y, sel.w, sel.h);

  // Handles
  const hs = 14;
  const corners = [[sel.x, sel.y], [sel.x + sel.w, sel.y], [sel.x, sel.y + sel.h], [sel.x + sel.w, sel.y + sel.h]];
  for (const c of corners) {
    ctx.fillStyle = '#00b3ff';
    ctx.fillRect(c[0] - hs/2, c[1] - hs/2, hs, hs);
    ctx.strokeStyle = '#0f1114'; ctx.lineWidth = 2;
    ctx.strokeRect(c[0] - hs/2, c[1] - hs/2, hs, hs);
  }

  // Text overlay
  if (overlay.text && overlay.text.length) {
    ctx.font = getFontCSS(overlay.font, overlay.size);
    ctx.textBaseline = 'top';
    const tw = ctx.measureText(overlay.text).width;
    const th = overlay.size * 1.1;
    const tx = overlay.x, ty = overlay.y;
    if (overlay.bg) {
      ctx.fillStyle = hexToRgba(overlay.bgColor, BG_ALPHA);
      roundRect(ctx, tx - PAD_X, ty - PAD_Y, tw + PAD_X*2, th + BOX_EXTRA_H, overlay.bgRadius, true, false);
    }
    ctx.fillStyle = 'rgba(0,0,0,0.6)';
    ctx.fillText(overlay.text, tx + SHADOW, ty + SHADOW);
    ctx.fillStyle = overlay.color;
    ctx.fillText(overlay.text, tx, ty);
    textBox = { x: tx - PAD_X, y: ty - PAD_Y, w: tw + PAD_X*2, h: th + BOX_EXTRA_H };
  }
}

function roundRect(c, x, y, w, h, r, fill, stroke) {
  if (typeof r === 'undefined') r = 5;
  if (typeof r === 'number') r = {tl:r,tr:r,br:r,bl:r};
  c.beginPath();
  c.moveTo(x + r.tl, y);
  c.lineTo(x + w - r.tr, y);
  c.quadraticCurveTo(x + w, y, x + w, y + r.tr);
  c.lineTo(x + w, y + h - r.br);
  c.quadraticCurveTo(x + w, y + h, x + w - r.br, y + h);
  c.lineTo(x + r.bl, y + h);
  c.quadraticCurveTo(x, y + h, x, y + h - r.bl);
  c.lineTo(x, y + r.tl);
  c.quadraticCurveTo(x, y, x + r.tl, y);
  c.closePath();
  if (fill) c.fill();
  if (stroke) c.stroke();
}

function hexToRgba(hex, alpha=1) {
  if (hex.startsWith('#')) hex = hex.slice(1);
  if (hex.length === 3) hex = hex.split('').map(ch => ch + ch).join('');
  const bigint = parseInt(hex, 16);
  const r = (bigint >> 16) & 255;
  const g = (bigint >> 8) & 255;
  const b = bigint & 255;
  return `rgba(${r},${g},${b},${alpha})`;
}

// File loading: downscale to max 1280px for butter-smooth mobile drag
fileIn.addEventListener('change', e => {
  const f = e.target.files[0]; if (!f) return;
  const url = URL.createObjectURL(f);
  const tmpImg = new Image();
  tmpImg.onload = () => {
    const maxDim = 1280;
    if (tmpImg.width > maxDim || tmpImg.height > maxDim) {
      const scale = maxDim / Math.max(tmpImg.width, tmpImg.height);
      const scaledCanvas = document.createElement('canvas');
      scaledCanvas.width = Math.round(tmpImg.width * scale);
      scaledCanvas.height = Math.round(tmpImg.height * scale);
      const sctx = scaledCanvas.getContext('2d');
      sctx.imageSmoothingEnabled = true;
      sctx.imageSmoothingQuality = 'high';
      sctx.drawImage(tmpImg, 0, 0, scaledCanvas.width, scaledCanvas.height);
      img = scaledCanvas;
    } else {
      img = tmpImg;
    }
    imgLoaded = true;
    rotation = 0;
    rotCache = { src:null, rot:-1, canvas:null };
    resetView();
    fitImageToCanvas();
    undoStack = []; redoStack = []; updateHistoryButtons();
    URL.revokeObjectURL(url);
    redraw();
  };
  tmpImg.onerror = () => {
    URL.revokeObjectURL(url);
    alert('Không thể đọc file ảnh này. Vui lòng chọn file dạng JPG/PNG/WebP.');
  };
  tmpImg.src = url;
});

function fitImageToCanvas() {
  const cw = canvas.width, ch = canvas.height;
  const R = getRatio();
  let sw = cw - 40, sh = sw / R;
  if (sh > ch - 40) { sh = ch - 40; sw = sh * R; }
  sel.w = Math.round(sw); sel.h = Math.round(sh);
  sel.x = Math.round((cw - sel.w) / 2); sel.y = Math.round((ch - sel.h) / 2);
  overlay.x = sel.x + 24; overlay.y = sel.y + sel.h - 55;
}

rotateBtn.addEventListener('click', ()=>{ pushHistory(); rotation = (rotation + 90) % 360; redraw(); });
fitBtn.addEventListener('click', ()=>{ pushHistory(); fitImageToCanvas(); redraw(); });
resetViewBtn.addEventListener('click', ()=>{ pushHistory(); resetView(); redraw(); });
panBtn.addEventListener('click', ()=>{
  panMode = !panMode;
  panBtn.classList.toggle('on', panMode);
  canvas.style.cursor = panMode ? 'grab' : 'default';
});

// Pointer events
let pointerDown = false;
function canvasScale() {
  const rect = canvas.getBoundingClientRect();
  return { rect, k: canvas.width / rect.width };
}
function posFromEvent(e) {
  const { rect, k } = canvasScale();
  const pt = e.touches ? e.touches[0] : e;
  return { x: (pt.clientX - rect.left) * k, y: (pt.clientY - rect.top) * k };
}

function handlePointerDown(e) {
  if (e.touches && e.touches.length > 1) return;
  e.preventDefault();
  pointerDown = true;
  pushHistory();
  const p = posFromEvent(e);

  if (panMode) {
    dragging = 'pan';
    dragOffset = { x: p.x - viewTranslate.x, y: p.y - viewTranslate.y };
    canvas.style.cursor = 'grabbing';
    return;
  }

  const hit = 18;
  const corners = {
    tl: {x: sel.x, y: sel.y}, tr: {x: sel.x + sel.w, y: sel.y},
    bl: {x: sel.x, y: sel.y + sel.h}, br: {x: sel.x + sel.w, y: sel.y + sel.h}
  };
  for (const k in corners) {
    if (Math.abs(p.x - corners[k].x) <= hit && Math.abs(p.y - corners[k].y) <= hit) {
      dragging = k; return;
    }
  }

  if (overlay.text && overlay.text.length &&
      p.x >= textBox.x && p.x <= textBox.x + textBox.w && p.y >= textBox.y && p.y <= textBox.y + textBox.h) {
    dragging = 'text'; dragOffset = { x: p.x - overlay.x, y: p.y - overlay.y }; canvas.style.cursor = 'grabbing'; return;
  }

  if (p.x > sel.x && p.x < sel.x + sel.w && p.y > sel.y && p.y < sel.y + sel.h) {
    dragging = 'move'; dragOffset = { x: p.x - sel.x, y: p.y - sel.y }; return;
  }

  dragging = 'new';
  sel.x = clamp(p.x - sel.w/2, 0, canvas.width - sel.w);
  sel.y = clamp(p.y - sel.h/2, 0, canvas.height - sel.h);
  redraw();
}

function resizeFromCorner(corner, p) {
  const R = getRatio();
  const minW = 60;
  const anchors = {
    tl: {x: sel.x + sel.w, y: sel.y + sel.h},
    tr: {x: sel.x,         y: sel.y + sel.h},
    bl: {x: sel.x + sel.w, y: sel.y},
    br: {x: sel.x,         y: sel.y}
  };
  const a = anchors[corner];
  const sx = (corner === 'tl' || corner === 'bl') ? -1 : 1;
  const sy = (corner === 'tl' || corner === 'tr') ? -1 : 1;
  let nw = Math.max(minW, (p.x - a.x) * sx);
  const nwFromH = Math.max(minW / R, (p.y - a.y) * sy) * R;
  nw = Math.max(nw, nwFromH);
  let nh = nw / R;
  const maxW = sx > 0 ? canvas.width - a.x : a.x;
  const maxH = sy > 0 ? canvas.height - a.y : a.y;
  if (nw > maxW) { nw = maxW; nh = nw / R; }
  if (nh > maxH) { nh = maxH; nw = nh * R; }
  sel.w = nw; sel.h = nh;
  sel.x = sx > 0 ? a.x : a.x - nw;
  sel.y = sy > 0 ? a.y : a.y - nh;
}

function handlePointerMove(e) {
  if (!pointerDown) return;
  if (e.touches && e.touches.length > 1) return;
  e.preventDefault();
  const p = posFromEvent(e);
  if (dragging === 'pan') {
    viewTranslate.x = p.x - dragOffset.x;
    viewTranslate.y = p.y - dragOffset.y;
  } else if (dragging === 'move') {
    sel.x = clamp(p.x - dragOffset.x, 0, canvas.width - sel.w);
    sel.y = clamp(p.y - dragOffset.y, 0, canvas.height - sel.h);
  } else if (dragging === 'new') {
    sel.x = clamp(p.x - sel.w/2, 0, canvas.width - sel.w);
    sel.y = clamp(p.y - sel.h/2, 0, canvas.height - sel.h);
  } else if (dragging === 'text') {
    overlay.x = clamp(p.x - dragOffset.x, 0, canvas.width - 10);
    overlay.y = clamp(p.y - dragOffset.y, 0, canvas.height - 10);
  } else if (['tl','tr','bl','br'].includes(dragging)) {
    resizeFromCorner(dragging, p);
  }
  redraw();
}
function handlePointerUp() {
  pointerDown = false; dragging = null;
  canvas.style.cursor = panMode ? 'grab' : 'default';
}
canvas.addEventListener('mousedown', handlePointerDown);
window.addEventListener('mousemove', handlePointerMove);
window.addEventListener('mouseup', handlePointerUp);
canvas.addEventListener('touchstart', handlePointerDown, {passive:false});
window.addEventListener('touchmove', handlePointerMove, {passive:false});
window.addEventListener('touchend', handlePointerUp);
window.addEventListener('touchcancel', handlePointerUp);

// Zoom with mouse wheel
function zoomAt(c, newScale) {
  newScale = clamp(newScale, VIEW_MIN_SCALE, VIEW_MAX_SCALE);
  const kk = newScale / viewScale;
  viewTranslate.x = c.x - kk * (c.x - viewTranslate.x);
  viewTranslate.y = c.y - kk * (c.y - viewTranslate.y);
  viewScale = newScale;
}
canvas.addEventListener('wheel', ev => {
  if (!imgLoaded) return;
  ev.preventDefault();
  const { rect, k } = canvasScale();
  const c = { x: (ev.clientX - rect.left) * k, y: (ev.clientY - rect.top) * k };
  pushHistoryBurst();
  zoomAt(c, viewScale * (ev.deltaY < 0 ? 1.1 : 1/1.1));
  redraw();
}, {passive:false});

// Pinch zoom 2 fingers
let pinchState = {active:false, startDist:0, startScale:1, startCenter:{x:0,y:0}, startTranslate:{x:0,y:0}};
function getTouchPos(t) {
  const { rect, k } = canvasScale();
  return { x: (t.clientX - rect.left) * k, y: (t.clientY - rect.top) * k };
}
function distBetween(a, b) { return Math.hypot(a.x - b.x, a.y - b.y); }
function midPoint(a, b) { return { x: (a.x + b.x)/2, y: (a.y + b.y)/2 }; }

canvas.addEventListener('touchstart', ev => {
  if (ev.touches && ev.touches.length === 2) {
    ev.preventDefault();
    pointerDown = false; dragging = null;
    pushHistory();
    const t0 = getTouchPos(ev.touches[0]);
    const t1 = getTouchPos(ev.touches[1]);
    pinchState = {
      active: true,
      startDist: Math.max(1, distBetween(t0, t1)),
      startScale: viewScale,
      startCenter: midPoint(t0, t1),
      startTranslate: { x: viewTranslate.x, y: viewTranslate.y }
    };
  }
}, {passive:false});

canvas.addEventListener('touchmove', ev => {
  if (ev.touches && ev.touches.length === 2 && pinchState.active) {
    ev.preventDefault();
    const t0 = getTouchPos(ev.touches[0]);
    const t1 = getTouchPos(ev.touches[1]);
    const curCenter = midPoint(t0, t1);
    const newScale = clamp(pinchState.startScale * distBetween(t0, t1) / pinchState.startDist, VIEW_MIN_SCALE, VIEW_MAX_SCALE);
    const kk = newScale / pinchState.startScale;
    viewScale = newScale;
    viewTranslate.x = curCenter.x - kk * (pinchState.startCenter.x - pinchState.startTranslate.x);
    viewTranslate.y = curCenter.y - kk * (pinchState.startCenter.y - pinchState.startTranslate.y);
    redraw();
  }
}, {passive:false});
function endPinch(ev) { if (!ev.touches || ev.touches.length < 2) pinchState.active = false; }
canvas.addEventListener('touchend', endPinch);
canvas.addEventListener('touchcancel', endPinch);

textInput.addEventListener('input', e=>{ pushHistoryBurst(); overlay.text = e.target.value; redraw(); });
fontSizeInput.addEventListener('input', e=>{ pushHistoryBurst(); overlay.size = clamp(parseInt(e.target.value) || 28, 8, 100); redraw(); });
textColorInput.addEventListener('input', e=>{ pushHistoryBurst(); overlay.color = e.target.value; redraw(); });
textBgToggle.addEventListener('change', e=>{ pushHistory(); overlay.bg = e.target.checked; redraw(); });
textBgColor.addEventListener('input', e=>{ pushHistoryBurst(); overlay.bgColor = e.target.value; redraw(); });
textBgRadius.addEventListener('input', e=>{ pushHistoryBurst(); overlay.bgRadius = parseInt(e.target.value) || 0; redraw(); });
fontSel.addEventListener('change', e=>{ pushHistory(); overlay.font = e.target.value; redraw(); });

// Bộ lọc nâng độ sâu màu đen (Deep Black Crush + S-Curve Contrast + Saturation) cho màn hình IPS ST7789
const deepBlackLUT = new Uint8Array(256);
(function initDeepBlackLUT() {
  const blackFloor = 16; // Ép vùng tối lờ nhờ (< 16) về 0 tuyệt đối
  const gamma = 1.18;    // Nén nhẹ vùng tối cho màu đen dày và sâu hơn
  for (let i = 0; i < 256; ++i) {
    if (i <= blackFloor) {
      deepBlackLUT[i] = 0;
    } else {
      let norm = (i - blackFloor) / (255 - blackFloor);
      // Kết hợp Gamma & S-curve nhẹ để giữ vùng sáng rực rỡ
      norm = Math.pow(norm, gamma);
      norm = norm < 0.5
        ? 0.5 * Math.pow(2 * norm, 1.08)
        : 1 - 0.5 * Math.pow(2 * (1 - norm), 1.08);
      deepBlackLUT[i] = Math.max(0, Math.min(255, Math.round(norm * 255)));
    }
  }
})();

function applyDeepBlackFilter(ctx2d, w, h) {
  const imgData = ctx2d.getImageData(0, 0, w, h);
  const d = imgData.data;
  const satBoost = 1.08; // Tăng 8% độ tươi màu sau khi hạ nền đen
  for (let i = 0; i < d.length; i += 4) {
    let r = deepBlackLUT[d[i]];
    let g = deepBlackLUT[d[i + 1]];
    let b = deepBlackLUT[d[i + 2]];
    const luma = 0.299 * r + 0.587 * g + 0.114 * b;
    d[i]     = Math.max(0, Math.min(255, Math.round(luma + (r - luma) * satBoost)));
    d[i + 1] = Math.max(0, Math.min(255, Math.round(luma + (g - luma) * satBoost)));
    d[i + 2] = Math.max(0, Math.min(255, Math.round(luma + (b - luma) * satBoost)));
  }
  ctx2d.putImageData(imgData, 0, 0);
}

// Export 240x240 Canvas with Letterbox
function getCroppedCanvas(targetSize=240) {
  const out = document.createElement('canvas');
  out.width = targetSize; out.height = targetSize;
  const t = out.getContext('2d');
  t.fillStyle = '#000000'; t.fillRect(0, 0, targetSize, targetSize);

  const f = Math.min(targetSize / sel.w, targetSize / sel.h);
  const ow = sel.w * f, oh = sel.h * f;
  const ox = (targetSize - ow) / 2, oy = (targetSize - oh) / 2;
  const r = imageRect();

  t.save();
  t.beginPath(); t.rect(ox, oy, ow, oh); t.clip();
  t.imageSmoothingEnabled = true; t.imageSmoothingQuality = 'high';
  t.drawImage(r.s, ox + (r.x - sel.x) * f, oy + (r.y - sel.y) * f, r.w * f, r.h * f);

  if (deepBlackToggle && deepBlackToggle.checked) {
    applyDeepBlackFilter(t, targetSize, targetSize);
  }

  if (overlay.text && overlay.text.length) {
    const size = Math.max(1, Math.round(overlay.size * f));
    t.font = getFontCSS(overlay.font, size);
    t.textBaseline = 'top';
    const tw = t.measureText(overlay.text).width;
    const tx = ox + (overlay.x - sel.x) * f;
    const ty = oy + (overlay.y - sel.y) * f;
    if (overlay.bg) {
      t.fillStyle = hexToRgba(overlay.bgColor, BG_ALPHA);
      roundRect(t, tx - PAD_X*f, ty - PAD_Y*f, tw + PAD_X*2*f, size*1.1 + BOX_EXTRA_H*f, overlay.bgRadius * f, true, false);
    }
    t.fillStyle = 'rgba(0,0,0,0.6)'; t.fillText(overlay.text, tx + SHADOW*f, ty + SHADOW*f);
    t.fillStyle = overlay.color; t.fillText(overlay.text, tx, ty);
  }
  t.restore();
  return out;
}

// Preview button
doCropBtn.addEventListener('click', ()=>{
  if (!imgLoaded) { alert(strings[lang].chooseFirst); return; }
  const out = getCroppedCanvas(240);
  previewArea.innerHTML = '';
  const im = document.createElement('img');
  im.src = out.toDataURL('image/jpeg', 0.88); im.width = 120; im.height = 120;
  previewArea.appendChild(im);
});

// Authenticated API helper & PIN pairing flow
function openPairRequired() {
  isAuthLocked = true;
  pairPanel.classList.add('open');
  pairToggleBtn.classList.add('on');
  pairStatusText.style.color = '#fcd34d';
  pairStatusText.innerText = strings[lang].pairLocked;
}

async function apiFetch(url, opts = {}) {
  const headers = Object.assign({}, opts.headers || {}, {
    'X-Frame-Key': getOrCreateWebKey()
  });
  const res = await fetch(url, Object.assign({}, opts, { headers }));
  if (res.status === 401) {
    openPairRequired();
  }
  return res;
}

async function loadPublicInfo() {
  try {
    const res = await fetch('/api/info', { cache: 'no-store' });
    if (!res.ok) return;
    const info = await res.json();
    const curAp = info.apSsid || 'ESP32S2_Frame';
    if (info.staConnected && info.staIp) {
      apBadge.innerHTML = `📶 <b>${info.staSsid}</b> (${info.staIp})`;
    } else {
      apBadge.innerHTML = `AP: <b>${curAp}</b>`;
    }
  } catch (_) {}
}

pairToggleBtn.addEventListener('click', () => {
  pairPanel.classList.toggle('open');
  if (pairPanel.classList.contains('open')) {
    pairPinInput.focus();
  }
});

pairPinInput.addEventListener('input', () => {
  pairPinInput.value = pairPinInput.value.replace(/\D/g, '').slice(0, 6);
});

async function submitPairPin() {
  const pin = pairPinInput.value.trim();
  if (pin.length !== 6) {
    pairStatusText.style.color = '#f87171';
    pairStatusText.innerText = strings[lang].pairInvalidPin;
    pairPinInput.focus();
    return;
  }
  pairSubmitBtn.disabled = true;
  try {
    const body = new URLSearchParams();
    body.append('pin', pin);
    body.append('deviceKey', getOrCreateWebKey());
    const res = await fetch('/api/pair', {
      method: 'POST',
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      body
    });
    const text = await res.text();
    if (res.ok) {
      isAuthLocked = false;
      pairPinInput.value = '';
      pairStatusText.style.color = '#34d399';
      pairStatusText.innerText = strings[lang].pairSuccess;
      await new Promise(r => setTimeout(r, 150));
      await refreshGallery();
      setTimeout(() => {
        pairPanel.classList.remove('open');
        pairToggleBtn.classList.remove('on');
      }, 900);
    } else {
      pairStatusText.style.color = '#f87171';
      pairStatusText.innerText = '⚠️ ' + (text || ('HTTP ' + res.status));
    }
  } catch (err) {
    pairStatusText.style.color = '#f87171';
    pairStatusText.innerText = strings[lang].connError + err;
  } finally {
    pairSubmitBtn.disabled = false;
  }
}

pairSubmitBtn.addEventListener('click', submitPairPin);
pairPinInput.addEventListener('keydown', e => {
  if (e.key === 'Enter') {
    e.preventDefault();
    submitPairPin();
  }
});

// Upload JPEG to ESP32
uploadBtn.addEventListener('click', async ()=>{
  if (!imgLoaded) { alert(strings[lang].chooseFirst); return; }
  uploadBtn.disabled = true;
  uploadBtn.innerText = strings[lang].uploading;

  const out = getCroppedCanvas(240);
  out.toBlob(async blob => {
    try {
      const fd = new FormData();
      fd.append('image', blob, 'photo.jpg');
      const resp = await apiFetch('/upload?key=' + encodeURIComponent(getOrCreateWebKey()), { method:'POST', body: fd });
      const message = await resp.text();
      if (resp.ok) {
        alert(message);
        await refreshGallery();
      } else if (resp.status === 401) {
        pairPinInput.focus();
      } else {
        alert('Lỗi: ' + message);
      }
    } catch (err) {
      alert(strings[lang].connError + err);
    } finally {
      uploadBtn.disabled = false;
      uploadBtn.innerText = strings[lang].upload;
    }
  }, 'image/jpeg', 0.88);
});

// Gallery & Status
async function refreshGallery() {
  try {
    const res = await apiFetch('/api/gallery', {cache:'no-store'});
    if (res.status === 401) {
      storageText.innerText = strings[lang].pairLocked;
      galleryList.innerHTML = `<div style="color:#fcd34d;font-size:12px;grid-column:1/-1">${strings[lang].pairLocked}</div>`;
      await loadPublicInfo();
      return;
    }
    if (!res.ok) throw new Error('HTTP ' + res.status);
    isAuthLocked = false;
    pairToggleBtn.classList.remove('on');
    pairStatusText.style.color = '#34d399';
    pairStatusText.innerText = strings[lang].pairReady;

    const data = await res.json();
    galleryList.innerHTML = '';

    const usedKB = Math.round(data.used / 1024);
    const totalKB = Math.round(data.total / 1024);
    const pct = Math.round((data.used / data.total) * 100);
    storageText.innerText = `${strings[lang].storagePrefix}${usedKB} KB / ${totalKB} KB (${data.items.length}${strings[lang].storagePhotos})`;
    storageFill.style.width = pct + '%';

    brightSlider.value = data.brightness;
    isSlideshowActive = !!data.slideshow;
    if (data.slideSec) slideSecSel.value = String(data.slideSec);
    isSlideRandom = !!data.slideRandom;
    updateSlideshowButtonUI();

    if (typeof data.staConnected !== 'undefined') {
      const curAp = data.apSsid || 'ESP32S2_Frame';
      if (data.staConnected && data.staIp) {
        apBadge.innerHTML = `📶 <b>${data.staSsid}</b> (${data.staIp})`;
        wifiStatusText.innerHTML = `✅ Đã kết nối: <b>${data.staSsid}</b> — IP: <b>${data.staIp}</b> — <a href="http://photoframe.local" style="color:var(--accent)">http://photoframe.local</a>`;
      } else if (data.staSsid) {
        apBadge.innerHTML = `AP: <b>${curAp}</b>`;
        wifiStatusText.innerHTML = `⚠️ Chưa kết nối được <b>${data.staSsid}</b> (Đang phát AP <b>${curAp}</b> - 192.168.4.1)`;
      } else {
        apBadge.innerHTML = `AP: <b>${curAp}</b>`;
        wifiStatusText.innerHTML = `Đang chạy chế độ AP độc lập (<b>${curAp}</b> - 192.168.4.1)`;
      }
      if (!wifiSsidInput.value && data.staSsid) wifiSsidInput.value = data.staSsid;
    }

    if (!data.items.length) {
      galleryList.innerHTML = `<div style="color:var(--muted);font-size:12px;grid-column:1/-1">${strings[lang].noPhotos}</div>`;
      return;
    }

    const encodedKey = encodeURIComponent(getOrCreateWebKey());
    data.items.forEach(item => {
      const card = document.createElement('div');
      card.id = 'photoCard_' + encodeURIComponent(item.name);
      card.className = 'galleryItem' + (item.active ? ' active' : '');

      const imgEl = document.createElement('img');
      imgEl.loading = 'lazy';
      imgEl.src = item.url + '&v=' + item.size + '&key=' + encodedKey;
      imgEl.alt = item.name;

      const del = document.createElement('button');
      del.className = 'delBtn';
      del.innerHTML = '✕';
      del.title = (lang === 'vi' ? 'Xóa ảnh này' : 'Delete photo');
      del.onclick = (e) => {
        e.stopPropagation();
        deletePhoto(item.name);
      };

      const caption = document.createElement('span');
      caption.textContent = item.name.replace('/photo_', '');

      card.append(imgEl, del, caption);
      card.onclick = () => selectPhoto(item.name);
      galleryList.appendChild(card);
    });
  } catch (err) {
    storageText.innerText = 'Lỗi nạp danh sách: ' + err.message;
  }
}

// Select photo instantly in client DOM
async function selectPhoto(name) {
  document.querySelectorAll('.galleryItem').forEach(el => el.classList.remove('active'));
  const target = document.getElementById('photoCard_' + encodeURIComponent(name));
  if (target) target.classList.add('active');
  try {
    const res = await apiFetch('/api/select?name=' + encodeURIComponent(name), { method:'POST' });
    if (!res.ok && res.status !== 401) alert('Không thể chọn ảnh');
  } catch (err) {
    alert(strings[lang].connError + err);
  }
}

// Delete photo
async function deletePhoto(name) {
  if (!confirm(strings[lang].deleteConfirm + `${name}?`)) return;
  try {
    const res = await apiFetch('/api/delete?name=' + encodeURIComponent(name), { method:'POST' });
    if (res.ok) await refreshGallery();
    else if (res.status !== 401) alert('Không thể xóa ảnh: ' + (await res.text()));
  } catch (e) {
    alert(strings[lang].deleteError + e);
  }
}

// Brightness PWM (Throttled by 100ms on input, saved on change)
let brightThrottle = null;
brightSlider.addEventListener('input', e => {
  if (brightThrottle) return;
  brightThrottle = setTimeout(() => { brightThrottle = null; }, 100);
  apiFetch(`/api/brightness?val=${e.target.value}&save=0`, { method:'POST' });
});
brightSlider.addEventListener('change', e => {
  apiFetch(`/api/brightness?val=${e.target.value}&save=1`, { method:'POST' });
});

// Slideshow toggle & settings
slideshowBtn.addEventListener('click', async () => {
  const nextState = isSlideshowActive ? '0' : '1';
  try {
    const res = await apiFetch(`/api/slideshow?state=${nextState}&sec=${slideSecSel.value}&random=${isSlideRandom ? 1 : 0}`, { method:'POST' });
    const msg = await res.text();
    if (res.ok) {
      isSlideshowActive = !isSlideshowActive;
      updateSlideshowButtonUI();
    } else if (res.status !== 401) {
      alert(msg);
    }
  } catch(e) { alert(strings[lang].connError + e); }
});

slideSecSel.addEventListener('change', async () => {
  try {
    await apiFetch(`/api/slideshow?sec=${slideSecSel.value}`, { method:'POST' });
  } catch(e) {}
});

slideRandomBtn.addEventListener('click', async () => {
  isSlideRandom = !isSlideRandom;
  updateSlideshowButtonUI();
  try {
    await apiFetch(`/api/slideshow?random=${isSlideRandom ? 1 : 0}`, { method:'POST' });
  } catch(e) {}
});

// Home Wi-Fi & mDNS Panel
wifiToggleBtn.addEventListener('click', () => {
  wifiPanel.classList.toggle('open');
});

qrShowBtn.addEventListener('click', async () => {
  try {
    await apiFetch('/api/qr?mode=app', { method:'POST' });
  } catch(e) { alert(strings[lang].connError + e); }
});

wifiScanSelect.addEventListener('change', () => {
  if (wifiScanSelect.value) wifiSsidInput.value = wifiScanSelect.value;
});

wifiScanBtn.addEventListener('click', async () => {
  wifiScanBtn.disabled = true;
  wifiScanBtn.innerText = '⏳...';
  try {
    const res = await apiFetch('/api/wifi/scan', { cache:'no-store' });
    if (!res.ok) return;
    const list = await res.json();
    wifiScanSelect.innerHTML = `<option value="">${strings[lang].wifiScanOpt}</option>`;
    list.forEach(item => {
      const opt = document.createElement('option');
      opt.value = item.ssid;
      opt.textContent = `${item.ssid} (${item.rssi} dBm)`;
      wifiScanSelect.appendChild(opt);
    });
  } catch(e) {
    alert(strings[lang].connError + e);
  } finally {
    wifiScanBtn.disabled = false;
    wifiScanBtn.innerText = strings[lang].wifiScanBtn;
  }
});

wifiSaveBtn.addEventListener('click', async () => {
  const ssid = wifiSsidInput.value.trim();
  const pass = wifiPassInput.value;
  if (!ssid) { alert('Vui lòng nhập tên Wi-Fi (SSID)!'); return; }
  wifiSaveBtn.disabled = true;
  wifiStatusText.innerText = strings[lang].wifiConnecting;
  try {
    const fd = new URLSearchParams();
    fd.append('ssid', ssid);
    fd.append('pass', pass);
    const res = await apiFetch('/api/wifi/save', { method:'POST', body: fd });
    if (!res.ok) {
      wifiSaveBtn.disabled = false;
      return;
    }
    setTimeout(async () => {
      await refreshGallery();
      wifiSaveBtn.disabled = false;
    }, 9000);
  } catch(e) {
    wifiSaveBtn.disabled = false;
    alert(strings[lang].connError + e);
  }
});

wifiClearBtn.addEventListener('click', async () => {
  try {
    const res = await apiFetch('/api/wifi/clear', { method:'POST' });
    if (!res.ok) return;
    wifiSsidInput.value = '';
    wifiPassInput.value = '';
    alert(strings[lang].wifiCleared);
    await refreshGallery();
  } catch(e) {
    alert(strings[lang].connError + e);
  }
});

refreshGalleryBtn.addEventListener('click', refreshGallery);

// Auto-poll active photo & Wi-Fi status while slideshow is running
setInterval(() => {
  if (isSlideshowActive && !isAuthLocked && !document.hidden) {
    refreshGallery();
  }
}, 4000);

// Initial setup
fitImageToCanvas();
applyLang();
refreshGallery();
updateHistoryButtons();
redraw();
</script>
</body>
</html>
)rawliteral";
