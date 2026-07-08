# syntax=docker/dockerfile:1
###############################################################################
# Production image — musicianShip (Stony Brook MUS505 ear-training app)
#
# Tech stack : fully static client-side app — index.html + JS (js/88keys.js,
#              Listeners.js, progression.js, resize.js, script.js) + CSS, with
#              audio in samples/ (mp3/ogg/webm) and exercise data in data/*.json.
#              Third-party libs (jQuery, Howler.js, Google Fonts) load from
#              public CDNs. No database, no auth, no secrets.
#              The repo's only PHP file, zip.php, is a CLI-only build helper and
#              is NOT shipped in this image (.dockerignore).
# Web server : Apache (php:8.3-apache) — consistent with the rest of the fleet;
#              serves the static assets (no .htaccess/rewrites needed).
#
# Authentication: NONE. Public static tool; no login/SSO, no secrets, no DB
#   (see .env.production.example). If access ever needs gating, do it at the
#   ingress / reverse proxy (Ansible-managed), not in this image.
#
# Runs non-root (www-data) on unprivileged port 8080.
###############################################################################
FROM php:8.3-apache

# --- Apache modules (headers for parity; no .htaccess/rewrites in this app) ---
RUN set -eux; \
    a2enmod headers

# --- Run as a non-root user on an unprivileged port (8080) ---
RUN set -eux; \
    sed -ri 's/^Listen 80$/Listen 8080/' /etc/apache2/ports.conf; \
    sed -ri 's/:80>/:8080>/' /etc/apache2/sites-available/000-default.conf

# --- Security hardening (suppress server tokens/signature, TRACE, ETag) ---
RUN set -eux; \
    { \
      echo 'ServerTokens Prod'; \
      echo 'ServerSignature Off'; \
      echo 'TraceEnable Off'; \
      echo 'FileETag None'; \
    } > /etc/apache2/conf-available/zzz-hardening.conf; \
    a2enconf zzz-hardening

# --- Docroot policy: no dir listing, parse .htaccess if any, log to
#     stdout/stderr for container log capture ---
RUN set -eux; \
    { \
      echo '<Directory /var/www/html>'; \
      echo '    Options -Indexes +FollowSymLinks'; \
      echo '    AllowOverride All'; \
      echo '    Require all granted'; \
      echo '</Directory>'; \
      echo 'ErrorLog /dev/stderr'; \
      echo 'CustomLog /dev/stdout combined'; \
    } > /etc/apache2/conf-available/zzz-docroot.conf; \
    a2enconf zzz-docroot

# --- Application code. .dockerignore excludes .ddev/, .git/, .env*, Dockerfile,
#     the CLI-only zip.php build helper, dev extras (EXTRA/, howlerEXAMPLE.js,
#     gitScript, test_results.JSON), docs and OS junk. ---
COPY --chown=www-data:www-data . /var/www/html/

# --- Permissions: read-only static tree owned by www-data ---
RUN set -eux; \
    find /var/www/html -type d -exec chmod 0755 {} +; \
    find /var/www/html -type f -exec chmod 0644 {} +; \
    chown -R www-data:www-data /var/run/apache2 /var/log/apache2 /var/lock; \
    chmod -R g=u /var/run/apache2 /var/log/apache2 /var/lock

USER www-data
EXPOSE 8080

# php:apache base CMD = apache2-foreground
