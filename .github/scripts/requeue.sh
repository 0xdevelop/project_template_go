#!/usr/bin/env bash
# 用法：requeue.sh，参数由环境变量传入。
#   GITHUB_REPOSITORY、RUN_ID、RUN_ATTEMPT  刚结束的那次运行
#   MAX_ATTEMPTS   总尝试次数上限，缺省 8
#   PICKUP_SECONDS 自建 runner 多久没接就换回官方，缺省 120。在线空闲的几秒就会接单
#   REQUIRE_HEAD   为 true 时，分支已有新提交就不再重跑
# 只处理“没有排到 runner”的失败，机制说明见 README。
set -euo pipefail

repo="repos/$GITHUB_REPOSITORY"
run="$repo/actions/runs/$RUN_ID"
max=${MAX_ATTEMPTS:-8}
pickup=${PICKUP_SECONDS:-120}
poll=${POLL_SECONDS:-10}

retry() {
    local delay
    for delay in 0 3 10 20; do
        sleep "$delay"
        if "$@"; then return 0; fi
    done
    return 1
}

read_api() { local body; body=$(gh api "$@") || return 1; printf '%s\n' "$body"; }
run_field() { retry read_api "$run" --jq "$1"; }

# 每行：id 状态 结论 runner编号 步骤数 是否自建
jobs_of() {
    retry read_api --paginate "$run/attempts/$1/jobs?per_page=100" --jq '.jobs[] |
        [.id, .status, (.conclusion // "none"), (.runner_id // 0), ((.steps // []) | length),
         ((.labels // []) | index("self-hosted") != null)] | @tsv'
}

# 全部失败都是没排到 runner 时返回 0
only_queue_failures() {
    local jobs id status result runner steps self notes queued=1
    jobs=$(jobs_of "$1") || { echo "::error::读不到运行 $RUN_ID 的任务" >&2; exit 1; }
    while IFS=$'\t' read -r id status result runner steps self; do
        case "$result" in
            success|skipped) continue ;;
            failure|timed_out|cancelled) ;;
            *) return 1 ;;
        esac
        [[ $runner == 0 && $steps == 0 ]] || return 1
        if [[ $self != true ]]; then
            notes=$(retry read_api --paginate "$repo/check-runs/$id/annotations?per_page=100" --jq '.[].message') || exit 1
            [[ $notes == *"not acquired by Runner"* ]] || return 1
        fi
        queued=0
    done <<< "$jobs"
    return "$queued"
}

wait_completed() {
    local _
    for _ in $(seq 1 60); do
        [[ $(run_field .status) == completed ]] && return 0
        sleep "$poll"
    done
    return 1
}

rerun() {
    attempt=$((attempt + 1))
    retry gh run rerun "$RUN_ID" --repo "$GITHUB_REPOSITORY" --failed
    echo "::notice::没有排到 runner，已单独重跑失败的任务（第 $attempt 次，上限 ${max}）"
    local _
    for _ in $(seq 1 30); do
        [[ $(run_field .run_attempt) == "$attempt" ]] && return 0
        sleep 2
    done
    echo "::error::第 $attempt 次运行没有出现" >&2
    exit 1
}

# 一次运行里可能先后有几轮任务用自建 runner，所以一直看到运行结束。
# 运行结束返回 0；某一轮到时限仍没有接单、且没有其他任务在跑时返回 1
picked_up() {
    local waited=0 jobs waiting active id status result runner steps self
    while :; do
        jobs=$(jobs_of "$attempt") || exit 1
        waiting=0 active=0
        while IFS=$'\t' read -r id status result runner steps self; do
            [[ $status != completed ]] || continue
            if [[ $self == true && $runner == 0 ]]; then waiting=1; else active=1; fi
        done <<< "$jobs"
        if (( waiting == 0 )); then
            waited=0
            if (( active == 0 )) && [[ $(run_field .status) == completed ]]; then return 0; fi
        fi
        if (( waiting == 1 && active == 0 && waited >= pickup )); then return 1; fi
        sleep "$poll"
        waited=$((waited + poll))
    done
}

attempt=$RUN_ATTEMPT
IFS=$'\t' read -r status current branch sha <<< "$(run_field '[.status, .run_attempt, .head_branch, .head_sha] | @tsv')"
[[ $status == completed && $current == "$attempt" ]] || { echo '已经在重跑，不处理'; exit 0; }
only_queue_failures "$attempt" || { echo '不是排队造成的失败，不重跑'; exit 0; }
if [[ ${REQUIRE_HEAD:-false} == true ]]; then
    head=$(retry read_api "$repo/git/ref/heads/$branch" --jq .object.sha)
    [[ $head == "$sha" ]] || { echo "$branch 已有新提交，不重跑"; exit 0; }
fi

while (( attempt < max )); do
    rerun
    if picked_up; then exit 0; fi
    echo "::warning::自建 runner ${pickup} 秒内没有接单，换回官方 runner"
    retry gh run cancel "$RUN_ID" --repo "$GITHUB_REPOSITORY"
    wait_completed || { echo '::error::取消后运行没有结束' >&2; exit 1; }
done
echo "::error::尝试 $attempt 次仍没有排到 runner，请检查 runner 状态后手动重跑" >&2
exit 1
