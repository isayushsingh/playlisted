#!/bin/bash
# Download counts of the release zips (per version + total), and git clones over the last 14 days
# (GitHub only keeps 14 days of traffic; needs the gh CLI, logged in as the repo owner).
set -euo pipefail
REPO=isayushsingh/playlisted
echo "Release downloads"
gh api "repos/$REPO/releases?per_page=100" --paginate \
  --jq '.[] | "  \(.tag_name)\t\([.assets[].download_count] | add // 0)"'
total=$(gh api "repos/$REPO/releases?per_page=100" --paginate --jq '[.[].assets[].download_count] | add // 0' | awk '{s+=$1} END {print s}')
printf '  total\t%s\n' "$total"
echo
echo "Git clones, last 14 days (install.sh and source builds)"
gh api "repos/$REPO/traffic/clones" --jq '"  \(.count) clones by \(.uniques) people"' 2>/dev/null || echo "  (needs push access to read traffic)"
