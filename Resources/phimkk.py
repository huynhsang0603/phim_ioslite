export default {
  async fetch(request) {
    const url = new URL(request.url);

    // 1. Icon App chuẩn W3C SVG
    if (url.pathname === "/icon.svg") {
      const ns = "http://w3.org" + "/2000/svg";
      const svg = '<svg xmlns="' + ns + '" width="180" height="180" viewBox="0 0 180 180"><rect width="180" height="180" rx="40" fill="#e50914"/><polygon points="65,45 135,90 65,135" fill="#ffffff"/></svg>';
      return new Response(svg, {
        headers: {
          "Content-Type": "image/svg+xml;charset=UTF-8",
          "Cache-Control": "public, max-age=86400"
        }
      });
    }

              // 3. Ép chuyển WebP -> JPEG trực tiếp bằng Cloudflare (Không bị phimimg.com chặn)
    if (url.pathname === "/img") {
      const imgUrl = url.searchParams.get("u") || "";
      if (!imgUrl) return new Response("", { status: 400 });

      try {
        // Cloudflare tự tải ảnh gốc kèm Referer hợp lệ và chuyển sang JPEG
        let res = await fetch(imgUrl, {
          headers: {
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
            "Referer": "https://phimapi.com",
            "Accept": "image/webp,image/*,*/*;q=0.8"
          },
           cf: {
            image: {
              width: 240,
              height: 340,
              fit: "cover",
              format: "jpeg",
              quality: 75
            }
          }

        });

        if (res.ok) {
          return new Response(res.body, {
            headers: {
              "Content-Type": "image/jpeg",
              "Cache-Control": "public, max-age=86400"
            }
          });
        }
      } catch (e) {}

      return new Response("", { status: 404 });
    }


    // 4. Proxy API chống lỗi HTML / JSON Parse Error
    if (url.pathname === "/api") {
      const path = url.searchParams.get("path") || "";
      try {
        const res = await fetch("https://phimapi.com" + path, {
          headers: { "User-Agent": "Mozilla/5.0", "Accept": "application/json" }
        });
        const text = await res.text();
        if (!text || text.trim().charAt(0) === "<") {
          return new Response(JSON.stringify({ status: false, items: [] }), {
            headers: { "Content-Type": "application/json;charset=UTF-8" }
          });
        }
        return new Response(text, {
          headers: {
            "Content-Type": "application/json;charset=UTF-8",
            "Access-Control-Allow-Origin": "*"
          }
        });
      } catch (e) {
        return new Response(JSON.stringify({ status: false, items: [] }), {
          headers: { "Content-Type": "application/json;charset=UTF-8" }
        });
      }
    }

    const html = `<!DOCTYPE html>
<html lang="vi">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
  <meta name="apple-mobile-web-app-capable" content="yes">
  <meta name="apple-mobile-web-app-status-bar-style" content="black">
  <meta name="apple-mobile-web-app-title" content="KKPhim">
  <link rel="apple-touch-icon" sizes="180x180" href="/icon.png">
  <title>KKPhim Lite iOS 10</title>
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
    .list { padding: 8px 6px; font-size: 0; }
    .card { display: inline-block; width: 31.33%; margin: 0 1% 10px; background: #1a1a1a; border-radius: 6px; border: 1px solid #262626; overflow: hidden; vertical-align: top; }
    .card-img { position: relative; width: 100%; height: 175px; background: #222; }
    .card-img img { width: 100%; height: 100%; object-fit: cover; display: block; }
    .card-tag { position: absolute; top: 4px; left: 4px; background: #e50914; color: #fff; font-size: 10px; font-weight: bold; padding: 2px 5px; border-radius: 3px; }
    .card-ep { position: absolute; bottom: 4px; right: 4px; background: rgba(0,0,0,0.75); color: #fff; font-size: 10px; padding: 2px 5px; border-radius: 3px; }
    .card-title { font-size: 12px; font-weight: bold; color: #fff; padding: 6px; height: 42px; line-height: 1.25; overflow: hidden; }

    .tag { display: inline-block; background: #e50914; color: #fff; font-size: 10px; font-weight: bold; padding: 1px 5px; border-radius: 3px; margin-right: 5px; }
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
    <div class="brand">▶ KKPHIM</div>
    <div class="search-box">
      <input type="text" id="search-input" placeholder="Tìm phim..." onkeydown="if(event.keyCode===13) searchMovie()">
      <button class="primary" onclick="searchMovie()">Tìm</button>
    </div>
  </header>

  <div id="browse-view">
    <div class="tabs">
      
      <div class="tab active" onclick="loadCategory('/v1/api/home?page=', this)">Mới Cập Nhật</div>
      <div class="tab" onclick="loadCategory('/v1/api/the-loai/co-trang?country=trung-quoc&page=', this)">Cổ Trang TQ</div>
      <div class="tab" onclick="loadCategory('/v1/api/danh-sach/phim-bo?sort_lang=thuyet-minh&country=trung-quoc&page=', this)">Bộ Thuyết Minh</div>
      <div class="tab" onclick="loadCategory('/v1/api/danh-sach/phim-bo?sort_lang=long-tieng&page=', this)">Bộ Lồng Tiếng</div>
      <div class="tab" onclick="loadCategory('/v1/api/danh-sach/phim-le?sort_lang=thuyet-minh&year=2026&page=', this)">Lẻ Thuyết Minh</div>
      <div class="tab" onclick="loadCategory('/v1/api/danh-sach/phim-le?sort_lang=long-tieng&country=trung-quoc&year=2026&page=', this)">Lẻ Lồng Tiếng</div>
     
      <div class="tab" onclick="loadCategory('/v1/api/the-loai/hoat-hinh?limit=15&page=', this)">Hoạt Hình</div>
      <div class="tab" onclick="loadCategory('/v1/api/quoc-gia/hong-kong?limit=15&year=2026&page=', this)">Hồng Kông</div>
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
    <div class="mode-bar">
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
    var curPath = "/v1/api/home?limit=15&page=";
    var curPage = 1;
    var totalPages = 1;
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
        u = cdn + u;
      }
      return "/img?u=" + encodeURIComponent(u) + "&v=7";
    }




    function loadCategory(p, el) {
      var t = document.querySelectorAll(".tab");
      for (var i = 0; i < t.length; i++) t[i].className = "tab";
      if (el) el.className = "tab active";
      curPath = p;
      curPage = 1;
      totalPages = 1;
      fetchMovies();
    }
    function changePage(d) {
      var next = curPage + d;
      if (next < 1 || next > totalPages) return;
      curPage = next;
      fetchMovies();
      window.scrollTo(0, 0);
    }

    function searchMovie() {
      var k = document.getElementById("search-input").value.replace(/^\s+|\s+$/g, "");
      if (!k) return;
      closePlayer();
      curPath = "/v1/api/tim-kiem?keyword=" + encodeURIComponent(k) + "&limit=15&page=";
      curPage = 1;
      totalPages = 1;
      fetchMovies();
    }

    function fetchMovies() {
      document.getElementById("page-num").innerText = "Trang " + curPage + " / " + totalPages;
      msg("Đang tải danh sách...");
      api(curPath + curPage, renderGrid);
    }

    function renderGrid(r) {
      var all = r.items || (r.data && r.data.items) || new Array();
      var pag = (r.data && r.data.params && r.data.params.pagination) || r.pagination || null;
      if (pag && pag.totalPages) {
        totalPages = parseInt(pag.totalPages, 10) || 1;
      } else {
        totalPages = (all.length >= 15) ? (curPage + 1) : curPage;
      }
      document.getElementById("page-num").innerText = "Trang " + curPage + " / " + totalPages;

      curItems = all.slice(0, 15);
      var cdn = r.pathImage || (r.data && r.data.APP_DOMAIN_CDN_IMAGE) || "https://phimimg.com";
      if (cdn.charAt(cdn.length - 1) !== "/") cdn += "/";
      var h = "";
      for (var i = 0; i < curItems.length; i++) {
        var m = curItems[i];
        var rawImg = m.poster_url || m.thumb_url || "";
        var tagHtml = m.lang ? '<span class="card-tag">' + m.lang + '</span>' : '';
        var epInfo = m.episode_current ? '<span class="card-ep">' + m.episode_current + '</span>' : '';
        h += '<div class="card" onclick="openIdx(' + i + ')">'
           + '<div class="card-box">'
           + '<div class="card-img"><img src="' + fixImg(rawImg, cdn) + '">' + tagHtml + epInfo + '</div>'
           + '<div class="card-title">' + m.name + '</div>'
           + '</div></div>';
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

    function switchMode(mode) {
      playMode = mode;
      document.getElementById("btn-m3u8").className = (mode === 0) ? "mode-btn active" : "mode-btn";
      document.getElementById("btn-embed").className = (mode === 1) ? "mode-btn active" : "mode-btn";
      playEp(curEpIdx);
    }

    function playStreamOnVideo(f, streamUrl, ep, eps) {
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

      if (m3u8Url) {
        playStreamOnVideo(f, m3u8Url, ep, eps);
      } else if (embedUrl) {
        var titleEl = document.getElementById("modal-title");
        var oldTitle = titleEl.innerText;
        titleEl.innerText = "Đang tách luồng iOS 10...";

        var x = new XMLHttpRequest();
        x.open("GET", "/extract?u=" + encodeURIComponent(embedUrl), true);
        x.onreadystatechange = function() {
          if (x.readyState === 4) {
            titleEl.innerText = oldTitle;
            if (x.status === 200) {
              try {
                var data = JSON.parse(x.responseText);
                if (data.m3u8) {
                  var proxyStream = (data.m3u8.indexOf(".m3u8") !== -1)
                    ? ("/m3u8?u=" + encodeURIComponent(data.m3u8) + "&ref=" + encodeURIComponent(embedUrl))
                    : data.m3u8;
                  eps[ep].link_m3u8 = proxyStream;
                  playStreamOnVideo(f, proxyStream, ep, eps);
                  return;
                }
              } catch (e) {}
            }
            switchMode(1);
          }
        };
        x.send();
      }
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
