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
        if [[ -f tags ]]; then
            jq -s . public baseline
            if [[ -f stale ]]; then jq -s . stale; fi
        else jq -s . public draft; fi ;;
    'api --paginate repos/sample/demo/tags?'*) cat tags ;;
    'api repos/sample/demo/releases/latest --jq .tag_name') jq -r .tag_name public ;;
    'api repos/sample/demo/releases/latest')
        if [[ -e changed ]]; then jq '.assets[0].digest=.assets[1].digest' public
        else cat public; fi ;;
    'api -X POST repos/sample/demo/releases '*)
        name=$(sed -n 's/^ProjectVersion = "\(.*\)"/\1/p' main/config/config.go)
        [[ $* == *"name=$name "* && $* == *"tag_name=draft-$GITHUB_RUN_ID-$GITHUB_SHA "* ]] || exit 1
        jq -n --arg s "$GITHUB_SHA" --arg r "$GITHUB_RUN_ID" --arg name "$name" --rawfile body "main/changelog/$name.md" \
            '{id:(if $r=="41" then 8 else 9 end),draft:true,prerelease:false,published_at:null,
              author:{login:"github-actions[bot]",type:"Bot"},name:$name,body:$body,
              tag_name:("draft-"+$r+"-"+$s),target_commitish:$s,assets:[]}' > draft
        jq .id draft ;;
    'api repos/sample/demo/actions/runs/41') cat old-run; [[ ! -e fail-run ]] || exit 22 ;;
    'api --paginate repos/sample/demo/actions/runs/41/jobs?'*) cat dispatch-jobs ;;
    'api repos/sample/demo/releases/8') cat by-id; [[ ! -e fail-read ]] || exit 22 ;;
    'api --method DELETE repos/sample/demo/releases/8')
        [[ ! -f block-delete ]] || exit 22
        : > stale ;;
    'api repos/sample/demo/releases/9') cat draft ;;
    'api -X POST -H '*'/9/assets?name='*)
        [[ $* != *label=* ]] || exit 1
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
        [[ $* == *"tag_name=v0.0.24"* && $* == *"draft=false"* ]] || exit 1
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
[[ $(command -v gh) == "$work/gh" ]] || exit 1
touch gen_api_docs.sh build.sh docs/api_methods.md "$work/draft"
echo 'build/' > .gitignore
for patch in 21 22; do
    printf 'ProjectName = "demo"\nProjectVersion = "v0.0.%s"\n' "$patch" > config/config.go
    git add -- config/config.go docs/api_methods.md build.sh gen_api_docs.sh
    git commit -qm "本地验证旧版本 $patch"
    git tag "v0.0.$patch"
done
git tag latest v0.0.21
cp "$work/release.sh" .github/
git add -- .github scripts git_tag.sh .gitignore
old='Release:--: v0.0.23_2026-12-23_10:16:41_UTC'
git commit -qm "本地验证发布入口" -m "$old"
mkdir changelog
echo 'ProjectName = "demo"
ProjectVersion = "v0.0.23"' > config/config.go
echo "## v0.0.23 ChangeLog" > changelog/v0.0.23.md
git add -- config/config.go changelog/v0.0.23.md
git commit -qm "$old"
git clone -q --bare . "$work/origin"
git remote add origin "$work/origin"
export GITHUB_SHA
GITHUB_SHA=$(git rev-parse HEAD)
jq -n '{tag_name:"v0.0.21",draft:false,prerelease:false,
    assets:(["release","test"]|map({name:("demo_linux_"+.+"_v0.0.21.zip"),state:"uploaded",size:8}))}' > "$work/public"
GITHUB_RUN_ID=41 bash .github/release.sh prepare
GITHUB_RUN_ID=41 bash .github/release.sh prepare
grep -qx 'draft=8' "$GITHUB_OUTPUT"
mv "$work/draft" "$work/expired"
git tag v0.0.23
git --git-dir="$work/origin" update-ref refs/tags/v0.0.23 "$GITHUB_SHA"
similar='Prepare release v0.0.24_2026-12-23_10:16:41_UTC 修复安装'
echo 'manual note' > changelog/notes.md
git add -- changelog/notes.md
git commit -qm "$similar"
git commit --allow-empty -qm "fix: $old"
git push -q --no-follow-tags origin HEAD:main
before=$(git ls-remote --tags origin)
bash git_tag.sh
[[ $(git ls-remote --tags origin) == "$before" && $(git rev-parse HEAD) == "$(git rev-parse origin/main)" ]] || exit 1
[[ -s changelog/v0.0.24.md && $(git status --porcelain) == "" ]] || exit 1
grep -q "Range: $(git rev-parse latest)..HEAD" changelog/v0.0.24.md
git log -1 --format=%s | grep -Eq '^Prepare release v0[.]0[.]24_[0-9]{4}-[0-9]{2}-[0-9]{2}_[0-9]{2}:[0-9]{2}:[0-9]{2}_UTC$'
grep -qx -- '- Commits: 4' changelog/v0.0.24.md
if grep -E '^- (Prepare release|Release:--:)|changelog/v[0-9]' changelog/v0.0.24.md; then exit 1; fi
grep -Fq 'changelog/notes.md' changelog/v0.0.24.md
stat=$(git diff --shortstat latest..HEAD^ -- . ':(exclude,glob)changelog/v*.md')
grep -Fqx -- "- $stat" changelog/v0.0.24.md
sed -n '/^### commit messages$/,$p' changelog/v0.0.24.md > "$work/messages"
for title in '本地验证旧版本 22' '本地验证发布入口' "$similar" "fix: $old"; do
    grep -Fq "$title" "$work/messages"
