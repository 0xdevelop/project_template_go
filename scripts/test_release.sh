#!/usr/bin/env bash
# 离线模拟版本断档、草稿发布与恢复，只写 tmp 下的本地裸仓和命令替身。
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p tmp
work=$(mktemp -d "$PWD/tmp/test-release.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GH_TOKEN GITHUB_TOKEN TARGET_SHA DRAFT_ID
export GIT_ALLOW_PROTOCOL=file
export PATH="$work:$PATH" RUNNER_TEMP="$work" GITHUB_REPOSITORY=sample/demo
export GITHUB_REF=refs/heads/main GITHUB_RUN_ID=42 GITHUB_OUTPUT="$work/output" OPERATION=full
git init -q -b main "$work/main"
mkdir -p "$work/main"/{scripts,config,docs,.github/scripts}
cp git_tag.sh "$work/main/"
cp scripts/package_release.sh scripts/release_cleanup.sh "$work/main/scripts/"
cp .github/scripts/requeue.sh "$work/main/.github/scripts/"
cp .github/release.sh "$work/"
printf '#!/bin/bash\nexit 0\n' > "$work/sleep"
cat > "$work/gh" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
cd "$RUNNER_TEMP"
echo "$*" >> calls
case "$*" in
    'api --paginate repos/sample/demo/releases?'*)
        if [[ -f tags ]]; then jq -s . public baseline
        else jq -s . public draft; fi ;;
    'api --paginate repos/sample/demo/tags?'*) cat tags ;;
    'api repos/sample/demo/releases/latest --jq .tag_name') jq -r .tag_name public ;;
    'api repos/sample/demo/releases/latest')
        if [[ -e changed ]]; then jq '.assets[0].digest=.assets[1].digest' public
        else cat public; fi ;;
    'api -X POST repos/sample/demo/releases '*)
        jq -n --arg s "$GITHUB_SHA" '{id:9,draft:true,prerelease:false,tag_name:("draft-42-"+$s),target_commitish:$s,assets:[]}' > draft
        echo 9 ;;
    'api repos/sample/demo/releases/9') cat draft ;;
    'api -X POST -H '*'/9/assets?name='*)
        [[ $* != *label=* ]]
        name=${!#}; name=${name##*=}
        file="main/build/upload_tmp_dir/$name"
        id=$(jq '.assets|length+1' draft)
        cp "$file" "$id.bin"
        hash=$(shasum -a 256 -b < "$file" | cut -d' ' -f1)
        jq --arg f "$name" --arg h "$hash" --argjson i "$id" \
            '.assets += [{id:$i,name:$f,digest:("sha256:"+$h),size:8,state:"uploaded"}]' draft > next
        mv next draft
        jq '.assets[-1]' draft ;;
    'api -X PATCH repos/sample/demo/releases/assets/1 -f label= --silent')
        [[ ! -f block-label ]] || exit 42
        jq '.assets[0].label=null' draft > next; mv next draft ;;
    'api -H Accept: application/octet-stream '*)
        if [[ -f corrupt ]]; then echo damaged; else cat "${4##*/}.bin"; fi ;;
    'api repos/sample/demo/releases/assets/'*)
        jq --argjson id "${2##*/}" '.assets[] | select(.id==$id)' draft |
            if [[ -e mismatch ]]; then jq '.digest="sha256:"+("0"*64)'; else cat; fi ;;
    'api -X PATCH repos/sample/demo/releases/9 '*)
        [[ $* == *"tag_name=v0.0.24"* && $* == *"draft=false"* ]]
        jq '.tag_name="v0.0.24"|.draft=false' draft > public
        cp public draft
        git --git-dir=origin update-ref refs/tags/v0.0.24 "$GITHUB_SHA"
        exit 22 ;; # 模拟服务端已发布，客户端未收到响应
    'api -X PATCH repos/sample/demo/git/refs/tags/latest '*)
        [[ ! -f block-alias && $* == *"force=false"* ]] || exit 42
        git --git-dir=origin update-ref refs/tags/latest "$GITHUB_SHA" ;;
    'api --paginate '*'/jobs?'*) cat jobs ;;
    'api --paginate '*'/annotations?'*) cat notes ;;
    'api repos/sample/demo/actions/runs/42') cat run ;;
    'api repos/sample/demo/git/ref/heads/main --jq .object.sha') git --git-dir=origin rev-parse main ;;
    'run rerun 42 --failed') echo rerun >> reruns ;;
    *) echo "Unexpected gh $*" >&2; exit 99 ;;
