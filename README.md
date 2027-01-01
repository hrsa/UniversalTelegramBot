# UniversalTelegramBot

Telegram bot for running groups: greeting watch, announcements, member management. FastAPI + aiogram, PostgreSQL, Redis, apscheduler. The bot receives updates through a webhook, so it needs a public HTTPS hostname wherever it runs.

## Local development

```bash
docker compose -f docker-compose-local.yml up -d
```

The local stack runs the bot, PostgreSQL, Redis, Traefik, and an ngrok tunnel that gives the bot a public URL for the webhook. Set `NGROK_AUTHTOKEN` and `DOMAIN` in `.env` (the compose file pins the ngrok domain `plainly-deep-maggot.ngrok-free.app`, so `DOMAIN` must match it). The bot sets its Telegram webhook on startup to `https://{DOMAIN}/{WEBHOOK_URL}`.

Required `.env` keys: `ENV`, `BOT_TOKEN`, `ADMIN_TELEGRAM_ID`, `WEBHOOK_URL`, `WEBHOOK_SECRET`, `DOMAIN`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, `POSTGRES_DB`, `POSTGRES_HOST`, `REDIS_HOST`, `REDIS_PORT`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_S3_BUCKET_NAME`, `AWS_S3_REGION`, `BACKUP_DIR`, plus the AI provider keys you use (`OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `GROQ_API_KEY`, or `OLLAMA_URL`).

## Deployment

Pushing to GitHub does not deploy anything. This repository has no CI. The bot runs on the icemelter VPS at `https://utb.icemelter.app`, and deploys run from your machine through one script.

### Regular deploys

Run from the repository root inside WSL:

```bash
bash scripts/deploy-vps.sh
```

The script copies the source to `/opt/utb` on the VPS with rsync, rebuilds the images, restarts the containers, and runs `alembic upgrade head`. Your local `.env` is never copied; the VPS keeps its own. Removed files disappear on the VPS because rsync runs with `--delete`.

Optional environment variables: `VPS_HOST` (default `root@icemelter.app`), `VPS_DIR` (default `/opt/utb`), `VPS_SSH_KEY` (default `~/.ssh/icemelter`).

Watch the logs after a deploy:

```bash
ssh -i ~/.ssh/icemelter root@icemelter.app 'docker logs -f utb-bot'
```

### First-time setup on a fresh VPS

1. Point a DNS A record for the bot hostname at the VPS IP.
2. On the VPS, create the shared Docker network: `docker network create utb_proxy`.
3. Copy the repository to `/opt/utb` and create `/opt/utb/.env`: copy your local `.env`, set `ENV=production` and `DOMAIN` to the public hostname. Keep `POSTGRES_HOST=postgres` and `REDIS_HOST=redis`, these are the compose service names.
4. Make the reverse proxy route the hostname to the bot. On the icemelter VPS this lives in the ice-breaker repo (`docker/Caddyfile`): a site block for the subdomain that proxies to `http://utb-bot:8081`. Caddy manages the TLS certificate for the subdomain itself. The bot container joins the external `utb_proxy` network so Caddy can resolve it.
5. Run `bash scripts/deploy-vps.sh`.
6. Restore the database if you have a dump: `gunzip -c dump.sql.gz | docker exec -i utb-postgres psql -U <user> -d <db>`.
7. The bot sets the Telegram webhook to the new hostname on startup. Send it a test message to confirm delivery.

The proxy route only needs changes if the hostname, the container name, or the port changes. Regular bot deploys never touch the ice-breaker repo.

## Backups

`utb-postgres` runs `pg_dump` daily at 02:00 into the `db_backups` volume (cron inside the container, `scripts/backup.sh`). The bot's scheduler uploads new dumps from `/app/backups` to the S3 bucket and deletes the local copies (`app/services/s3_backup.py`). The AWS credentials come from `.env`.

## Rollback

Stop the bot on the VPS and start the local stack again. The local bot re-points the Telegram webhook to the ngrok URL on startup:

```bash
# on the VPS
cd /opt/utb && docker compose -f docker-compose-vps.yml down

# locally
docker compose -f docker-compose-local.yml up -d
```
