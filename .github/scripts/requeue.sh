#!/usr/bin/env bash
set -euo pipefail

repo="repos/$GITHUB_REPOSITORY"
run="$repo/actions/runs/$RUN_ID"
[[ $RUN_ATTEMPT =~ ^[12]$ ]] || exit 0
jobs=$(gh api --paginate "$run/attempts/$RUN_ATTEMPT/jobs?per_page=100" |
    jq -r '.jobs[] | select(.conclusion != "success" and .conclusion != "skipped") |
        [.conclusion, (.runner_id // 0), ((.runner_name // "") | length), ((.steps // []) | length), .check_run_url] | @tsv')
[[ -n $jobs ]] || exit 0
while read -r result runner name_len steps url; do
    case "$result" in failure|timed_out|cancelled) ;; *) exit 0 ;; esac
    [[ $runner == 0 && $name_len == 0 && $steps == 0 && $url =~ /check-runs/([0-9]+)$ ]] || exit 0
    notes=$(gh api --paginate "$repo/check-runs/${BASH_REMATCH[1]}/annotations?per_page=100" | jq -r '.[] | select(.annotation_level=="failure") | .message')
    [[ $notes == *"not acquired by Runner"* ]] || exit 0
done <<< "$jobs"

current=$(gh api "$run" | jq -r '[.status, .run_attempt, .conclusion, .head_branch, .head_sha] | @tsv')
read -r status attempt conclusion branch sha <<< "$current"
[[ $status == completed && $attempt == "$RUN_ATTEMPT" ]] || exit 0
[[ $conclusion == failure || $conclusion == timed_out ]] || exit 0
[[ $branch == main && -n $sha ]] || exit 0
head=$(gh api "$repo/git/ref/heads/main" --jq .object.sha)
[[ $sha == "$head" ]] || exit 0
gh run rerun "$RUN_ID" --failed
