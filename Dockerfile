# Build the isolated EURO customer PWA. Android builds and configuration are untouched.
FROM ubuntu:24.04 AS build

ARG FIREBASE_WEB_API_KEY
ARG FIREBASE_WEB_APP_ID
ARG FIREBASE_WEB_AUTH_DOMAIN
ARG FIREBASE_WEB_MESSAGING_SENDER_ID
ARG FIREBASE_WEB_PROJECT_ID
ARG FIREBASE_WEB_STORAGE_BUCKET
ARG FIREBASE_WEB_VAPID_KEY

ENV DEBIAN_FRONTEND=noninteractive
ENV EURO_PWA_BASE_PATH=/
ENV FIREBASE_WEB_API_KEY=${FIREBASE_WEB_API_KEY} FIREBASE_WEB_APP_ID=${FIREBASE_WEB_APP_ID} FIREBASE_WEB_AUTH_DOMAIN=${FIREBASE_WEB_AUTH_DOMAIN} FIREBASE_WEB_MESSAGING_SENDER_ID=${FIREBASE_WEB_MESSAGING_SENDER_ID} FIREBASE_WEB_PROJECT_ID=${FIREBASE_WEB_PROJECT_ID} FIREBASE_WEB_STORAGE_BUCKET=${FIREBASE_WEB_STORAGE_BUCKET}
ENV TAR_OPTIONS=--no-same-owner

RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates curl git unzip xz-utils zip libglu1-mesa python3 python3-pip \
    && rm -rf /var/lib/apt/lists/*

RUN git clone --depth 1 --branch stable https://github.com/flutter/flutter.git /opt/flutter
ENV PATH="/opt/flutter/bin:/opt/flutter/bin/cache/dart-sdk/bin:${PATH}"
RUN flutter --version

WORKDIR /workspace
COPY . .
RUN python3 -m pip install --break-system-packages Pillow \
    && flutter create --platforms=web --project-name euro_cars /tmp/euro_web_scaffold \
    && mkdir -p web \
    && cp -a /tmp/euro_web_scaffold/web/. web/ \
    && python3 tool/prepare_web.py \
    && echo '--- PWA generated viewport ---' \
    && grep -in 'name="viewport"' web/index.html \
    && test "$(grep -ic 'name="viewport"' web/index.html)" -eq 1 \
    && grep -iq 'width=device-width' web/index.html \
    && flutter pub get \
    && flutter build web --release --no-pub --base-href / \
      --dart-define=FIREBASE_WEB_API_KEY="${FIREBASE_WEB_API_KEY}" \
      --dart-define=FIREBASE_WEB_APP_ID="${FIREBASE_WEB_APP_ID}" \
      --dart-define=FIREBASE_WEB_AUTH_DOMAIN="${FIREBASE_WEB_AUTH_DOMAIN}" \
      --dart-define=FIREBASE_WEB_MESSAGING_SENDER_ID="${FIREBASE_WEB_MESSAGING_SENDER_ID}" \
      --dart-define=FIREBASE_WEB_PROJECT_ID="${FIREBASE_WEB_PROJECT_ID}" \
      --dart-define=FIREBASE_WEB_STORAGE_BUCKET="${FIREBASE_WEB_STORAGE_BUCKET}" \
      --dart-define=FIREBASE_WEB_VAPID_KEY="${FIREBASE_WEB_VAPID_KEY}" \
    && python3 -c 'from html.parser import HTMLParser; from pathlib import Path; P=type("P",(HTMLParser,),{"tags":[],"handle_starttag":lambda s,t,a: s.tags.append(dict(a)) if t=="meta" and dict(a).get("name","").lower()=="viewport" else None}); p=P(); p.feed(Path("build/web/index.html").read_text()); print("Final built viewport:", p.tags); assert len(p.tags)==1 and "width=device-width" in p.tags[0].get("content",""), "Final Flutter HTML must contain exactly one active device-width viewport"'

FROM nginx:1.27-alpine
COPY deploy/render/nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=build /workspace/build/web /usr/share/nginx/html
EXPOSE 10000
CMD ["nginx", "-g", "daemon off;"]
