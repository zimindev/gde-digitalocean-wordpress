# 📝 WordPress on DigitalOcean

How to run a WordPress (or WooCommerce) site on DigitalOcean in 2026: which option to choose,
the **1-Click WordPress Droplet** step by step, your own install with one script, domain + HTTPS,
backups, e-mail, updates and moving an existing site.

*Written December 2026. The 1-Click part follows DigitalOcean's own build scripts
([droplet-1-clicks/wordpress-24-04](https://github.com/digitalocean/droplet-1-clicks/tree/master/wordpress-24-04)).*

Related guides:
* 🌊 [gde-digitalocean-info](https://github.com/zimindev/gde-digitalocean-info) — all services and prices
* 💧 [gde-digitalocean-droplet](https://github.com/zimindev/gde-digitalocean-droplet) — Droplet basics, SSH, firewall
* 🧰 [gde-digitalocean-doctl](https://github.com/zimindev/gde-digitalocean-doctl) — doctl CLI

---

## 🤔 Which option?

| Option | You manage | Price from | Good for |
| --- | --- | --- | --- |
| **Droplet + WordPress 1-Click** | the server (updates, backups) | **$6 / mo** (1 GB) | most sites, blogs, small shops |
| **Droplet + own install** ([`install-wordpress.sh`](install-wordpress.sh)) | everything | $6 / mo | several sites, your own config |
| **Cloudways** (by DigitalOcean) | only WordPress | ~$14 / mo | no server work: managed updates, backups, staging |
| **App Platform** | — | — | ❌ not for WordPress: the container disk is wiped on every deploy (uploads, plugins) |

DigitalOcean itself offers only **Cloudways** and the **1-Click Droplet** for WordPress.

**Size:** 1-Click minimum is **1 GB RAM / 1 CPU / 25 GB** ($6). For production DigitalOcean recommends
**2+ GB RAM, 2+ CPUs, 50+ GB** — e.g. `s-2vcpu-2gb` ($18) or `s-1vcpu-2gb` ($12) for a normal site;
WooCommerce with many products — 4 GB.

---

## 🚀 Option 1: WordPress 1-Click Droplet

### What it installs

| Component | Version / note |
| --- | --- |
| Ubuntu | 24.04 LTS |
| WordPress | latest at build time + **WP-CLI** |
| PHP | 8.3 FPM |
| MySQL | 8.0 (local; or a Managed MySQL database) |
| Web server | **Caddy** — automatic HTTPS (Let's Encrypt) |
| Security | **ufw** (only 22, 80, 443 open), **fail2ban** + **WP-Fail2Ban** plugin, `xmlrpc.php` blocked, PHP in `uploads/` blocked |
| Mail | Postfix, local only (loopback) |

### 1️⃣ Create the Droplet

**Control panel:** **Create → Droplets** → **Choose an image** → **Marketplace** → search **WordPress** →
choose region, size (≥ 1 GB), **SSH key** → optionally **Add a Database** (Managed MySQL instead of local) →
**Create Droplet**.

Or the Marketplace page: [marketplace.digitalocean.com/apps/wordpress](https://marketplace.digitalocean.com/apps/wordpress) → **Create WordPress Droplet**.

**doctl:**

```bash
doctl 1-click list --type droplet | grep -i wordpress    # find the image slug
doctl compute droplet create wp-1 \
  --image <wordpress-slug> --size s-1vcpu-2gb --region fra1 \
  --ssh-keys <key-id> --enable-monitoring --enable-backups --wait
```

Until you finish the setup, `http://DROPLET_IP` shows a **"setup pending"** page.

### 2️⃣ First login = setup wizard

```bash
ssh root@DROPLET_IP
```

The wizard starts automatically (first login only) and asks for:

* **Email address**
* **Admin username**
* **Admin password** — at least **20 characters**, upper + lower case, a digit, a special character, no `\`
* **Site title**

Then it gets an HTTPS certificate **for the IP address** (Let's Encrypt short-lived certificate, renewed every ~6 days by Caddy)
and installs WP-Fail2Ban. Takes 2–3 minutes.

Done: `https://DROPLET_IP` — the site, `https://DROPLET_IP/wp-admin` — the admin.

### 3️⃣ Connect your domain

1. DNS at your provider (or **Networking → Domains** at DigitalOcean):

   | Type | Name | Value |
   | --- | --- | --- |
   | A | `@` | Droplet IP |
   | A | `www` | Droplet IP |

2. Wait until `ping example.com` shows the Droplet IP, then on the server:

   ```bash
   /root/wp_setup_domain.sh
   ```

   It asks for the domain and an e-mail, rewrites `/etc/caddy/Caddyfile` for that domain with a normal Let's Encrypt
   certificate, and changes WordPress **home** and **siteurl** to `https://your-domain`.

3. **www too?** The script configures one name. Add `www` to the site line in `/etc/caddy/Caddyfile`:

   ```
   https://example.com, https://www.example.com {
   ```

   and in the `http://` line, then `systemctl reload caddy`.

> **Cloudflare:** keep the records **DNS only** (grey cloud) until the certificate is issued.
> If you then turn the proxy on, set SSL/TLS mode to **Full (strict)** — "Flexible" causes a redirect loop.

### 📂 Where things are

| What | Path |
| --- | --- |
| WordPress files | `/var/www/html` |
| Config | `/var/www/html/wp-config.php` |
| Local MySQL passwords | `/root/.digitalocean_password` |
| Caddy config | `/etc/caddy/Caddyfile` |
| Certificates | `/var/lib/caddy/.local/share/caddy/certificates/` |
| Domain script | `/root/wp_setup_domain.sh` |
| PHP log | `/var/log/php8.3-fpm.log` |
| Caddy log | `journalctl -u caddy -f` |

### Managed Database instead of local MySQL

If you ticked **Add a Database**, the wizard writes the Managed MySQL credentials into `wp-config.php`
(SSL on) and **turns off local MySQL**. Afterwards add the Droplet to the database's
**Settings → Trusted Sources** — it is not added automatically. Costs ~$15 / mo extra, but gives
automatic DB backups and failover.

---

## 🛠️ Option 2: Your own install with one script

Clean **Ubuntu 24.04** Droplet, domain already pointing to it, then as root:

```bash
curl -fsSLO https://raw.githubusercontent.com/zimindev/gde-digitalocean-wordpress/main/install-wordpress.sh
less install-wordpress.sh                         # read before running
bash install-wordpress.sh example.com you@example.com
# with www:  WWW=1 bash install-wordpress.sh example.com you@example.com
```

[`install-wordpress.sh`](install-wordpress.sh) installs the same stack as the 1-Click (Caddy, PHP 8.3 FPM, MySQL 8.0, WP-CLI,
ufw, fail2ban) plus a 1 GB swap, auto security updates, upload limit 64 MB, `DISALLOW_FILE_EDIT`.
WordPress goes to `/var/www/<domain>`, the DB password to `/root/.wordpress-db`.
Then open `https://example.com` and finish the usual WordPress installer.

Several sites on one Droplet: create another DB + folder and add one more site block to `/etc/caddy/Caddyfile`.

---

## 🧰 WP-CLI cheat sheet

On the 1-Click Droplet (as root):

```bash
alias wp='wp --allow-root --path=/var/www/html'

wp core version
wp core update && wp core update-db
wp plugin list
wp plugin update --all
wp theme update --all
wp user create editor1 editor@example.com --role=editor
wp user update admin --user_pass='New-Long-Password-2026!'
wp search-replace 'http://old.example.com' 'https://example.com' --skip-columns=guid
wp cache flush
wp db export /root/backup-$(date +%F).sql
```

On your own install run as the web user: `sudo -u www-data wp --path=/var/www/example.com …`.

---

## ✉️ E-mail

WordPress sends mail (password resets, WooCommerce orders) through PHP `mail()` — on a Droplet that
mostly does **not** arrive: Postfix is local-only, and DigitalOcean restricts outgoing SMTP on Droplets.

Use an SMTP plugin (e.g. **WP Mail SMTP**, **FluentSMTP**) with a mail service that works over HTTPS API
or port 587/2525: Brevo, Mailgun, SendGrid, Amazon SES, Postmark, or your domain's mailbox (Google Workspace, Zoho).
Add the provider's **SPF / DKIM** records to DNS.

---

## 💾 Backups

Use at least two of these:

| How | What | Cost |
| --- | --- | --- |
| **Droplet Backups** (Droplet → **Backups** → enable) | whole server, weekly or daily | +20% / +30% of Droplet price |
| **Snapshot** before big changes (Droplet → **Snapshots**) | whole server, manual | $0.06 / GB |
| **Plugin** (UpdraftPlus, BackWPup…) → **Spaces** / Google Drive | files + DB, scheduled | plugin + storage |
| **Cron + WP-CLI** | DB dump every night | free |

```bash
# /etc/cron.d/wp-db-backup — nightly DB dump, keep 14 days
30 3 * * * root wp --allow-root --path=/var/www/html db export /root/db-$(date +\%F).sql && find /root -name 'db-*.sql' -mtime +14 -delete
```

Test a restore once — a backup you never restored is a guess.

---

## 🔄 Updates and security

```bash
apt update && apt -y upgrade              # server (monthly at least; reboot if a new kernel)
wp core update && wp plugin update --all  # WordPress
```

* WordPress installs minor/security core updates by itself; plugins — turn on **auto-updates** in **Plugins**.
* Use a **long admin password** + a 2FA plugin; don't use `admin` as the username.
* Delete unused plugins and themes.
* Keep **ufw** and **fail2ban** on (`fail2ban-client status`).
* Cloud Firewall in front (see [gde-digitalocean-droplet](https://github.com/zimindev/gde-digitalocean-droplet)): SSH only from your IP.
* For SSH, create a sudo user and disable root login once everything works.

---

## ⚡ Speed

* **1 GB Droplet:** add swap (the 1-Click has none):
  `fallocate -l 1G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile && echo '/swapfile none swap sw 0 0' >> /etc/fstab`
* Page cache plugin: **WP Super Cache** or **Cache Enabler** (LiteSpeed Cache needs a LiteSpeed server for page caching — not useful on Caddy).
* Images: WebP/AVIF + lazy loading; big media → **Spaces + CDN**.
* Many products / visitors → bigger Droplet (**Resize**) or a Managed MySQL + **Valkey** object cache.
* Watch **Monitoring** graphs: constant CPU > 80% or RAM full = time to resize.

---

## 🚚 Move an existing site to the Droplet

On the old host:

```bash
wp db export site.sql
tar czf wp-content.tar.gz wp-content
```

(No SSH there? Use a migration plugin — All-in-One WP Migration, Duplicator, Migrate Guru.)

On the new Droplet (1-Click, after the wizard):

```bash
cd /var/www/html
scp user@old-host:/path/site.sql user@old-host:/path/wp-content.tar.gz /root/
wp --allow-root db import /root/site.sql
rm -rf wp-content && tar xzf /root/wp-content.tar.gz && chown -R www-data:www-data wp-content
# table prefix not "wp_"? set $table_prefix in wp-config.php to the old one
wp --allow-root search-replace 'https://example.com' 'https://DROPLET_IP' --skip-columns=guid   # to test on the IP
```

Check the site on the IP, then switch DNS, run `/root/wp_setup_domain.sh`, and
`wp search-replace 'https://DROPLET_IP' 'https://example.com' --skip-columns=guid`.

---

## 💰 Monthly cost examples

| Setup | Cost |
| --- | --- |
| Blog: 1 GB Droplet | $6 |
| Business site: 2 GB Droplet + weekly backups | $12 + $2.40 = **$14.40** |
| Shop: 4 GB / 2 CPU Droplet + daily backups | $24 + $7.20 = **$31.20** |
| Shop + Managed MySQL | + ~$15 |
| Cloudways (managed) | from ~$14 |

---

## 📚 More info

* 1-Click page: [marketplace.digitalocean.com/apps/wordpress](https://marketplace.digitalocean.com/apps/wordpress)
* 1-Click source: [github.com/digitalocean/droplet-1-clicks/tree/master/wordpress-24-04](https://github.com/digitalocean/droplet-1-clicks/tree/master/wordpress-24-04)
* DigitalOcean WordPress hosting: [digitalocean.com/solutions/wordpress-hosting](https://www.digitalocean.com/solutions/wordpress-hosting)
* WP-CLI: [wp-cli.org](https://wp-cli.org/)
* Caddy: [caddyserver.com/docs](https://caddyserver.com/docs/)
