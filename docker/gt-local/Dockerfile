# syntax=docker/dockerfile:1
# ============================================================================
# GT CS6440 local image: OpenEMR built from THIS checkout
# ============================================================================
# Derived from docker/release/Dockerfile (the upstream production image).
# The only intended difference: the upstream image `git clone`s
# github.com/openemr/openemr, while this one COPYs the local working tree.
# Support scripts (openemr.sh, auto_configure.php, php.ini, ...) are taken
# unchanged from docker/release/.
#
# Build context MUST be the repository root (manage.sh build does this):
#   docker build -f docker/gt-local/Dockerfile -t gt-openemr:local .
# Docker reads docker/gt-local/Dockerfile.dockerignore for this build.
# The upstream kcov coverage target is omitted; it is not needed locally.
# ============================================================================

ARG ALPINE_VERSION=3.24
FROM alpine:${ALPINE_VERSION} AS base

ARG PHP_VERSION=8.5
ENV PHP_VERSION=${PHP_VERSION}
ARG PHP_MIN_VERSION=8.5.12
ARG PHP_VERSION_ABBR=${PHP_VERSION//./}
ENV PHP_VERSION_ABBR=${PHP_VERSION_ABBR}

RUN apk --no-cache upgrade

RUN apk add --no-cache \
    apache2 apache2-proxy apache2-ssl apache2-utils bash certbot curl dcron \
    git imagemagick mariadb-client mariadb-connector-c ncurses openssl \
    openssl-dev perl rsync shadow su-exec tar

RUN apk add --no-cache \
    "php${PHP_VERSION_ABBR}>=${PHP_MIN_VERSION}" \
    php${PHP_VERSION_ABBR}-apache2 php${PHP_VERSION_ABBR}-bcmath \
    php${PHP_VERSION_ABBR}-calendar php${PHP_VERSION_ABBR}-ctype \
    php${PHP_VERSION_ABBR}-curl php${PHP_VERSION_ABBR}-dom \
    php${PHP_VERSION_ABBR}-fileinfo php${PHP_VERSION_ABBR}-fpm \
    php${PHP_VERSION_ABBR}-gd php${PHP_VERSION_ABBR}-iconv \
    php${PHP_VERSION_ABBR}-intl php${PHP_VERSION_ABBR}-ldap \
    php${PHP_VERSION_ABBR}-mbstring php${PHP_VERSION_ABBR}-mysqli \
    php${PHP_VERSION_ABBR}-openssl php${PHP_VERSION_ABBR}-pdo \
    php${PHP_VERSION_ABBR}-pdo_mysql php${PHP_VERSION_ABBR}-pecl-apcu \
    php${PHP_VERSION_ABBR}-pecl-imagick php${PHP_VERSION_ABBR}-phar \
    php${PHP_VERSION_ABBR}-pecl-redis php${PHP_VERSION_ABBR}-session \
    php${PHP_VERSION_ABBR}-simplexml php${PHP_VERSION_ABBR}-soap \
    php${PHP_VERSION_ABBR}-sockets php${PHP_VERSION_ABBR}-sodium \
    php${PHP_VERSION_ABBR}-tokenizer php${PHP_VERSION_ABBR}-xml \
    php${PHP_VERSION_ABBR}-xmlreader php${PHP_VERSION_ABBR}-xmlwriter \
    php${PHP_VERSION_ABBR}-xsl php${PHP_VERSION_ABBR}-zip \
    php${PHP_VERSION_ABBR}-zlib

RUN sed -i 's/^Listen 80$/Listen 0.0.0.0:80/' /etc/apache2/httpd.conf
ARG APACHE_UID=1000
RUN usermod -u "${APACHE_UID}" apache
RUN ln -sf /usr/bin/php${PHP_VERSION_ABBR} /usr/bin/php
RUN curl -sS https://getcomposer.org/installer | php -- --install-dir=/usr/bin --filename=composer

# ----------------------------------------------------------------------------
# Stage 1: source = this checkout (upstream: git clone from GitHub)
# ----------------------------------------------------------------------------
FROM base AS openemr-source
COPY . /openemr
# Belt and braces: never ship local secrets or build artefacts even if the
# ignore file is bypassed.
# Local difference from upstream: docker/ is not copied into the web root.
# Upstream serves it (including the dev TLS private keys in docker/library);
# nothing at runtime needs it, because the support scripts are COPYed below
# straight from the build context.
RUN rm -rf /openemr/.git /openemr/docker /openemr/node_modules /openemr/vendor

# ----------------------------------------------------------------------------
# Stage 2: Composer dependencies (same as upstream)
# ----------------------------------------------------------------------------
FROM base AS openemr-composer
COPY --from=openemr-source /openemr /openemr
WORKDIR /openemr
ENV COMPOSER_MAX_RETRIES=8
RUN --mount=type=cache,target=/root/.composer/cache <<EOF
set -e
attempt=1
until composer install --no-dev --optimize-autoloader; do
    if [ "${attempt}" -ge 5 ]; then
        echo "ERROR: composer install failed after ${attempt} attempts" >&2
        exit 1
    fi
    attempt=$((attempt + 1))
    sleep 15
done
composer dump-autoload --optimize --apcu
EOF

# ----------------------------------------------------------------------------
# Stage 3: frontend assets (same as upstream)
# ----------------------------------------------------------------------------
FROM base AS openemr-assets
COPY --from=openemr-source /openemr /openemr
WORKDIR /openemr
RUN apk add --no-cache build-base nodejs npm util-linux-misc
# Local difference from upstream: Docker Desktop VMs with ~4 GB RAM run out
# of memory when webpack's CSS minimizer starts one worker per CPU. Pinning
# this step to GT_BUILD_CPUS CPUs (taskset) shrinks the worker pool without
# changing the app's webpack config.
ARG GT_BUILD_CPUS=0-1
ENV NODE_OPTIONS=--max-old-space-size=1536
RUN --mount=type=cache,target=/root/.npm \
    npm install \
    && taskset -c "${GT_BUILD_CPUS}" npm run build \
    && rm -fr node_modules

# ----------------------------------------------------------------------------
# Stage 4: standard OpenEMR demo data (same file the flex/dev image uses for
# `openemr-cmd drid`), pinned by commit and verified by checksum.
# ----------------------------------------------------------------------------
FROM base AS demo-data
ARG DEMO_SQL_REPO_SHA=441d7b3db5b8033822e0e3da462e7553a2330477
ARG DEMO_SQL_SHA256=5d418c838446f3bdd4aa17d1276578106928a3ebcb27b40f4ab421694cc013d7
RUN curl -fsSL --retry 6 --retry-all-errors --retry-delay 10 -o /demo_5_0_0_5.sql \
    "https://raw.githubusercontent.com/openemr/openemr-devops/${DEMO_SQL_REPO_SHA}/docker/openemr/flex/utilities/demo_5_0_0_5.sql" \
    && echo "${DEMO_SQL_SHA256}  /demo_5_0_0_5.sql" | sha256sum -c -

# ----------------------------------------------------------------------------
# Stage 5: assemble the web root with upstream's permission scheme
# ----------------------------------------------------------------------------
# Local difference from upstream (size): upstream copies the app into the final
# image and then chmods/chowns it in a second layer, which stores every file
# twice (~1.3 GB). Doing it here and copying once keeps one copy. Dev-only
# paths that the project marks export-ignore in .gitattributes (tests, CI,
# tooling, generated EHI docs) are left out, as in a release archive.
FROM base AS assemble
COPY --from=openemr-source /openemr /openemr
COPY --from=openemr-composer /openemr/vendor /openemr/vendor
COPY --from=openemr-composer /openemr/composer.json /openemr/composer.lock /openemr/
COPY --from=openemr-composer /openemr/interface/modules/custom_modules /openemr/interface/modules/custom_modules
COPY --from=openemr-assets /openemr/public /openemr/public
RUN cd /openemr \
    && rm -rf tests ci tools .github .phpstan \
    && find Documentation/EHI_Export/docs -mindepth 1 ! -name openemr.openemr.xml -delete 2>/dev/null || true
RUN find /openemr -type d -exec chmod 500 {} + \
    && find /openemr -type f -exec chmod 400 {} + \
    && chmod 666 /openemr/sites/default/sqlconf.php \
    && chmod 700 /openemr/sites/default \
    && find /openemr/sites/default/documents -type d -exec chmod 700 {} + \
    && find /openemr/sites/default/documents -type f -exec chmod 600 {} +

# ----------------------------------------------------------------------------
# Stage 6: final image
# ----------------------------------------------------------------------------
FROM base AS production
COPY --from=assemble --chown=apache:apache /openemr /var/www/localhost/htdocs/openemr

RUN mkdir -p /etc/ssl/certs /etc/ssl/private \
    && sed -i 's/^ *CustomLog/#CustomLog/' /etc/apache2/httpd.conf \
    && sed -i 's/^ *ErrorLog/#ErrorLog/' /etc/apache2/httpd.conf \
    && sed -i 's/^ *CustomLog/#CustomLog/' /etc/apache2/conf.d/ssl.conf \
    && sed -i 's/^ *TransferLog/#TransferLog/' /etc/apache2/conf.d/ssl.conf

WORKDIR /var/www/localhost/htdocs/openemr
VOLUME [ "/etc/letsencrypt/", "/etc/ssl" ]
ENV APACHE_LOG_DIR=/var/log/apache2

COPY docker/release/php.ini /etc/php${PHP_VERSION_ABBR}/php.ini
COPY docker/release/openemr.conf /etc/apache2/conf.d/
COPY docker/release/openemr.sh docker/release/ssl.sh docker/release/xdebug.sh docker/release/auto_configure.php /var/www/localhost/htdocs/openemr/
COPY docker/release/utilities/unlock_admin.php docker/release/utilities/unlock_admin.sh /root/
RUN chmod 500 openemr.sh ssl.sh xdebug.sh /root/unlock_admin.sh \
    && chmod 000 auto_configure.php /root/unlock_admin.php

COPY docker/release/upgrade/docker-version docker/release/upgrade/fsupgrade-*.sh /root/
RUN chmod 500 /root/fsupgrade-*.sh

RUN mkdir -p /run/apache2
COPY docker/release/utilities/devtoolsLibrary.source /root/
COPY --from=demo-data /demo_5_0_0_5.sql /root/demo_5_0_0_5.sql

RUN mkdir /swarm-pieces \
    && rsync --owner --group --perms --delete --recursive --links /etc/ssl /swarm-pieces/ \
    && rsync --owner --group --perms --delete --recursive --links /var/www/localhost/htdocs/openemr/sites /swarm-pieces/

# Course start page (/gt-lab/, and / redirects there) and the login-page demo
# account dropdown. Apache adds demo-picker.js to the two login pages
# (gt-lab.conf); no OpenEMR file is changed.
COPY docker/gt-local/landing/gt-lab.conf /etc/apache2/conf.d/gt-lab.conf
COPY docker/gt-local/landing/index.html docker/gt-local/landing/demo-picker.js \
     docker/gt-local/landing/accounts-local.json docker/gt-local/landing/accounts-hosted.json \
     /var/www/localhost/gt-lab/
RUN cp /var/www/localhost/gt-lab/accounts-local.json /var/www/localhost/gt-lab/accounts-1.json

# Provenance: which checkout this image was built from.
ARG GT_GIT_SHA=unknown
ARG GT_GIT_DESCRIBE=unknown
ARG GT_BUILD_DATE=unknown
RUN printf 'git_sha=%s\ngit_describe=%s\nbuild_date=%s\nsource=local-checkout\n' \
      "${GT_GIT_SHA}" "${GT_GIT_DESCRIBE}" "${GT_BUILD_DATE}" > /etc/gt-build-info \
    && sed -i -e "s/@GT_GIT_SHA@/${GT_GIT_SHA}/" -e "s/@GT_GIT_DESCRIBE@/${GT_GIT_DESCRIBE}/" \
       /var/www/localhost/gt-lab/index.html \
    && chown -R apache:apache /var/www/localhost/gt-lab \
    && chmod 500 /var/www/localhost/gt-lab && chmod 400 /var/www/localhost/gt-lab/*
# Named as a course lab built on OpenEMR, not as OpenEMR itself (trademark).
LABEL org.opencontainers.image.title="CS6440 EHR Lab (based on OpenEMR)"
LABEL org.opencontainers.image.description="Georgia Tech CS6440 academic sandbox built from OpenEMR source. Not an official OpenEMR release; not affiliated with or endorsed by the OpenEMR project."
LABEL org.opencontainers.image.source="https://github.com/gt-health/openemr"
LABEL org.opencontainers.image.licenses="GPL-3.0-or-later"
LABEL org.opencontainers.image.revision="${GT_GIT_SHA}"
LABEL org.opencontainers.image.version="${GT_GIT_DESCRIBE}"
LABEL org.opencontainers.image.created="${GT_BUILD_DATE}"

CMD [ "./openemr.sh" ]
EXPOSE 80 443
