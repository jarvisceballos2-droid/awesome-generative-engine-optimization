#!/bin/bash
# Puts the Kitchen Brain server on Vercel, from a Mac that is signed in to the Vercel command line.
#   bash KitchenBrain/server/scripts/go-live.sh ~/kitchen-brain-beta.env
# If the file isn't there, it makes the codes: that file for the server, and "Kitchen Brain codes.txt" on the Desktop for the
# owner. Both stay out of the repository, and no code is printed. Safe to run again: it keeps the codes and updates the server.
# It touches one Vercel project, kitchen-brain-beta-5tz8, and buys nothing.
set -euo pipefail
NAME=kitchen-brain-beta-5tz8                 # the app looks for https://$NAME.vercel.app
ENV_FILE="${1:?Give the path of the file with TESTER_CODES and OWNER_CODE}"
SOURCE="$(cd "$(dirname "$0")/.." && pwd)"
# A copy outside the repository, so Vercel sees no git history and no other project's link.
COPY="$HOME/.kitchen-brain-server"
# More than one Vercel team? Say which: KB_SCOPE=team-name bash …/go-live.sh …
VERCEL="npx --yes vercel@latest${KB_SCOPE:+ --scope $KB_SCOPE}"

[ -f "$ENV_FILE" ] || node "$SOURCE/scripts/make-codes.mjs" "$ENV_FILE" "$HOME/Desktop/Kitchen Brain codes.txt"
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
  value "$KEY" | tr -d '\n' | $VERCEL env add "$KEY" --environment production --force >/dev/null
  echo "$KEY is set"
done
$VERCEL deploy --prod --yes
# The AI can never spend more than this, whatever else the Vercel account pays for.
$VERCEL ai-gateway budgets set project "$NAME" --amount 20 --refresh-period none || echo "The \$20 limit is not set yet: run this script again after the credit is bought."
sleep 5
node "$COPY/scripts/check-live.mjs" "https://$NAME.vercel.app" "$ENV_FILE"