done
[[ $(grep -c '^- ' "$work/messages") == 4 ]] || exit 1
GITHUB_SHA=$(git rev-parse HEAD)

release_reject() {
    if "$@" > "$work/rejected" 2>&1; then echo "意外成功 $*" >&2; exit 1; fi
}
touch "$work/draft"
for op in latest cleanup; do
    OPERATION="$op" release_reject bash .github/release.sh prepare
    grep -q '保留历史版本' "$work/rejected"
done
cp "$work/public" "$work/baseline"
echo '{"tag_name":"v0.0.23","draft":false,"prerelease":false}' > "$work/public"
release_reject bash .github/release.sh prepare
grep -q '尚未对齐' "$work/rejected"
[[ ! -s "$work/draft" ]] || exit 1
cp "$work/public" "$work/unaligned"
cp "$work/baseline" "$work/public"
cp "$work/unaligned" "$work/draft"
release_reject bash .github/release.sh prepare
grep -q '尚未对齐' "$work/rejected"
: > "$work/draft"
bash .github/release.sh prepare
bash .github/release.sh prepare
cp "$work/draft" "$work/owned"
jq '.author.login="manual"' "$work/owned" > "$work/draft"
release_reject bash .github/release.sh prepare
grep -q '同名草稿归属不符' "$work/rejected"
mv "$work/owned" "$work/draft"
[[ $(grep -c 'api -X POST repos/sample/demo/releases ' "$work/calls") == 2 ]] || exit 1
grep -qx 'draft=9' "$GITHUB_OUTPUT"
export DRAFT_ID=9
source scripts/package_release.sh
mkdir -p "$package_dir"
package_release_files > "$work/files"
[[ $(sort -u "$work/files" | wc -l) -eq 16 ]] || exit 1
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
for arch in amd64 arm64; do
    # 原有附件齐全、或仅一个架构的桌面包齐全时都不能发布。
    release_reject bash .github/release.sh publish
    for mode in release test; do
        grep -Fxq "demo_gui_linux_${arch}_${mode}_v0.0.24.zip" "$work/files"
    done
    TARGET_ARCH="$arch" BUILD_TARGET=gui bash .github/release.sh upload
done
cp "$work/draft" "$work/complete"
for bad in '.assets[0].digest=null' '.assets[1].name="unexpected"' '.target_commitish="stale"' \
    'del(.assets[] | select(.name=="demo_gui_linux_arm64_test_v0.0.24.zip"))'; do
    jq "$bad" "$work/complete" > "$work/draft"
    release_reject bash .github/release.sh publish
done
cp "$work/complete" "$work/draft"
cp "$work/unaligned" "$work/public"
release_reject bash .github/release.sh publish
cp "$work/baseline" "$work/public"
if grep -q 'api -X PATCH repos/sample/demo/releases/9 ' "$work/calls"; then exit 1; fi
[[ $(git ls-remote --tags origin) == "$before" ]] || exit 1
touch "$work/changed"
release_reject bash .github/release.sh publish
grep -q '发布附件发生变化' "$work/rejected"
mv "$work/changed" "$work/block-alias"
release_reject bash .github/release.sh publish
[[ $(git --git-dir="$work/origin" rev-parse v0.0.24) == "$GITHUB_SHA" ]] || exit 1
[[ $(git --git-dir="$work/origin" rev-parse latest) == "$(git rev-parse v0.0.21)" ]] || exit 1
mv "$work/block-alias" "$work/hold"
git fetch -q origin refs/tags/v0.0.24:refs/tags/v0.0.24
unset DRAFT_ID
OPERATION=latest bash .github/release.sh prepare
OPERATION=cleanup release_reject bash .github/release.sh cleanup
grep -q 'Git latest 尚未对齐' "$work/rejected"
if grep -q 'api --paginate repos/sample/demo/tags?' "$work/calls"; then exit 1; fi
touch "$work/corrupt"
OPERATION=latest release_reject bash .github/release.sh publish
[[ $(git --git-dir="$work/origin" rev-parse latest) == "$(git rev-parse v0.0.21)" ]] || exit 1
mv "$work/corrupt" "$work/hold"
OPERATION=latest bash .github/release.sh publish
[[ $(git --git-dir="$work/origin" rev-parse latest) == "$GITHUB_SHA" ]] || exit 1
[[ $(grep -c 'api -X PATCH repos/sample/demo/releases/9 ' "$work/calls") == 1 ]] || exit 1
git --git-dir="$work/origin" for-each-ref --format='%(refname:short) %(objectname)' refs/tags |
    jq -R -s 'split("\n")[:-1] | map(split(" ")|{name:.[0],commit:{sha:.[1]}})' > "$work/tags"