esac
MOCK
chmod +x "$work/gh" "$work/sleep"
cd "$work/main"
[[ $(command -v gh) == "$work/gh" ]]
touch gen_api_docs.sh build.sh docs/api_methods.md
for patch in 21 22 23; do
    printf 'ProjectName = "demo"\nProjectVersion = "v0.0.%s"\n' "$patch" > config/config.go
    git add -- config/config.go docs/api_methods.md build.sh gen_api_docs.sh
    git commit -qm "本地验证旧版本 $patch"
    git tag "v0.0.$patch"
done
git tag latest v0.0.21
cp "$work/release.sh" .github/
git add -- .github scripts git_tag.sh
git commit -qm "本地验证发布入口"
git clone -q --bare . "$work/origin"
git remote add origin "$work/origin"
before=$(git ls-remote --tags origin)
bash git_tag.sh
[[ $(git ls-remote --tags origin) == "$before" && $(git rev-parse HEAD) == "$(git rev-parse origin/main)" ]]
[[ -s changelog/v0.0.24.md && $(git status --porcelain) == "" ]]
grep -q "Range: $(git rev-parse latest)..HEAD" changelog/v0.0.24.md
export GITHUB_SHA
GITHUB_SHA=$(git rev-parse HEAD)

release_reject() {
    if "$@" > "$work/rejected" 2>&1; then echo "意外成功 $*" >&2; exit 1; fi
}
touch "$work/draft"
jq -n '{tag_name:"v0.0.21",draft:false,prerelease:false,
    assets:(["release","test"]|map({name:("demo_linux_"+.+"_v0.0.21.zip"),state:"uploaded",size:8}))}' > "$work/public"
for op in latest cleanup; do
    OPERATION="$op" release_reject bash .github/release.sh prepare
    grep -q '保留历史版本' "$work/rejected"
done
cp "$work/public" "$work/baseline"
echo '{"tag_name":"v0.0.23","draft":false,"prerelease":false}' > "$work/public"
release_reject bash .github/release.sh prepare
grep -q '尚未对齐' "$work/rejected"
[[ ! -s "$work/draft" ]]
cp "$work/public" "$work/unaligned"
cp "$work/baseline" "$work/public"
cp "$work/unaligned" "$work/draft"
release_reject bash .github/release.sh prepare
grep -q '尚未对齐' "$work/rejected"
: > "$work/draft"
bash .github/release.sh prepare
bash .github/release.sh prepare
[[ $(grep -c 'api -X POST repos/sample/demo/releases ' "$work/calls") == 1 ]]
grep -qx 'draft=9' "$GITHUB_OUTPUT"
export DRAFT_ID=9
source scripts/package_release.sh
mkdir -p "$package_dir"
package_release_files > "$work/files"
[[ $(sort -u "$work/files" | wc -l) -eq 12 ]]
while read -r name; do echo "$name" > "$package_dir/$name"; done < "$work/files"
export TARGET_OS=linux TARGET_ARCH=amd64 BUILD_TARGET=''
touch "$work/corrupt"
release_reject bash .github/release.sh upload
grep -q '回读摘要不一致' "$work/rejected"
mv "$work/corrupt" "$work/mismatch"
release_reject bash .github/release.sh upload
grep -q '附件摘要不一致' "$work/rejected"
mv "$work/mismatch" "$work/hold"
jq '.assets[0].label="old sha256"' "$work/draft" > "$work/next"; mv "$work/next" "$work/draft"
GITHUB_RUN_ID=43 release_reject bash .github/release.sh upload
if grep -q 'label=' "$work/calls"; then exit 1; fi
touch "$work/block-label"
release_reject bash .github/release.sh upload
mv "$work/block-label" "$work/hold"
bash .github/release.sh upload
jq -e '.assets[0].label==null' "$work/draft" >/dev/null
release_reject bash .github/release.sh publish
TARGET_ARCH=arm64 bash .github/release.sh upload
TARGET_OS=darwin TARGET_ARCH=arm64 BUILD_TARGET=gui bash .github/release.sh upload
TARGET_OS=windows BUILD_TARGET=gui bash .github/release.sh upload
cp "$work/draft" "$work/complete"
for bad in '.assets[0].digest=null' '.assets[1].name="unexpected"' '.target_commitish="stale"'; do
    jq "$bad" "$work/complete" > "$work/draft"
    release_reject bash .github/release.sh publish
