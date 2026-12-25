#!/bin/bash
# Puts the Kitchen Brain server on Vercel, from a Mac that is signed in to the Vercel command line.
#   bash KitchenBrain/server/scripts/go-live.sh ~/kitchen-brain-beta.env
# The file holds TESTER_CODES and OWNER_CODE and stays out of the repository. Safe to run again: it updates what is there.
# It touches one Vercel project, kitchen-brain-beta-5tz8, and buys nothing.
set -euo pipefail
NAME=kitchen-brain-beta-5tz8                 # the app looks for https://$NAME.vercel.app
ENV_FILE="${1:?Give the path of the file with TESTER_CODES and OWNER_CODE}"
SOURCE="$(cd "$(dirname "$0")/.." && pwd)"
# A copy outside the repository, so Vercel sees no git history and no other project's link.
COPY="$HOME/.kitchen-brain-server"
VERCEL="npx --yes vercel@latest"

value() { grep "^$1=" "$ENV_FILE" | head -n 1 | cut -d= -f2-; }
[ -n "$(value TESTER_CODES)" ] && [ -n "$(value OWNER_CODE)" ] || { echo "TESTER_CODES or OWNER_CODE is missing from $ENV_FILE"; exit 1; }
echo "Vercel account: $($VERCEL whoami)"

mkdir -p "$COPY"
rsync -a --delete --exclude .vercel --exclude node_modules --exclude test --exclude '.env*' "$SOURCE/" "$COPY/"
cd "$COPY"
$VERCEL project add "$NAME" >/dev/null 2>&1 || true
$VERCEL link --yes --project "$NAME"
if ! $VERCEL env ls production 2>/dev/null | grep -q BLOB_STORE_ID; then
  $VERCEL blob create-store kitchen-brain-notes --access private --yes
fi
for KEY in TESTER_CODES OWNER_CODE; do
  $VERCEL env rm "$KEY" production --yes >/dev/null 2>&1 || true
  value "$KEY" | tr -d '\n' | $VERCEL env add "$KEY" production >/dev/null
  echo "$KEY is set"
done
$VERCEL deploy --prod --yes
# The AI can never spend more than this, whatever else the Vercel account pays for.
$VERCEL ai-gateway budgets set project "$NAME" --amount 20 --refresh-period none || echo "The \$20 limit is not set yet: run this script again after the credit is bought."
sleep 5
node "$COPY/scripts/check-live.mjs" "https://$NAME.vercel.app" "$ENV_FILE"