OPERATION=cleanup bash .github/release.sh cleanup
GITHUB_OUTPUT="$work/repeat" bash .github/release.sh prepare
if grep -Eq '^(build|draft)=' "$work/repeat"; then exit 1; fi
echo 'PASS 旧标签断档、历史保护、别名落后、16 件上传/回读、Linux GUI 缺包拒发、草稿重试与恢复'

# 复用之前失败的旧标记申请。三个入口任一未就绪，都不能进入清理脚本。
cp "$work/expired" "$work/stale"
cp "$work/expired" "$work/by-id"
jq -n --arg s "$(git rev-parse v0.0.23)" '{
    id:41,name:"Release_Build",path:".github/workflows/release.yml",head_branch:"main",
    repository:{full_name:"sample/demo"},head_repository:{full_name:"sample/demo"},head_sha:$s,
    event:"push",status:"completed",conclusion:"failure"}' > "$work/finished"
cp "$work/finished" "$work/old-run"
cp "$work/public" "$work/published"
jq '.tag_name="v0.0.23"' "$work/published" > "$work/public"
OPERATION=cleanup release_reject bash .github/release.sh cleanup
cp "$work/published" "$work/public"
git --git-dir="$work/origin" update-ref refs/tags/v0.0.25 "$GITHUB_SHA"
OPERATION=cleanup release_reject bash .github/release.sh cleanup
git --git-dir="$work/origin" update-ref -d refs/tags/v0.0.25
TARGET_SHA=wrong OPERATION=cleanup release_reject bash .github/release.sh cleanup
if grep -q 'api repos/sample/demo/actions/runs/41' "$work/calls"; then exit 1; fi

# 分页中的人工、非本次规则、版本不符或已编辑记录，不应进入运行查询。
jq -c '(.author.login="other[bot]"), (.author.type="User"), del(.author),
    (.tag_name="draft-41"), (.tag_name+="x"), (.tag_name|=sub("41";"42")),
    (.name="v0.0.24"), (.name="v0.0.25"), (.name="v0.0.22"), (.name+=" notes"),
    (.target_commitish="main"), (.draft=false), (.prerelease=true), (.body+="edited"),
    (.published_at="2026-12-24T00:00:00Z")' "$work/expired" > "$work/stale"
OPERATION=cleanup bash .github/release.sh cleanup
if grep -q 'api repos/sample/demo/actions/runs/41' "$work/calls"; then exit 1; fi
cp "$work/expired" "$work/stale"
for bad in '.status="in_progress"' '.status="queued"' '.conclusion=null' '.conclusion="success"' \
    '.id=40' '.repository.full_name="other/demo"' '.head_repository.full_name="fork/demo"' \
    '.head_branch="other"' '.head_sha="other"' '.event="pull_request"' \
    '.name="Requeue"' '.path=".github/workflows/requeue.yml"'; do
    jq "$bad" "$work/finished" > "$work/old-run"
    OPERATION=cleanup bash .github/release.sh cleanup
done
jq '.event="workflow_dispatch"' "$work/finished" > "$work/old-run"
jq '{jobs:[{run_id:.id,head_sha:.head_sha,steps:[{name:"Prepare full",conclusion:"success"}]}]}' \
    "$work/finished" > "$work/full-jobs"
for bad in '.jobs=[]' '.jobs[0].run_id=40' '.jobs[0].head_sha="other"' \
    '.jobs[0].steps[0].name="Prepare verify"' \
    '.jobs[0].steps[0]={name:"Upload and verify draft assets",conclusion:"skipped"}'; do
    jq "$bad" "$work/full-jobs" > "$work/dispatch-jobs"
    OPERATION=cleanup bash .github/release.sh cleanup
