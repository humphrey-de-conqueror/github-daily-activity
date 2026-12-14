#!/bin/bash
# Adds one small dated snippet, re-points the index at the newest snippet, commits and pushes.
# Usage: ./daily_commit.sh [YYYYMMDD]   (no arg = today; an older date backfills a missed day)
# Safe to run many times a day: one snippet per date, and pending commits are always pushed.

set -u

REPO_PATH="$HOME/github-daily-activity"
SNIPPET_DIR="$REPO_PATH/src/snippets"
INDEX_FILE="$REPO_PATH/src/index.js"

TODAY=$(date +"%Y%m%d")
DATE="${1:-$TODAY}"
if [[ ! "$DATE" =~ ^[0-9]{8}$ ]]; then
  echo "error: expected YYYYMMDD, got '$DATE'" >&2
  exit 2
fi
HUMAN_DATE="${DATE:0:4}-${DATE:4:2}-${DATE:6:2} 09:00:00"

cd "$REPO_PATH" || exit 1
mkdir -p "$SNIPPET_DIR"

# A boot-time catch-up can fire before DNS is up; retry instead of losing the push.
push_with_retry() {
  local attempt
  for attempt in 1 2 3 4 5 6; do
    if git push origin master; then
      return 0
    fi
    echo "push attempt $attempt failed; retrying in $((attempt * 10))s"
    sleep $((attempt * 10))
  done
  echo "error: could not push after 6 attempts" >&2
  return 1
}

# Pending commits are the leftovers of an earlier failed push — always try to deliver them.
if [ -f "$SNIPPET_DIR/snippet_$DATE.js" ]; then
  echo "nothing to do: snippet_$DATE.js already exists"
  if [ "$(git rev-list --count origin/master..master 2>/dev/null || echo 0)" -gt 0 ]; then
    echo "pushing $(git rev-list --count origin/master..master) pending commit(s)"
    push_with_retry || exit 1
  fi
  exit 0
fi

cat <<EOF > "$SNIPPET_DIR/snippet_$DATE.js"
/**
 * Daily Utility: $HUMAN_DATE
 * Purpose: Simple activity contribution.
 */
function dailyTask_$DATE() {
  console.log("Executing task for $HUMAN_DATE");
}

module.exports = dailyTask_$DATE;
EOF

# The index always points at the newest snippet, so a backfill never rewinds it.
LATEST=$(find "$SNIPPET_DIR" -name 'snippet_*.js' -printf '%f\n' | sort | tail -1 | sed 's/^snippet_//; s/\.js$//')
echo "module.exports = require('./snippets/snippet_$LATEST');" > "$INDEX_FILE"

git add . || exit 1

# A backfilled day keeps its own commit date so the contribution graph shows that day.
if [ "$DATE" != "$TODAY" ]; then
  export GIT_AUTHOR_DATE="$HUMAN_DATE +0800"
  export GIT_COMMITTER_DATE="$HUMAN_DATE +0800"
fi

if git diff --cached --quiet; then
  echo "nothing to commit"
  exit 0
fi

git commit -m "feat: add daily code snippet $DATE" || exit 1
push_with_retry || exit 1
echo "pushed snippet_$DATE.js ($(git rev-parse --short HEAD))"
