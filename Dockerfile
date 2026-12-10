# syntax=docker/dockerfile:1
# Joomla 3.x UTD (https://github.com/joomlaworks/joomla-3.x), Version 3.19
# Läuft mit PHP 7.4 (Projekt-Baseline) bis 8.5. Standard hier: 7.4

ARG PHP_VERSION=7.4

############################
# Stage 1: Quellcode holen
############################
FROM alpine:3.22 AS source

ARG JOOMLA_VERSION=3.19
# Commit des Tags v3.19 – schützt vor nachträglich verschobenen Tags
ARG JOOMLA_COMMIT=9640228f92e84fb50620417c0e5bfa29cffe8db5

RUN apk add --no-cache git tar

# Gleiche Paketierung wie das offizielle Release-ZIP des Projekts
# (git archive ohne docs/, .github/, *.md, .gitignore)
RUN git clone --depth 1 --branch "v${JOOMLA_VERSION}" \
        https://github.com/joomlaworks/joomla-3.x.git /src \
 && test "$(git -C /src rev-parse HEAD)" = "${JOOMLA_COMMIT}" \
 && mkdir /joomla \
 && git -C /src archive --format=tar HEAD -- \
        ':(exclude)docs' ':(exclude).github' ':(exclude)*.md' ':(exclude).gitignore' \
    | tar -x -C /joomla \
 && cp /joomla/htaccess.txt /joomla/.htaccess

############################
# Stage 2: Laufzeit
############################
FROM php:${PHP_VERSION}-apache

ARG PHP_VERSION
ARG DEBIAN_FRONTEND=noninteractive

# Die php:7.4-Images basieren auf Debian 11 (bullseye), dessen Support
# im August 2026 ausgelaufen ist. Sobald deb.debian.org bullseye nicht mehr
# ausliefert, schlägt "apt-get update" fehl – dann auf archive.debian.org
# umstellen. Bei neueren Basis-Images (PHP 8.x) greift der Fallback nicht.
# gd-Optionen --with-freetype/--with-jpeg/--with-webp gelten ab PHP 7.4.
RUN set -eux; \
    if ! apt-get update; then \
      . /etc/os-release; \
      echo "apt-get update fehlgeschlagen – stelle ${VERSION_CODENAME} auf archive.debian.org um"; \
      rm -f /etc/apt/sources.list.d/debian.sources; \
      { \
        echo "deb http://archive.debian.org/debian ${VERSION_CODENAME} main"; \
        echo "deb http://archive.debian.org/debian ${VERSION_CODENAME}-updates main"; \
      } > /etc/apt/sources.list; \
      echo 'Acquire::Check-Valid-Until "false";' > /etc/apt/apt.conf.d/99archive; \
      apt-get update; \
    fi; \
    apt-get install -y --no-install-recommends \
        libpng-dev libjpeg62-turbo-dev libfreetype6-dev libwebp-dev \
        libzip-dev libicu-dev; \
    docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp; \
    docker-php-ext-install -j"$(nproc)" gd mysqli pdo_mysql zip intl opcache; \
    a2enmod rewrite headers expires remoteip; \
    rm -rf /var/lib/apt/lists/*

# Produktive PHP-Einstellungen
RUN mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini" \
 && { \
      echo 'memory_limit=256M'; \
      echo 'upload_max_filesize=64M'; \
      echo 'post_max_size=64M'; \
      echo 'max_execution_time=120'; \
      echo 'display_errors=Off'; \
      echo 'log_errors=On'; \
      echo 'expose_php=Off'; \
      echo 'opcache.enable=1'; \
      echo 'opcache.memory_consumption=128'; \
      echo 'opcache.interned_strings_buffer=16'; \
      echo 'opcache.max_accelerated_files=20000'; \
      echo 'opcache.revalidate_freq=2'; \
    } > "$PHP_INI_DIR/conf.d/joomla.ini"

# Hinter Reverse Proxy / Ingress: HTTPS und echte Client-IP erkennen
RUN { \
      echo 'SetEnvIf X-Forwarded-Proto "https" HTTPS=on'; \
      echo 'RemoteIPHeader X-Forwarded-For'; \
      echo 'RemoteIPTrustedProxy 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16'; \
      echo 'ServerTokens Prod'; \
      echo 'ServerSignature Off'; \
    } > /etc/apache2/conf-enabled/joomla.conf

COPY --from=source --chown=www-data:www-data /joomla /usr/src/joomla

COPY docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh
RUN chmod +x /usr/local/bin/docker-entrypoint.sh

LABEL org.opencontainers.image.title="Joomla 3.x UTD" \
      org.opencontainers.image.version="3.19" \
      org.opencontainers.image.description="Joomla 3.x UTD 3.19 auf PHP ${PHP_VERSION} (Apache)" \
      org.opencontainers.image.source="https://github.com/joomlaworks/joomla-3.x"

VOLUME /var/www/html
ENTRYPOINT ["docker-entrypoint.sh"]
CMD ["apache2-foreground"]
