export default {
  async fetch(request) {
    const url = new URL(request.url);

    // 1. Icon SVG 3D chuẩn W3C
    if (url.pathname === "/icon.svg") {
      const svg = '<svg xmlns="http://w3.org" width="180" height="180" viewBox="0 0 180 180"><defs><radialGradient id="r1" cx="50%" cy="25%" r="75%"><stop offset="0%" stop-color="#ff5e5e"/><stop offset="50%" stop-color="#e50914"/><stop offset="100%" stop-color="#7a0006"/></radialGradient><radialGradient id="r2" cx="45%" cy="30%" r="70%"><stop offset="0%" stop-color="#ff3b2f"/><stop offset="65%" stop-color="#d9000d"/><stop offset="100%" stop-color="#6b0005"/></radialGradient><linearGradient id="g1" x1="0%" y1="0%" x2="0%" y2="100%"><stop offset="0%" stop-color="#ffffff" stop-opacity="0.55"/><stop offset="100%" stop-color="#ffffff" stop-opacity="0"/></linearGradient><linearGradient id="p1" x1="0%" y1="0%" x2="100%" y2="100%"><stop offset="0%" stop-color="#ffffff"/><stop offset="65%" stop-color="#efefef"/><stop offset="100%" stop-color="#c4c4c4"/></linearGradient></defs><rect width="180" height="180" fill="#141414"/><circle cx="90" cy="90" r="80" fill="url(#r1)"/><circle cx="90" cy="90" r="71" fill="#520004"/><circle cx="90" cy="90" r="69" fill="url(#r2)"/><path d="M 27,68 A 69,69 0 0,1 153,68 Q 90,94 27,68 Z" fill="url(#g1)"/><polygon points="73,53 128,90 73,127" fill="#3d0003" opacity="0.7" transform="translate(3, 5)"/><polygon points="72,52 127,90 72,128" fill="#b0b0b0" transform="translate(1, 2)"/><polygon points="72,52 127,90 72,128" fill="url(#p1)" stroke="#ffffff" stroke-width="1.5" stroke-linejoin="round"/></svg>';
      return new Response(svg, {
        headers: { "Content-Type": "image/svg+xml;charset=UTF-8", "Cache-Control": "public, max-age=86400" }
      });
    }

    if (url.pathname === "/img") {
      const imgUrl = url.searchParams.get("u") || "";
      if (!imgUrl) return new Response("", { status: 400 });
      const cache = caches.default;
      const cacheKey = new Request(url.toString(), request);
      let response = await cache.match(cacheKey);
      if (!response) {
        try {
          // 1. Dùng wsrv.nl chuyển ảnh WebP sang JPG cho iOS 10 (có đủ dấu /?url=)
          const proxyImg = "https://wsrv.nl" + "?url=" + encodeURIComponent(imgUrl) + "&w=200&h=280&fit=cover&output=jpg&q=55";
          let res = await fetch(proxyImg, { headers: { "User-Agent": "Mozilla/5.0" } });
          
          // 2. Nếu wsrv.nl bị chặn, tải trực tiếp ảnh gốc từ server phim
          if (!res.ok) {
            res = await fetch(imgUrl, { headers: { "User-Agent": "Mozilla/5.0", "Referer": "https://vsmov.com" } });
          }

          if (res.ok) {
            const cType = res.headers.get("Content-Type") || "image/jpeg";
            response = new Response(res.body, {
              headers: { "Content-Type": cType, "Cache-Control": "public, max-age=2592000" }
            });
            await cache.put(cacheKey, response.clone());
          } else {
            return new Response("", { status: 404 });
          }
        } catch (e) {
          return new Response("", { status: 502 });
        }
      }
      return response;
    }





    
    if (url.pathname === "/api") {
      const path = url.searchParams.get("path") || "";
      try {
        const res = await fetch("https://vsmov.com" + path, { headers: { "User-Agent": "Mozilla/5.0", "Accept": "application/json" } });
        const text = await res.text();
        if (!text || text.trim().charAt(0) === "<") {
          return new Response(JSON.stringify({ status: false, items: [] }), { headers: { "Content-Type": "application/json;charset=UTF-8" } });
        }
        return new Response(text, { headers: { "Content-Type": "application/json;charset=UTF-8", "Access-Control-Allow-Origin": "*" } });
      } catch (e) {
        return new Response(JSON.stringify({ status: false, items: [] }), { headers: { "Content-Type": "application/json;charset=UTF-8" } });
      }
    }

        if (url.pathname === "/m3u8") {
      const targetUrl = url.searchParams.get("u") || "";
      if (!targetUrl) return new Response("", { status: 400 });
      const refOrigin = url.searchParams.get("o") || new URL(targetUrl).origin;

      try {
        // Chỉ gửi Referer khi tải file .m3u8; nếu tải mảnh video (.png/.ts) thì bỏ Referer để khớp no-referrer
        const isPlaylist = targetUrl.indexOf(".m3u8") !== -1;
        const reqHeaders = {
          "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
          "Accept": "*/*"
        };
        if (isPlaylist) {
          reqHeaders["Referer"] = refOrigin + "/";
        }

        const res = await fetch(targetUrl, { headers: reqHeaders });
        if (!res.ok) return new Response("", { status: res.status });

        const contentType = res.headers.get("Content-Type") || "";
        if (isPlaylist || contentType.indexOf("mpegurl") !== -1) {
          const m3u8Text = await res.text();
          const baseUrl = targetUrl.substring(0, targetUrl.lastIndexOf("/") + 1);
          const originUrl = new URL(targetUrl).origin;
          const rawLines = m3u8Text.split("\n");
          const oParam = "&o=" + encodeURIComponent(refOrigin);

          // Lọc sạch quảng cáo (#EXT-X-DISCONTINUITY) và trả về danh sách mảnh gốc cho Safari tự tải
          let skipAd = false;
          const lines = rawLines.map((line, idx) => {
            const trimmed = line.trim();
            if (!trimmed) return "";

            if (trimmed === "#EXT-X-DISCONTINUITY") {
              const next1 = (rawLines[idx + 1] || "").trim();
              const next2 = (rawLines[idx + 2] || "").trim();
              const sampleUrl = next1.charAt(0) === "#" ? next2 : next1;

              // Nếu đoạn sau DISCONTINUITY không mang định dạng phim chính -> bật cờ cắt bỏ quảng cáo
              if (sampleUrl && sampleUrl.indexOf("file-tiktok_") === -1 && sampleUrl.indexOf(".m3u8") === -1) {
                skipAd = true;
              } else {
                skipAd = false;
              }
              return ""; // Xóa thẻ #EXT-X-DISCONTINUITY để Safari iOS 10 không bị khựng/rớt luồng
            }

            if (skipAd) return "";
            if (trimmed.charAt(0) === "#") return line;

            const absLine = trimmed.indexOf("http") === 0 ? trimmed : (trimmed.charAt(0) === "/" ? originUrl + trimmed : baseUrl + trimmed);
            return absLine.indexOf(".m3u8") !== -1
              ? (url.origin + "/m3u8?u=" + encodeURIComponent(absLine) + oParam)
              : absLine; // Trả thẳng link .png/.ts gốc để Safari tự tải trực tiếp
          }).filter(Boolean);

          return new Response(lines.join("\n"), {
            headers: {
              "Content-Type": "application/vnd.apple.mpegurl",
              "Access-Control-Allow-Origin": "*"
            }
          });
        }

        return new Response(res.body, {
          headers: {
            "Content-Type": "video/mp2t",
            "Access-Control-Allow-Origin": "*",
            "Cache-Control": "public, max-age=86400"
          }
        });
      } catch (e) {
        return new Response("", { status: 502 });
      }
    }
l.searchParams.get("u") || "";
      if (!targetUrl) return new Response("", { status: 400 });
      const refOrigin = url.searchParams.get("o") || new URL(targetUrl).origin;
      try {
        const res = await fetch(targetUrl, {
          headers: {
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
            "Accept": "*/*",
            "Origin": refOrigin
          }
        });
        const contentType = res.headers.get("Content-Type") || "";
        if (targetUrl.indexOf(".m3u8") !== -1 || contentType.indexOf("mpegurl") !== -1) {
          let m3u8Text = await res.text();
          const baseUrl = targetUrl.substring(0, targetUrl.lastIndexOf("/") + 1);
          const originUrl = new URL(targetUrl).origin;
          const lines = m3u8Text.split("\n").map(line => {
            const trimmed = line.trim();
            if (!trimmed || trimmed.charAt(0) === "#") return line;
            const absLine = trimmed.indexOf("http") === 0 ? trimmed : (trimmed.charAt(0) === "/" ? originUrl + trimmed : baseUrl + trimmed);
            return absLine.indexOf(".m3u8") !== -1 ? (url.origin + "/m3u8?u=" + encodeURIComponent(absLine) + "&o=" + encodeURIComponent(refOrigin)) : absLine;

          });
          return new Response(lines.join("\n"), {
            headers: { "Content-Type": "application/vnd.apple.mpegurl", "Access-Control-Allow-Origin": "*" }
          });
        }
        return new Response(res.body, {
          headers: { "Content-Type": "video/mp2t", "Access-Control-Allow-Origin": "*", "Cache-Control": "public, max-age=86400" }
        });
      } catch (e) {
        return new Response("", { status: 502 });
      }
    }


        const html = `<!DOCTYPE html>
<html lang="vi">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
  <meta name="apple-mobile-web-app-capable" content="yes">
  <meta name="apple-mobile-web-app-status-bar-style" content="black">
  <meta name="apple-mobile-web-app-title" content="VSMOV">
  <link rel="apple-touch-icon" sizes="180x180" href="/icon.png">
  <title>VSMOV Lite iOS 10</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; -webkit-tap-highlight-color: transparent; }
    body { background: #111; color: #eee; font-family: Helvetica, Arial, sans-serif; padding-bottom: 16px; }
    header { background: #1a1a1a; padding: 8px 10px; border-bottom: 1px solid #333; overflow: hidden; }
    .brand { float: left; font-size: 16px; font-weight: bold; color: #e50914; line-height: 28px; }
    .search-box { float: right; }
    input, button { background: #262626; color: #fff; border: 1px solid #444; padding: 5px 10px; border-radius: 4px; font-size: 13px; outline: none; -webkit-appearance: none; }
    input { width: 145px; margin-right: 4px; }
    button.primary { background: #e50914; border-color: #e50914; font-weight: bold; }
    .tabs { padding: 6px 8px; overflow-x: auto; white-space: nowrap; -webkit-overflow-scrolling: touch; background: #161616; border-bottom: 1px solid #222; }
    .tab { display: inline-block; background: #262626; padding: 5px 11px; border-radius: 12px; font-size: 12px; margin-right: 5px; }
    .tab.active { background: #e50914; font-weight: bold; }
        /* Dạng lưới tương thích iOS 10 */
    .list { padding: 6px 4px; font-size: 0; }
    .card {
      display: inline-block;
      width: 33.33%; /* Chia 3 cột trên điện thoại */
      padding: 4px;
      vertical-align: top;
      font-size: 13px;
    }
    .card-inner {
      background: #1a1a1a;
      border-radius: 5px;
      border: 1px solid #262626;
      overflow: hidden;
    }
    .card-img {
      position: relative;
      width: 100%;
      padding-top: 140%; /* Tỷ lệ khung hình poster chuẩn 2:3 */
      background: #222;
    }
    .card-img img {
      position: absolute;
      top: 0; left: 0;
      width: 100%; height: 100%;
      object-fit: cover;
      display: block;
    }
    .tag {
      position: absolute;
      top: 4px; left: 4px;
      background: rgba(229, 9, 20, 0.9);
      color: #fff;
      font-size: 9px;
      font-weight: bold;
      padding: 2px 4px;
      border-radius: 3px;
    }
    .ep-badge {
      position: absolute;
      bottom: 4px; right: 4px;
      background: rgba(0, 0, 0, 0.75);
      color: #eee;
      font-size: 9px;
      padding: 2px 4px;
      border-radius: 3px;
    }
    .card-title {
      padding: 6px 5px;
      font-size: 12px;
      font-weight: bold;
      color: #fff;
      line-height: 1.25;
      height: 40px; /* Cố định chiều cao 2 dòng để các ô đều nhau */
      overflow: hidden;
      display: -webkit-box;
      -webkit-line-clamp: 2;
      -webkit-box-orient: vertical;
    }

    #player-view { display: none; padding: 10px; }
    .player-top { overflow: hidden; margin-bottom: 8px; }
    .player-top h3 { float: left; font-size: 15px; line-height: 30px; width: 72%; overflow: hidden; white-space: nowrap; text-overflow: ellipsis; }
    .player-top button { float: right; }
    video, iframe { width: 100%; height: 290px; background: #000; border: none; display: block; }
    .mode-bar { margin-top: 8px; }
    .mode-btn { font-size: 12px; padding: 6px 10px; margin-right: 6px; background: #262626; border: 1px solid #444; color: #ccc; }
    .mode-btn.active { background: #2b5876; border-color: #4e89ae; color: #fff; font-weight: bold; }
    
    .section-title { margin: 10px 0 5px; font-size: 12px; color: #aaa; font-weight: bold; }
    .audio-btn { display: inline-block; background: #262626; border: 1px solid #444; padding: 7px 11px; border-radius: 4px; font-size: 12px; margin-right: 6px; margin-bottom: 5px; font-weight: bold; }
    .audio-btn.active { background: #e50914; border-color: #e50914; color: #fff; }
    .audio-btn.disabled { opacity: 0.35; }
    .ep-btn { display: inline-block; background: #262626; border: 1px solid #444; padding: 6px 9px; border-radius: 4px; font-size: 12px; min-width: 44px; text-align: center; margin-right: 4px; margin-bottom: 4px; }
    .ep-btn.active { background: #e50914; border-color: #e50914; font-weight: bold; }
    .movie-desc { background: #1a1a1a; padding: 8px; border-radius: 5px; font-size: 12px; color: #ccc; line-height: 1.4; margin-top: 6px; }
    .pagination { text-align: center; padding: 8px 0; }
  </style>
</head>


<body>
  <header>
    <div class="brand">▶PHIMMOV</div>
    <div class="search-box">
      <input type="text" id="search-input" placeholder="Tìm phim..." onkeydown="if(event.keyCode===13) searchMovie()">
      <button class="primary" onclick="searchMovie()">Tìm</button>
    </div>
  </header>

  <div id="browse-view">
<div class="tabs">
  <div class="tab active" onclick="loadCategory('/api/danh-sach/phim-moi-cap-nhat?page=', this)">Mới Cập Nhật</div>


  <div class="tab" onclick="loadCategory('/api/the-loai/chinh-kich?type=series&country=trung-quoc&year=2026&page=', this)">Bộ Chính Kịch</div>



  <div class="tab" onclick="loadCategory('/api/danh-sach/phim-bo?sort_lang=thuyet-minh&year=2026&page=', this)">Lẻ Thuyết Minh</div>

  <div class="tab" onclick="loadCategory('/api/the-loai/co-trang?country=trung-quoc&type=series&page=', this)">Cổ Trang TQ</div>
  <div class="tab" onclick="loadCategory('/api/the-loai/hoat-hinh?page=', this)">Hoạt Hình</div>
  <div class="tab" onclick="loadCategory('/api/quoc-gia/hong-kong?type=series&page=', this)">Hồng Kông</div>
</div>

    <div id="movie-grid" class="list"></div>
    <div class="pagination">
      <button onclick="changePage(-1)">« Trước</button>
      <span id="page-num" style="margin: 0 12px; font-size: 13px;">Trang 1</span>
      <button onclick="changePage(1)">Sau »</button>
    </div>
  </div>

  <div id="player-view">
    <div class="player-top">
      <h3 id="modal-title">Đang tải...</h3>
      <button class="primary" onclick="closePlayer()">« Quay lại</button>
    </div>
    <video id="video-player" controls playsinline webkit-playsinline></video>
    <iframe id="embed-player" style="display:none;" allowfullscreen></iframe>
    <div class="mode-bar" style="overflow: hidden;">
     <button id="btn-m3u8" class="mode-btn active" onclick="switchMode(0)">Luồng Chính (M3U8)</button>
     <button id="btn-embed" class="mode-btn" onclick="switchMode(1)">Link Dự Phòng (Embed)</button>
    
  </div>

    <div class="section-title">1. CHỌN LUỒNG ÂM THANH:</div>
    <div id="audio-group-list"></div>
    <div id="sub-server-list" style="margin-top:5px;"></div>
    <div class="section-title">2. CHỌN TẬP PHIM:</div>
    <div id="episode-list"></div>
    <div class="section-title">NỘI DUNG PHIM:</div>
    <div id="modal-desc" class="movie-desc"></div>
  </div>

  <script>
    var curPath = "/api/danh-sach/phim-moi-cap-nhat?limit=20&page=";
    var curPage = 1;
    var curItems = new Array();
    var audioList = new Array();
    var curGroupIdx = 0;
    var curSubIdx = 0;
    var curEpIdx = 0;
    var playMode = 0;
    var savedScrollY = 0;

    function msg(t) {
      document.getElementById("movie-grid").innerHTML = "<p style='padding:14px;color:#ff6b6b;font-size:13px;'>" + t + "</p>";
    }

    function api(p, cb) {
      var x = new XMLHttpRequest();
      x.open("GET", "/api?path=" + encodeURIComponent(p), true);
      x.onreadystatechange = function() {
        if (x.readyState === 4) {
          if (x.status === 200) {
            var raw = x.responseText || "";
            if (!raw || raw.charAt(0) === "<") {
              msg("Server đang bận, vui lòng bấm thử lại.");
              return;
            }
            try { cb(JSON.parse(raw)); } catch (e) { msg("Lỗi dữ liệu, vui lòng thử lại."); }
          } else {
            msg("Lỗi kết nối (" + x.status + ")");
          }
        }
      };
      x.send();
    }

    function fixImg(u, cdn) {
      if (!u) return "/icon.png";
      if (u.indexOf("http") !== 0) {
        while (u.charAt(0) === "/") u = u.substring(1);
        // Nếu đường dẫn chưa có thư mục uploads/movies mà cdn chỉ là domain gốc
        if (cdn.indexOf("uploads") === -1 && u.indexOf("uploads") === -1) {
          u = cdn + "uploads/movies/" + u;
        } else {
          u = cdn + u;
        }
      }
      return "/img?u=" + encodeURIComponent(u);
    }


    function loadCategory(p, el) {
      var t = document.querySelectorAll(".tab");
      for (var i = 0; i < t.length; i++) t[i].className = "tab";
      if (el) el.className = "tab active";
      curPath = p;
      curPage = 1;
      fetchMovies();
    }

    function changePage(d) {
      if (curPage + d < 1) return;
      curPage += d;
      fetchMovies();
      window.scrollTo(0, 0);
    }

    function searchMovie() {
      var k = document.getElementById("search-input").value.replace(/^\s+|\s+$/g, "");
      if (!k) return;
      closePlayer();
      msg("Đang tìm kiếm...");
      api("/api/tim-kiem?keyword=" + encodeURIComponent(k) + "&limit=15", renderGrid);
    }

    function fetchMovies() {
      document.getElementById("page-num").innerText = "Trang " + curPage;
      msg("Đang tải danh sách...");
      api(curPath + curPage, renderGrid);
    }

    function renderGrid(r) {
      var all = r.items || (r.data && r.data.items) || new Array();
      curItems = all.slice(0, 15);
      var cdn = r.pathImage || (r.data && r.data.APP_DOMAIN_CDN_IMAGE) || "https://vsmov.com";
      if (cdn.charAt(cdn.length - 1) !== "/") cdn += "/";
      var h = "";
      for (var i = 0; i < curItems.length; i++) {
        var m = curItems[i];
        var rawImg = m.thumb_url || m.poster_url || "";
        var tagHtml = m.lang ? '<span class="tag">' + m.lang + '</span>' : '';
        var epInfo = m.episode_current ? m.episode_current : (m.year ? String(m.year) : "");
        var epHtml = epInfo ? '<span class="ep-badge">' + epInfo + '</span>' : '';
        
        h += '<div class="card" onclick="openIdx(' + i + ')">'
           +   '<div class="card-inner">'
           +     '<div class="card-img">'
           +       '<img src="' + fixImg(rawImg, cdn) + '">'
           +       tagHtml
           +       epHtml
           +     '</div>'
           +     '<div class="card-title">' + m.name + '</div>'
           +   '</div>'
           + '</div>';
      }
      if (!h) msg("Không có phim ở mục này.");
      else document.getElementById("movie-grid").innerHTML = h;
    }

    function addServerToGroups(srv) {
      var nameLow = String(srv.server_name || "").toLowerCase();
      if (nameLow.indexOf("lồng tiếng") !== -1 || nameLow.indexOf("long tieng") !== -1) {
        audioList[2].items.push(srv);
      } else if (nameLow.indexOf("thuyết minh") !== -1 || nameLow.indexOf("thuyet minh") !== -1) {
        audioList[1].items.push(srv);
      } else {
        audioList[0].items.push(srv);
      }
    }



    function openIdx(idx) {
      var m = curItems[idx];
      if (!m) return;
      savedScrollY = window.pageYOffset || 0;
      document.getElementById("browse-view").style.display = "none";
      document.getElementById("player-view").style.display = "block";
      window.scrollTo(0, 0);

      document.getElementById("modal-title").innerText = "Đang tải...";
      document.getElementById("audio-group-list").innerHTML = "";
      document.getElementById("sub-server-list").innerHTML = "";
      document.getElementById("episode-list").innerHTML = "";

      audioList = [
        { title: "Vietsub", items: new Array() },
        { title: "Thuyết Minh", items: new Array() },
        { title: "Lồng Tiếng", items: new Array() }
      ];

      api("/api/phim/" + m.slug, function(r) {
        var mv = r.movie || (r.data && r.data.item) || {};
        document.getElementById("modal-title").innerText = mv.name || "Chi tiết";
        document.getElementById("modal-desc").innerHTML = mv.content || "";

        var epsData = r.episodes || mv.episodes || new Array();
        for (var i = 0; i < epsData.length; i++) {
          addServerToGroups(epsData[i]);
        }

        curGroupIdx = 0;
        if (curPath.indexOf("thuyet-minh") !== -1 && audioList[1].items.length > 0) curGroupIdx = 1;
        else if (curPath.indexOf("long-tieng") !== -1 && audioList[2].items.length > 0) curGroupIdx = 2;
        else if (audioList[0].items.length > 0) curGroupIdx = 0;
        else if (audioList[1].items.length > 0) curGroupIdx = 1;
        else if (audioList[2].items.length > 0) curGroupIdx = 2;

        curSubIdx = 0;
        renderAudioTabs();
        renderSubServers();
        renderEpisodes(0);
      });
    }

    function renderAudioTabs() {
      var h = "";
      for (var i = 0; i < audioList.length; i++) {
        var g = audioList[i];
        var count = g.items.length;
        var cls = "audio-btn";
        if (i === curGroupIdx) cls += " active";
        if (count === 0) cls += " disabled";
        var statusText = (count > 0) ? count : "0";
        var clickAttr = (count > 0) ? ' onclick="selectAudioGroup(' + i + ')"' : '';
        h += '<div class="' + cls + '"' + clickAttr + '>' + g.title + ' (' + statusText + ')</div>';
      }
      document.getElementById("audio-group-list").innerHTML = h;
    }

    function selectAudioGroup(idx) {
      if (!audioList[idx] || audioList[idx].items.length === 0) return;
      curGroupIdx = idx;
      curSubIdx = 0;
      renderAudioTabs();
      renderSubServers();
      renderEpisodes(0);
    }

    function renderSubServers() {
      var list = (audioList[curGroupIdx] && audioList[curGroupIdx].items) || new Array();
      if (list.length <= 1) {
        document.getElementById("sub-server-list").innerHTML = "";
        return;
      }
      var h = "";
      for (var i = 0; i < list.length; i++) {
        var cls = (i === curSubIdx) ? "ep-btn active" : "ep-btn";
        h += '<div class="' + cls + '" onclick="selectSubServer(' + i + ')">' + (list[i].server_name || ("Link " + (i + 1))) + '</div>';
      }
      document.getElementById("sub-server-list").innerHTML = h;
    }

    function selectSubServer(i) {
      curSubIdx = i;
      renderSubServers();
      renderEpisodes(0);
    }

    function renderEpisodes(ep) {
      var list = (audioList[curGroupIdx] && audioList[curGroupIdx].items) || new Array();
      var srv = list[curSubIdx];
      if (!srv) {
        document.getElementById("episode-list").innerHTML = "<span style='color:#888;font-size:12px;'>Chưa có tập phim cho luồng này.</span>";
        return;
      }
      var eps = srv.server_data || new Array();
      var h = "";
      for (var i = 0; i < eps.length; i++) {
        var epLabel = String(eps[i].name || "");
        if (epLabel && epLabel.toLowerCase().indexOf("tập") === -1 && epLabel.toLowerCase().indexOf("full") === -1) {
          epLabel = "Tập " + epLabel;
        }
        h += '<div class="ep-btn" id="ep-' + i + '" onclick="playEp(' + i + ')">' + epLabel + '</div>';
      }
      document.getElementById("episode-list").innerHTML = h;
      if (eps.length > 0) playEp(ep);
    }

    function switchMode(mode) {
      playMode = mode;
      document.getElementById("btn-m3u8").className = (mode === 0) ? "mode-btn active" : "mode-btn";
      document.getElementById("btn-embed").className = (mode === 1) ? "mode-btn active" : "mode-btn";
      playEp(curEpIdx);
    }

    function destroyVideoElement() {
      var oldV = document.getElementById("video-player");
      if (oldV) {
        try {
          oldV.onended = null;
          oldV.pause();
          oldV.removeAttribute("src");
          oldV.load();
        } catch (e) {}
        if (oldV.parentNode) oldV.parentNode.removeChild(oldV);
      }
    }

    function createFreshVideoElement() {
      destroyVideoElement();
      var v = document.createElement("video");
      v.id = "video-player";
      v.setAttribute("controls", "controls");
      v.setAttribute("playsinline", "playsinline");
      v.setAttribute("webkit-playsinline", "webkit-playsinline");

      var f = document.getElementById("embed-player");
      f.parentNode.insertBefore(v, f);
      return v;
    }
  



    function playEp(ep) {
      var list = (audioList[curGroupIdx] && audioList[curGroupIdx].items) || new Array();
      var srv = list[curSubIdx];
      var eps = (srv && srv.server_data) || new Array();
      if (!eps[ep]) return;

      curEpIdx = ep;
      var btns = document.querySelectorAll("#episode-list .ep-btn");
      for (var i = 0; i < btns.length; i++) btns[i].className = "ep-btn";
      var ab = document.getElementById("ep-" + ep);
      if (ab) ab.className = "ep-btn active";

      var f = document.getElementById("embed-player");
      var m3u8Url = eps[ep].link_m3u8 || "";
      var embedUrl = eps[ep].link_embed || "";

      if (playMode === 1 && embedUrl) {
        destroyVideoElement();
        f.style.display = "block";
        f.src = embedUrl;
        return;
      }

      var streamUrl = m3u8Url;
      if (!streamUrl && embedUrl.indexOf("/video/") !== -1) {
        var rawM3u8 = embedUrl.replace("/video/", "/stream/") + "/master.m3u8";
        var embedOrigin = embedUrl.split("/video/")[0];
        streamUrl = "/m3u8?u=" + encodeURIComponent(rawM3u8) + "&o=" + encodeURIComponent(embedOrigin);
      }

      f.src = "about:blank";
      f.style.display = "none";
      var freshV = createFreshVideoElement();
      freshV.style.display = "block";
      freshV.src = streamUrl;
      freshV.load();
      freshV.play();
      freshV.onended = function() {
        if (ep + 1 < eps.length) playEp(ep + 1);
      };
    }

    function closePlayer() {
      destroyVideoElement();
      var f = document.getElementById("embed-player");
      if (f) {
        f.src = "about:blank";
        f.style.display = "none";
      }
      document.getElementById("player-view").style.display = "none";
      document.getElementById("browse-view").style.display = "block";
      window.scrollTo(0, savedScrollY);
    }


    fetchMovies();
  </script>
</body>
</html>`;

    return new Response(html, {
      headers: {
        "Content-Type": "text/html;charset=UTF-8",
        "Cache-Control": "no-store, no-cache, must-revalidate"
      }
    });
  }
};
