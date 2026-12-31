# Traefik Load Balancer

This project provides a Traefik reverse proxy setup using Docker Compose, with automatic HTTPS certificate issuance and renewal via Let's Encrypt and a BasicAuth-protected dashboard.

---

## Prerequisites

Before you begin, ensure you have the following installed:

* **Docker**: [Get Docker](https://docs.docker.com/get-docker/)
* **Docker Compose**: Included as the `docker compose` plugin with modern Docker installations ([install guide](https://docs.docker.com/compose/install/))
* **Password hashing tool (optional)**: `htpasswd` (`apache2-utils` on Debian/Ubuntu, `httpd-tools` on RHEL/Fedora) for local bcrypt hashing. If `htpasswd` is not installed, `./bin/setup` automatically falls back to Docker (`httpd:2.4-alpine`) or `openssl` (`-apr1`).

---

## Quick Start

1. **Clone the repository:**

   ```bash
   git clone https://github.com/jeremylanes/traefik.git
   cd traefik
   ```

2. **Run the guided setup script:**

   ```bash
   ./bin/setup
   ```

   `./bin/setup` guides you through every required step:
   * Verifies Docker and Docker Compose availability.
   * Prompts for `TRAEFIK_DASHBOARD_HOST`, `LETSENCRYPT_EMAIL`, and `DASHBOARD_USERNAME`.
   * Either generates a strong random password or prompts securely (hidden input), hashes it with bcrypt (`htpasswd` / Docker fallback) or APR1 (`openssl`), and writes `.env` with `chmod 600`.
   * Creates `./acme.json` (if missing) and enforces `chmod 600` permissions without overwriting existing certificates.
   * Validates `docker-compose.yml` interpolation via `docker compose config`.
   * Optionally starts Traefik in detached mode (`docker compose up -d`).

### Useful `bin/` Commands

```bash
# Interactive setup (generates .env, hashes password, prepares acme.json, starts Traefik)
./bin/setup

# Non-interactive setup with auto-generated password
./bin/setup --host traefik.yourdomain.com --email admin@yourdomain.com --user admin --generate-password --start

# Generate a single-quoted DASHBOARD_PASSWORD_HASH only (without modifying .env)
./bin/setup --hash-only

# Validate prerequisites, .env format, acme.json permissions, and Compose config
./bin/setup --check

# Start (detached by default), inspect logs, or stop Traefik
./bin/up
./bin/logs
./bin/down
```

---

## Manual Setup

If you prefer configuring everything manually instead of running `./bin/setup`:

1. **Copy the environment template:**

   ```bash
   cp .example.env .env
   chmod 600 .env
   ```

2. **Generate a bcrypt password hash (hash only, without the `username:` prefix):**

   `docker-compose.yml` builds the BasicAuth label as `${DASHBOARD_USERNAME}:${DASHBOARD_PASSWORD_HASH}`, so `DASHBOARD_PASSWORD_HASH` must contain only the hash part.

   ```bash
   htpasswd -nbB yourusername "yourpassword" | cut -d':' -f2-
   ```

3. **Populate `.env`:**

   Wrap `DASHBOARD_PASSWORD_HASH` in single quotes (`'...'`) so Docker Compose preserves `$` characters literally without variable interpolation:

   ```ini
   TRAEFIK_DASHBOARD_HOST=traefik.yourdomain.com
   LETSENCRYPT_EMAIL=admin@yourdomain.com
   DASHBOARD_USERNAME=yourusername
   DASHBOARD_PASSWORD_HASH='$2y$10$REPLACE_WITH_YOUR_GENERATED_HASH'
   ```

   **Note:** Do not include a `www.` prefix in `TRAEFIK_DASHBOARD_HOST`; `docker-compose.yml` automatically configures a `www.<host>` redirect router. For local testing (e.g. `traefik.local`), ensure the hostname resolves to your Docker host (such as via `/etc/hosts`).

4. **Create persistent storage for Let's Encrypt certificates:**

   `docker-compose.yml` mounts `./acme.json` from the project root (for example `/opt/traefik/acme.json` when cloned into `/opt/traefik`):

   ```bash
   touch ./acme.json
   chmod 600 ./acme.json
   ```

5. **Start Traefik:**

   ```bash
   ./bin/up
   ```

---

## Accessing the Traefik Dashboard

Once Traefik is running, access the dashboard at `https://<TRAEFIK_DASHBOARD_HOST>` (for example, `https://traefik.yourdomain.com`). You will be prompted for the username and password configured during setup.

---

## Integrating Your Applications

To route traffic to your applications through Traefik, attach them to the external `traefik_proxy` network and configure Traefik labels in their `docker-compose.yml`:

```yaml
services:
  my-app:
    image: traefik/whoami # Replace with your application's image
    container_name: my-app
    networks:
      - traefik_proxy
    labels:
      - "traefik.enable=true"
      - "traefik.http.routers.my-app.entrypoints=websecure"
      - "traefik.http.routers.my-app.rule=Host(`my-app.yourdomain.com`)"
      - "traefik.http.routers.my-app.tls=true"
      - "traefik.http.routers.my-app.tls.certresolver=myresolver"
      - "traefik.http.services.my-app.loadbalancer.server.port=80"

networks:
  traefik_proxy:
    external: true
```

*(Note: HTTP-to-HTTPS permanent redirection is already configured globally on the `web` entrypoint in `docker-compose.yml`, so services only need a `websecure` router.)*

---

## Key Features

* **Automatic HTTPS**: Traefik automatically obtains and renews SSL certificates from Let's Encrypt using the HTTP-01 challenge (`myresolver`).
* **Global HTTP-to-HTTPS Redirect**: All traffic on port 80 is permanently redirected to HTTPS on port 443.
* **Docker Integration**: Automatically discovers containers explicitly labeled with `traefik.enable=true` on the `traefik_proxy` network.
* **Secured Dashboard**: Exposes `api@internal` over HTTPS only, protected by HTTP Basic Authentication (`dashboard-auth`).
* **www to non-www Redirect**: Redirects `https://www.<TRAEFIK_DASHBOARD_HOST>` to `https://<TRAEFIK_DASHBOARD_HOST>`.

---

## Configuration Details

### `docker-compose.yml`

* Uses the `traefik:latest` image (pinning a specific `v3.x` tag is recommended for deterministic production upgrades).
* Exposes ports **80** (HTTP) and **443** (HTTPS).
* Mounts `/var/run/docker.sock` read-only (`:ro`) for Docker service discovery.
* Mounts `./acme.json` to `/letsencrypt/acme.json` for persistent Let's Encrypt certificate storage.
* Enables HTTP (`web`) with global permanent redirection to HTTPS (`websecure`).
* Configures `myresolver` for Let's Encrypt HTTP-01 challenges using `LETSENCRYPT_EMAIL`.
* Configures routers `dashboard` and `dashboard-www` with BasicAuth middleware `dashboard-auth` and redirect middleware `www-redirect`.
* Defines the shared `traefik_proxy` Docker network.

### `.env` file

See [.example.env](.example.env) for the full template:

* **`TRAEFIK_DASHBOARD_HOST`**: Hostname used to access the Traefik dashboard (without protocol or leading `www.`).
* **`LETSENCRYPT_EMAIL`**: Email address registered with Let's Encrypt for ACME certificate issuance and renewal notices.
* **`DASHBOARD_USERNAME`**: Username for dashboard HTTP Basic Authentication.
* **`DASHBOARD_PASSWORD_HASH`**: Hashed password only (single-quoted in `.env` so Docker Compose preserves `$` literally).

---

## Troubleshooting

### Dashboard Not Accessible

* Run `./bin/setup --check` to verify `.env`, `acme.json` permissions, and Docker Compose variable interpolation.
* Ensure the `traefik_proxy` network exists and Traefik is running (`docker compose ps`).
* Verify DNS resolution (or `/etc/hosts` for local setups) for `TRAEFIK_DASHBOARD_HOST`.
* Inspect logs with `./bin/logs`.

### SSL Certificate Issues

* Ensure port 80 is reachable from the public internet for Let's Encrypt HTTP-01 challenges.
* Verify `./acme.json` is a regular file (not a directory) with `chmod 600` permissions.
* Verify `LETSENCRYPT_EMAIL` is a valid email address.
* Check Traefik logs (`./bin/logs`) for ACME resolver errors.
