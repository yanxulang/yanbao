#!/bin/sh
set -eu

YANXU_BIN="${1:-${YANXU_BIN:-yanxu}}"
export YANXU_BIN

tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/yanbao-ws-keep-going.XXXXXX")"
cleanup() {
  rm -rf "$tmp_root"
}
trap cleanup EXIT INT TERM

write_member() {
  dir="$1"
  name="$2"
  source="$3"
  mkdir -p "$dir/src"
  cat > "$dir/言序.toml" <<EOF
[包]
格式 = 2
名称 = "$name"
版本 = "0.1.0"
言序 = ">=1.1.12"
入口 = "src/主.yx"

[依赖]
EOF
  printf '%s\n' "$source" > "$dir/src/主.yx"
}

mkdir -p "$tmp_root/src"
cat > "$tmp_root/言序.toml" <<'EOF'
[包]
格式 = 2
名称 = "ws-root"
版本 = "0.1.0"
言序 = ">=1.1.12"
入口 = "src/主.yx"

[依赖]

[工作区]
成员 = ["members/a", "members/b", "members/c"]
EOF
printf '%s\n' '言 0；' > "$tmp_root/src/主.yx"
write_member "$tmp_root/members/a" "m-a" '定 值：数 为 1；言 值；'
write_member "$tmp_root/members/b" "m-b" '定 坏 为 （；'
write_member "$tmp_root/members/c" "m-c" '定 值：数 为 3；言 值；'

# 1. Fail-fast (default without --keep-going): stops at members/b, skips members/c
set +e
./yanbao check --manifest-path "$tmp_root" --workspace --message-format json-lines \
  > "$tmp_root/fail-fast.jsonl" 2> "$tmp_root/fail-fast.err"
fail_fast_status=$?
set -e
test "$fail_fast_status" -eq 1
jq -s -e '
  (map(select(.type == "result")) | length) == 1
  and (map(select(.type == "result"))[0] |
    .success == false
    and .exit_code == 1
    and .workspace_summary.total == 4
    and .workspace_summary.passed == 2
    and .workspace_summary.failed == 1
    and .workspace_summary.keep_going == false
  )
' "$tmp_root/fail-fast.jsonl" >/dev/null

# 2. --keep-going: continues through members/c, records all 4 project events & diagnostic
set +e
./yanbao check --manifest-path "$tmp_root" --workspace --keep-going --message-format json-lines \
  > "$tmp_root/keep-going.jsonl" 2> "$tmp_root/keep-going.err"
keep_going_status=$?
set -e
test "$keep_going_status" -eq 1
jq -s -e '
  (map(select(.type == "project" and .project.status == "started")) | length) == 4
  and (map(select(.type == "project" and (.project.status == "passed" or .project.status == "failed"))) | length) == 4
  and (map(select(.type == "result")) | length) == 1
  and (map(select(.type == "result"))[0] |
    .success == false
    and .exit_code == 1
    and (.projects | length) == 4
    and .workspace_summary.total == 4
    and .workspace_summary.passed == 3
    and .workspace_summary.failed == 1
    and .workspace_summary.keep_going == true
    and ([.diagnostics[].code] | index("WORKSPACE_PROJECT_FAILED") != null)
  )
' "$tmp_root/keep-going.jsonl" >/dev/null

# 3. Fix members/b and re-run with Chinese alias --继续执行 -> succeeds with 4/4 passed
write_member "$tmp_root/members/b" "m-b" '定 值：数 为 2；言 值；'
./yanbao check --manifest-path "$tmp_root" --workspace --继续执行 --message-format json \
  > "$tmp_root/all-pass.json"
jq -e '
  .schema_version == 1
  and .type == "result"
  and .success == true
  and .exit_code == 0
  and (.projects | length) == 4
  and .workspace_summary.total == 4
  and .workspace_summary.passed == 4
  and .workspace_summary.failed == 0
  and .workspace_summary.keep_going == true
' "$tmp_root/all-pass.json" >/dev/null

printf '%s\n' "workspace keep-going tests passed"