done
if grep -q 'api repos/sample/demo/releases/8' "$work/calls"; then exit 1; fi
cp "$work/finished" "$work/old-run"
for flag in fail-run fail-read; do
    touch "$work/$flag"
    OPERATION=cleanup release_reject bash .github/release.sh cleanup
    mv "$work/$flag" "$work/hold"
done
for changed in '.draft=false' '.id=7' '.author.login="manual"' '.target_commitish="main"' '.body+="edited"'; do
    jq "$changed" "$work/expired" > "$work/by-id"
    OPERATION=cleanup bash .github/release.sh cleanup
done
if grep -q 'api --method DELETE' "$work/calls"; then exit 1; fi
cp "$work/expired" "$work/by-id"
touch "$work/block-delete"
OPERATION=cleanup release_reject bash .github/release.sh cleanup
mv "$work/block-delete" "$work/hold"
OPERATION=cleanup bash .github/release.sh cleanup
OPERATION=cleanup bash .github/release.sh cleanup
[[ ! -s "$work/stale" && $(grep -c 'api --method DELETE repos/sample/demo/releases/8$' "$work/calls") == 2 ]] || exit 1
jq '.event="workflow_dispatch"' "$work/finished" > "$work/old-run"
for step in 'Prepare full' 'Upload and verify draft assets'; do
    cp "$work/expired" "$work/stale"
    jq --arg step "$step" '.jobs[0].steps[0].name=$step' "$work/full-jobs" > "$work/dispatch-jobs"
    OPERATION=cleanup bash .github/release.sh cleanup
    [[ ! -s "$work/stale" ]] || exit 1
done
[[ $(git --git-dir="$work/origin" rev-parse latest) == "$GITHUB_SHA" ]] || exit 1
echo 'PASS 三入口、草稿归属、运行状态、删除前回读、失败补跑及重复清理'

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
[[ ! -f "$work/reruns" ]] || exit 1
bash .github/scripts/requeue.sh
jq '.jobs += [{conclusion:"failure",runner_id:4}]' "$work/jobs" > "$work/next"; mv "$work/next" "$work/jobs"
bash .github/scripts/requeue.sh
[[ $(wc -l < "$work/reruns") -eq 1 ]] || exit 1
echo 'PASS 仅确证未分配 runner 时重排原失败项，跳过容量提示、过期、达上限、取消和混合失败'

# 本地 latest 仍为 .21。远端成功 .24 后的 .25 失败留号，.26 只列普通提交。
before=$(git ls-remote --tags origin)
bash git_tag.sh
grep -qx -- '- Commits: 0' changelog/v0.0.25.md
grep -qx -- '- (no commits between releases)' changelog/v0.0.25.md
git commit -q --allow-empty -m 'Prepare release v0.0.26_2026-12-23_24:61:00_UTC'
git commit -q --allow-empty -m 'Release:--: v0.0.26_补充说明'
git push -q --no-follow-tags origin HEAD:main
GITHUB_SHA=$(git rev-parse HEAD) release_reject bash .github/release.sh prepare
grep -q '发布申请的标题' "$work/rejected"
bash git_tag.sh
grep -Fqx -- "- Range: $GITHUB_SHA..HEAD" changelog/v0.0.26.md
grep -qx -- '- Commits: 2' changelog/v0.0.26.md
grep -q '24:61:00_UTC' changelog/v0.0.26.md
grep -q 'Release:--: v0.0.26_补充说明' changelog/v0.0.26.md
if grep -q 'Prepare release v0.0.25_' changelog/v0.0.26.md; then exit 1; fi
[[ $(git ls-remote --tags origin) == "$before" && $(git status --porcelain) == "" ]] || exit 1
echo 'PASS 从远端成功 latest 汇总，失败留号、新旧标题精确过滤、保留相似提交'

# 版本、分支和 changelog 均满足条件，只有标题不合法，不能发起写请求。
for patch in 27 28; do
    version="v0.0.$patch"
    if [[ $patch == 27 ]]; then title="Prepare release ${version}_2026-12-29_00:00:00_UTC 说明"
    else title="Release:--: ${version}_2026-12-29_00:00:00"; fi
    printf 'ProjectName = "demo"\nProjectVersion = "%s"\n' "$version" > config/config.go
    echo "## $version ChangeLog" > "changelog/$version.md"
    git add -- config/config.go "changelog/$version.md"
    git commit -qm "$title"
    git push -q --no-follow-tags origin HEAD:main
    : > "$work/calls"
    GITHUB_SHA=$(git rev-parse HEAD) release_reject bash .github/release.sh prepare
    grep -q '发布申请的标题' "$work/rejected"
    [[ ! -s "$work/calls" ]] || exit 1
done
echo 'PASS 标题有多余后缀或缺少 UTC 时阻止新旧申请'
