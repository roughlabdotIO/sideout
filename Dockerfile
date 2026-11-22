# Sensible Beach Volley — static site (HTML + ES modules) served by nginx.
# No build step: the files are copied as they are.
FROM nginxinc/nginx-unprivileged:1.27-alpine

COPY docker/nginx.conf /etc/nginx/conf.d/default.conf
COPY sensible-beach-volley.html shot-lab.html anim-lab.html /usr/share/nginx/html/
COPY js/ /usr/share/nginx/html/js/

# runs as the non-root "nginx" user, so it listens on 8080 (not 80)
EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --retries=3 \
  CMD wget -q -O /dev/null http://127.0.0.1:8080/healthz || exit 1
