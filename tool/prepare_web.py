#!/usr/bin/env python3
"""Apply EURO branding, iPhone home-screen metadata, and the install landing screen."""

from __future__ import annotations

import json
import os
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
WEB = ROOT / "web"
SOURCE_ICON = ROOT / "branding" / "icon_1024.png"
MANIFEST = WEB / "manifest.json"
INDEX = WEB / "index.html"


def main() -> None:
    if not SOURCE_ICON.is_file() or not MANIFEST.is_file() or not INDEX.is_file():
        raise SystemExit("prepare_web.py: generated web project or EURO master icon is missing")

    base_path = os.environ.get("EURO_PWA_BASE_PATH", "/app/").strip()
    if not base_path.startswith("/"):
        base_path = "/" + base_path
    if not base_path.endswith("/"):
        base_path += "/"

    manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))
    manifest.update(
        {
            "name": "Euro Parts",
            "short_name": "Euro Parts",
            "start_url": base_path,
            "scope": base_path,
            "display": "standalone",
            "background_color": "#06080E",
            "theme_color": "#06080E",
            "description": "Euro Parts - قطع غيار السيارات",
            "orientation": "portrait-primary",
            "prefer_related_applications": False,
        }
    )
    manifest["icons"] = [
        {"src": "icons/Icon-192.png", "sizes": "192x192", "type": "image/png"},
        {"src": "icons/Icon-512.png", "sizes": "512x512", "type": "image/png"},
    ]
    MANIFEST.write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    firebase_config = {
        "apiKey": os.environ.get("FIREBASE_WEB_API_KEY", "").strip(),
        "authDomain": os.environ.get("FIREBASE_WEB_AUTH_DOMAIN", "").strip(),
        "projectId": os.environ.get("FIREBASE_WEB_PROJECT_ID", "").strip(),
        "storageBucket": os.environ.get("FIREBASE_WEB_STORAGE_BUCKET", "").strip(),
        "messagingSenderId": os.environ.get("FIREBASE_WEB_MESSAGING_SENDER_ID", "").strip(),
        "appId": os.environ.get("FIREBASE_WEB_APP_ID", "").strip(),
    }
    if all(firebase_config.values()):
        service_worker = """importScripts("https://www.gstatic.com/firebasejs/12.6.0/firebase-app-compat.js");
importScripts("https://www.gstatic.com/firebasejs/12.6.0/firebase-messaging-compat.js");
firebase.initializeApp(CONFIG_PLACEHOLDER);
const messaging = firebase.messaging();
messaging.onBackgroundMessage((payload) => {
  // Notification payloads are displayed by FCM automatically; only display data-only pushes here.
  if (payload.notification) return;
  const data = payload.data || {};
  const title = data.title || "Euro Parts";
  const body = data.body || "";
  if (!body) return;
  self.registration.showNotification(title, {
    body,
    icon: "/icons/Icon-192.png",
    badge: "/icons/Icon-192.png",
    data: { url: "/" }
  });
});
self.addEventListener("notificationclick", (event) => {
  event.notification.close();
  const target = new URL((event.notification.data && event.notification.data.url) || "/", self.location.origin).href;
  event.waitUntil(self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((windows) => {
    for (const client of windows) {
      if ("focus" in client) {
        client.navigate(target);
        return client.focus();
      }
    }
    return self.clients.openWindow(target);
  }));
});
""".replace("CONFIG_PLACEHOLDER", json.dumps(firebase_config, ensure_ascii=False))
        (WEB / "firebase-messaging-sw.js").write_text(service_worker, encoding="utf-8")
    else:
        print("Firebase web config incomplete; background push worker was not generated.")

    with Image.open(SOURCE_ICON) as source:
        image = source.convert("RGBA")
        for size, name in ((192, "Icon-192.png"), (512, "Icon-512.png")):
            target = WEB / "icons" / name
            target.parent.mkdir(parents=True, exist_ok=True)
            image.resize((size, size), Image.Resampling.LANCZOS).save(target, format="PNG")
        image.resize((180, 180), Image.Resampling.LANCZOS).save(WEB / "apple-touch-icon.png", format="PNG")
        image.resize((64, 64), Image.Resampling.LANCZOS).save(WEB / "favicon.png", format="PNG")

    html = INDEX.read_text(encoding="utf-8")
    html = html.replace('content="A new Flutter project."', 'content="Euro Parts - قطع غيار السيارات"')
    html = html.replace('content="euro_cars"', 'content="Euro Parts"')
    html = html.replace("<title>euro_cars</title>", "<title>Euro Parts</title>")
    html = html.replace('href="icons/Icon-192.png"', 'href="apple-touch-icon.png"')
    # Ignore Flutter's commented viewport example and inject one active viewport tag.
    import re
    html = re.sub(
        r"<!--\s*<meta\s+name=[\"']viewport[\"'][^>]*>\s*-->",
        "",
        html,
        flags=re.IGNORECASE,
    )
    viewport_tag = '<meta name="viewport" content="width=device-width, initial-scale=1.0, viewport-fit=cover">'
    viewport_pattern = r"""<meta\s+name=["']viewport["'][^>]*>"""
    html = re.sub(viewport_pattern, "", html, flags=re.IGNORECASE)
    html = html.replace('<meta charset="UTF-8">', '<meta charset="UTF-8">\n  ' + viewport_tag)
    if 'name="theme-color"' not in html:
        html = html.replace('<meta charset="UTF-8">', '<meta charset="UTF-8">\n  <meta name="theme-color" content="#06080E">')
    html = html.replace('name="apple-mobile-web-app-status-bar-style" content="black"', 'name="apple-mobile-web-app-status-bar-style" content="black-translucent"')

    install_screen = """
  <style>
    #euro-install-screen {
      position: fixed; inset: 0; z-index: 99999; display: none; overflow-x: hidden; overflow-y: auto;
      width: 100%; min-height: 100vh; min-height: 100dvh;
      box-sizing: border-box;
      padding: max(24px, env(safe-area-inset-top)) clamp(14px, 5vw, 24px) max(24px, env(safe-area-inset-bottom));
      background: radial-gradient(ellipse at 50% 0%, #122B4A 0%, #06080E 58%);
      color: #f5f8f7; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", sans-serif;
      direction: rtl; text-align: right;
    }
    #euro-install-screen .wrap { width: 100%; max-width: 430px; margin: 0 auto; box-sizing: border-box; }
    @media (max-width: 360px) {
      #euro-install-screen .brand { gap: 10px; margin-bottom: 30px; }
      #euro-install-screen .brand img { width: 50px; height: 50px; }
      #euro-install-screen h1 { font-size: 23px; }
      #euro-install-screen .step { gap: 10px; }
      #euro-install-screen .step p { font-size: 12px; }
    }
    #euro-install-screen .brand { display: flex; align-items: center; gap: 13px; margin: 8px 0 42px; }
    #euro-install-screen .brand img { width: 58px; height: 58px; border-radius: 15px; }
    #euro-install-screen .brand strong { display: block; font-size: 19px; letter-spacing: .3px; }
    #euro-install-screen .brand span { color: #AFC7E4; font-size: 12px; }
    #euro-install-screen h1 { font-size: 27px; line-height: 1.45; margin: 0 0 10px; }
    #euro-install-screen .intro { color: #b6c6c3; line-height: 1.9; margin: 0 0 27px; font-size: 14px; }
    #euro-install-screen .step { display: flex; gap: 14px; align-items: flex-start; padding: 16px 0; border-top: 1px solid #1B2A40; }
    #euro-install-screen .num { flex: 0 0 30px; height: 30px; display: grid; place-items: center; border-radius: 9px; background: #122B4A; color: #68B5FF; font-weight: 700; }
    #euro-install-screen .step strong { display: block; margin: 1px 0 5px; font-size: 15px; }
    #euro-install-screen .step p { margin: 0; color: #AFC7E4; font-size: 13px; line-height: 1.8; }
    #euro-install-screen .share-symbol { display: inline-flex; vertical-align: middle; align-items: center; justify-content: center; width: 24px; height: 24px; margin: 0 3px; border: 1px solid #55708F; border-radius: 6px; color: #EAF3FF; font-size: 17px; }
    #euro-install-screen .foot { margin-top: 24px; padding: 14px 16px; border: 1px solid #24456B; border-radius: 13px; color: #AFC7E4; background: #0B1424; font-size: 12px; line-height: 1.8; }
  </style>
  <section id="euro-install-screen" aria-label="تعليمات تثبيت Euro Parts">
    <div class="wrap">
      <div class="brand">
        <img src="apple-touch-icon.png" alt="Euro Parts">
        <div><strong>EURO PARTS</strong><span>قطع غيار السيارات</span></div>
      </div>
      <h1>خلّي EURO على شاشتك الرئيسية</h1>
      <p class="intro">ثبّت التطبيق مرة واحدة لتفتحه لاحقاً مباشرةً من أيقونته، بتجربة مستقلة تشبه التطبيقات.</p>
      <div class="step"><span class="num">1</span><div><strong>اضغط على زر المشاركة</strong><p>من أسفل شاشة Safari، اضغط على رمز المشاركة <span class="share-symbol">↑</span>.</p></div></div>
      <div class="step"><span class="num">2</span><div><strong>اختر «إضافة إلى الشاشة الرئيسية»</strong><p>قد تحتاج إلى النزول قليلاً ضمن قائمة المشاركة حتى يظهر الخيار.</p></div></div>
      <div class="step"><span class="num">3</span><div><strong>اضغط «إضافة»</strong><p>ستظهر أيقونة Euro Parts على شاشة iPhone الرئيسية.</p></div></div>
      <div class="foot">بعد الإضافة، ارجع إلى الشاشة الرئيسية وافتح Euro Parts من الأيقونة الجديدة. لا تحتاج إلى تكرار هذه الخطوات.</div>
    </div>
  </section>
  <script>
    (function () {
      var isIOS = /iPhone|iPad|iPod/.test(navigator.userAgent) ||
        (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
      var isStandalone = window.navigator.standalone === true ||
        window.matchMedia("(display-mode: standalone)").matches;
      var installScreen = document.getElementById("euro-install-screen");
      var bootFlutter = function () {
        var script = document.createElement("script");
        script.src = "flutter_bootstrap.js";
        script.async = true;
        document.body.appendChild(script);
      };
      if (isIOS && !isStandalone) {
        installScreen.style.display = "block";
      } else {
        bootFlutter();
      }
    })();
  </script>
"""

    bootstrap = '<script src="flutter_bootstrap.js" async></script>'
    if bootstrap not in html:
        raise SystemExit("prepare_web.py: expected Flutter bootstrap script was not found")
    html = html.replace(bootstrap, install_screen)
    INDEX.write_text(html, encoding="utf-8")


if __name__ == "__main__":
    main()
