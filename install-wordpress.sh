#!/usr/bin/env bash
# WordPress on a clean Ubuntu 24.04 Droplet — same stack as the DigitalOcean 1-Click:
# Caddy (auto HTTPS) + PHP 8.3 FPM + MySQL 8.0 + WP-CLI + ufw + fail2ban + 1 GB swap.
#
# Point your domain's A record(s) to the Droplet FIRST, then as root:
#   bash install-wordpress.sh example.com admin@example.com
# Add www too:  WWW=1 bash install-wordpress.sh example.com admin@example.com
set -euo pipefail

DOMAIN=${1:?usage: install-wordpress.sh <domain> <email>}
EMAIL=${2:?usage: install-wordpress.sh <domain> <email>}
WEBROOT=/var/www/$DOMAIN
DB_NAME=wordpress
DB_USER=wordpress
DB_PASS=$(openssl rand -hex 24)
# Re-run safe: keep the password from the first run
[ -f /root/.wordpress-db ] && . /root/.wordpress-db
export DEBIAN_FRONTEND=noninteractive

[ "$(id -u)" -eq 0 ] || { echo "Run as root"; exit 1; }

echo "== Packages"
apt-get update -y
apt-get upgrade -y
apt-get install -y curl gnupg debian-keyring debian-archive-keyring apt-transport-https \
    mysql-server php8.3-fpm php8.3-mysql php8.3-curl php8.3-gd php8.3-intl php8.3-mbstring \
    php8.3-xml php8.3-zip php8.3-imagick php8.3-bcmath php8.3-opcache \
    ufw fail2ban unattended-upgrades unzip

# Caddy from its official repository
if ! command -v caddy >/dev/null; then
    curl -1sLf https://dl.cloudsmith.io/public/caddy/stable/gpg.key \
        | gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
    echo "deb [signed-by=/usr/share/keyrings/caddy-stable-archive-keyring.gpg] https://dl.cloudsmith.io/public/caddy/stable/deb/debian any-version main" \
        > /etc/apt/sources.list.d/caddy-stable.list
    apt-get update -y
    apt-get install -y caddy
fi

# WP-CLI
if ! command -v wp >/dev/null; then
    curl -sSLo /usr/local/bin/wp https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar
    chmod +x /usr/local/bin/wp
fi

echo "== Swap (1 GB)"
if ! swapon --show | grep -q /swapfile; then
    fallocate -l 1G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

echo "== Firewall"
ufw allow OpenSSH
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

echo "== PHP"
cat > /etc/php/8.3/fpm/conf.d/99-wordpress.ini <<'EOF'
upload_max_filesize = 64M
post_max_size = 64M
memory_limit = 256M
max_execution_time = 120
EOF
systemctl restart php8.3-fpm

echo "== Database"
mysql <<EOF
CREATE DATABASE IF NOT EXISTS $DB_NAME CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '$DB_USER'@'localhost' IDENTIFIED BY '$DB_PASS';
ALTER USER '$DB_USER'@'localhost' IDENTIFIED BY '$DB_PASS';
GRANT ALL PRIVILEGES ON $DB_NAME.* TO '$DB_USER'@'localhost';
FLUSH PRIVILEGES;
EOF
# Small Droplets: save ~200 MB RAM
if [ "$(free -m | awk '/^Mem:/{print $2}')" -lt 2000 ]; then
    printf '[mysqld]\nperformance_schema=off\n' > /etc/mysql/mysql.conf.d/performance.cnf
    systemctl restart mysql
fi

echo "== WordPress"
mkdir -p "$WEBROOT"
chown www-data:www-data "$WEBROOT"
if [ ! -f "$WEBROOT/wp-config.php" ]; then
    sudo -u www-data wp core download --path="$WEBROOT"
    sudo -u www-data wp config create --path="$WEBROOT" \
        --dbname="$DB_NAME" --dbuser="$DB_USER" --dbpass="$DB_PASS" --dbhost=localhost
    sudo -u www-data wp config set DISALLOW_FILE_EDIT true --raw --path="$WEBROOT"
fi

echo "== Caddy"
HOSTS="$DOMAIN"
[ "${WWW:-0}" = 1 ] && HOSTS="$DOMAIN, www.$DOMAIN"
cat > /etc/caddy/Caddyfile <<EOF
{
    email $EMAIL
}

$HOSTS {
    root * $WEBROOT
    encode zstd gzip
    php_fastcgi unix//run/php/php8.3-fpm.sock
    file_server

    @blocked {
        path /xmlrpc.php */.git/* */wp-config.php */.env
    }
    respond @blocked 403

    # no PHP from uploads (webshells)
    @upload_php path_regexp (?i)/wp-content/uploads/.*\.(php|phtml|phar)$
    respond @upload_php 403

    @static path *.css *.js *.jpg *.jpeg *.png *.gif *.webp *.avif *.svg *.woff2 *.ico
    header @static Cache-Control "public, max-age=2592000"
}
EOF
caddy validate --config /etc/caddy/Caddyfile --adapter caddyfile
systemctl enable caddy
systemctl reload caddy || systemctl restart caddy

echo "== fail2ban + auto security updates"
systemctl enable --now fail2ban
dpkg-reconfigure -f noninteractive unattended-upgrades

# Keep the DB password for root only
cat > /root/.wordpress-db <<EOF
DB_NAME=$DB_NAME
DB_USER=$DB_USER
DB_PASS=$DB_PASS
EOF
chmod 600 /root/.wordpress-db

echo
echo "Done. Open https://$DOMAIN and finish the WordPress install (site title, admin user)."
echo "Files: $WEBROOT · DB password: /root/.wordpress-db · Caddy: /etc/caddy/Caddyfile"