done
cp "$work/complete" "$work/draft"
cp "$work/unaligned" "$work/public"
release_reject bash .github/release.sh publish
cp "$work/baseline" "$work/public"
if grep -q 'api -X PATCH repos/sample/demo/releases/9 ' "$work/calls"; then exit 1; fi
[[ $(git ls-remote --tags origin) == "$before" ]]
touch "$work/changed"
release_reject bash .github/release.sh publish
grep -q '发布附件发生变化' "$work/rejected"
mv "$work/changed" "$work/block-alias"
release_reject bash .github/release.sh publish
[[ $(git --git-dir="$work/origin" rev-parse v0.0.24) == "$GITHUB_SHA" ]]
[[ $(git --git-dir="$work/origin" rev-parse latest) == "$(git rev-parse v0.0.21)" ]]
mv "$work/block-alias" "$work/hold"
git fetch -q origin refs/tags/v0.0.24:refs/tags/v0.0.24
unset DRAFT_ID
OPERATION=latest bash .github/release.sh prepare
touch "$work/corrupt"
OPERATION=latest release_reject bash .github/release.sh publish
[[ $(git --git-dir="$work/origin" rev-parse latest) == "$(git rev-parse v0.0.21)" ]]
mv "$work/corrupt" "$work/hold"
OPERATION=latest bash .github/release.sh publish
[[ $(git --git-dir="$work/origin" rev-parse latest) == "$GITHUB_SHA" ]]
[[ $(grep -c 'api -X PATCH repos/sample/demo/releases/9 ' "$work/calls") == 1 ]]
git --git-dir="$work/origin" for-each-ref --format='%(refname:short) %(objectname)' refs/tags |
    jq -R -s 'split("\n")[:-1] | map(split(" ")|{name:.[0],commit:{sha:.[1]}})' > "$work/tags"
OPERATION=cleanup bash .github/release.sh cleanup
echo 'PASS 旧标签断档、历史保护、别名落后、12 件上传/回读、草稿重试、拒发与恢复'

export RUN_ID=42 RUN_ATTEMPT=1
echo '{"jobs":[{"conclusion":"success","runner_id":2},{"conclusion":"cancelled","check_run_url":"mock/check-runs/11"}]}' > "$work/jobs"
echo '{"status":"completed","run_attempt":1,"conclusion":"failure","head_branch":"main","head_sha":"'"$GITHUB_SHA"'"}' > "$work/run"
echo '[{"annotation_level":"notice","message":"Due to capacity constraints"}]' > "$work/notes"
bash .github/scripts/requeue.sh
echo '[{"annotation_level":"failure","message":"The job was not acquired by Runner of type hosted even after multiple attempts"}]' > "$work/notes"
RUN_ATTEMPT=2 bash .github/scripts/requeue.sh
RUN_ATTEMPT=3 bash .github/scripts/requeue.sh
jq '.conclusion="cancelled"' "$work/run" > "$work/next"; mv "$work/next" "$work/run"
bash .github/scripts/requeue.sh
jq '.conclusion="failure"' "$work/run" > "$work/next"; mv "$work/next" "$work/run"
cp "$work/run" "$work/current"
jq '.head_sha="older"' "$work/current" > "$work/run"
bash .github/scripts/requeue.sh
mv "$work/current" "$work/run"
[[ ! -f "$work/reruns" ]]
bash .github/scripts/requeue.sh
jq '.jobs += [{conclusion:"failure",runner_id:4}]' "$work/jobs" > "$work/next"; mv "$work/next" "$work/jobs"
bash .github/scripts/requeue.sh
[[ $(wc -l < "$work/reruns") -eq 1 ]]
echo 'PASS 仅确证未分配 runner 时重排原失败项，跳过容量提示、过期、达上限、取消和混合失败'
