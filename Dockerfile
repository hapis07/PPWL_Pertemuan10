# Tahap 1: Build frontend Laravel menggunakan Vite
FROM node:22-alpine AS frontend

WORKDIR /app

COPY package.json package-lock.json ./
RUN npm ci

COPY . .
RUN npm run build


# Tahap 2: Image dasar PHP dan FrankenPHP
FROM dunglas/frankenphp:1-php8.4-bookworm AS base

RUN cp "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini" \
    && install-php-extensions intl zip pdo_pgsql pdo_mysql

WORKDIR /app


# Tahap 3: Instalasi dependency Composer
FROM base AS dependencies

COPY --from=composer:2 /usr/bin/composer /usr/bin/composer

COPY composer.json composer.lock ./

RUN composer install --no-dev --no-interaction --no-progress \
    --no-scripts --optimize-autoloader --prefer-dist

COPY . .

RUN rm -f bootstrap/cache/*.php \
    && mkdir -p storage/framework/cache/data \
    storage/framework/sessions \
    storage/framework/views \
    storage/logs \
    bootstrap/cache \
    && composer dump-autoload --no-dev --classmap-authoritative

# Tahap 4: Image aplikasi untuk Vercel
FROM base AS runtime

COPY --from=dependencies --chown=www-data:www-data /app /app

# Memasukkan hasil build Vite ke folder public/build
COPY --from=frontend --chown=www-data:www-data /app/public/build /app/public/build

COPY --chown=www-data:www-data Caddyfile /etc/frankenphp/Caddyfile

RUN setcap CAP_NET_BIND_SERVICE=+eip /usr/local/bin/frankenphp \
    && chown -R www-data:www-data /config/caddy /data/caddy

ENV PORT=80 APP_ENV=production APP_DEBUG=false LOG_CHANNEL=stderr

USER www-data

CMD ["sh", "-c", "php artisan migrate --force && exec frankenphp run --config /etc/frankenphp/Caddyfile"]
