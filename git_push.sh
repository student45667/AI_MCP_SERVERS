#!/bin/bash

# Usage: ./git_push.sh "commit message"

# If no message provided, uses a default timestamp message

MSG=${1:-"update $(date '+%Y-%m-%d %H:%M:%S')"}

git add -A

echo "=== Changes being committed ==="
git diff --cached --name-status | while read status file; do
  case $status in
    A) echo "  + added:    $file" ;;
    M) echo "  ~ changed:  $file" ;;
    D) echo "  - deleted:  $file" ;;
    R) echo "  > renamed:  $file" ;;
    *) echo "  ? $status:  $file" ;;
  esac
done
[ -z "$(git diff --cached --name-only)" ] && echo "  (nothing to commit)"
echo "==============================="

git commit -m "$MSG"
git push origin main

