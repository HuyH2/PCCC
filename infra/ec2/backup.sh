#!/bin/sh
set -eu
cd /opt/pccc
umask 077
bucket=$(sed -n 's/^FACILITY_ATTACHMENT_BUCKET=//p' .env)
test -n "$bucket"
database=${1:-pccc}
case "$database" in pccc|pccc_demo) ;; *) exit 2 ;; esac
backup=$(mktemp)
trap 'rm -f "$backup"' EXIT
if [ -f rds-client.env ] && grep -q '^COMPOSE_FILE=.*compose.rds.yaml' .env; then
  test "$database" = pccc
  docker run --rm --network pccc_default --env-file rds-client.env \
    -v /opt/pccc/rds-ca.pem:/etc/ssl/pccc-rds-ca.pem:ro postgres:17-alpine pg_dump -Fc >"$backup"
  docker run --rm -i --network none postgres:17-alpine pg_restore -l <"$backup" >/dev/null
else
  docker compose exec -T db pg_dump -U pccc -d "$database" -Fc >"$backup"
  docker compose exec -T db pg_restore -l <"$backup" >/dev/null
fi
python3 - "$bucket" "$backup" "$database" <<'PY'
import boto3, datetime, sys
stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
boto3.client("s3", region_name="ap-southeast-2").upload_file(
    sys.argv[2], sys.argv[1], f"backups/postgres/{sys.argv[3]}-{stamp}.dump"
)
PY
