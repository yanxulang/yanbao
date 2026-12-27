#!/bin/sh
set -eu

YANXU_BIN="${1:-${YANXU_BIN:-yanxu}}"
export YANXU_BIN

tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/yanbao-ws-lifecycle.XXXXXX")"
cleanup() {
  rm -rf "$tmp_root"
}
trap cleanup EXIT INT TERM

# Thin counting wrapper around YANXU_BIN to assert workspace/inspect subprocess caching
wrapper="$tmp_root/yanxu-counter.sh"
op_log="$tmp_root/ops.log"
cat > "$wrapper" <<EOF
#!/bin/sh
set -eu
if [ "\${1:-}" = "package" ] && [ "\${2:-}" = "protocol" ]; then
  if [ "\${3:-}" = "--stdin" ]; then
    payload="\$(cat)"
    case "\$payload" in
      *'"operation":"workspace"'*) printf '%s\n' workspace >> "$op_log" ;;
      *'"operation":"inspect"'*) printf '%s\n' inspect >> "$op_log" ;;
    esac
    printf '%s' "\$payload" | "$YANXU_BIN" "\$@"
    exit \$?
  fi
  case "\${3:-}" in
    *'"operation":"workspace"'*) printf '%s\n' workspace >> "$op_log" ;;
    *'"operation":"inspect"'*) printf '%s\n' inspect >> "$op_log" ;;
  esac
fi
exec "$YANXU_BIN" "\$@"
EOF
chmod +x "$wrapper"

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
许可 = "MIT"
言序 = ">=1.1.12"
入口 = "src/主.yx"

[依赖]
EOF
  printf '%s\n' "$source" > "$dir/src/主.yx"
}

# 1. 105-member large workspace stress + in-process metadata cache regression
large_ws="$tmp_root/large-ws"
mkdir -p "$large_ws/src"
printf '%s\n' '言 0；' > "$large_ws/src/主.yx"

members_json=""
i=1
while [ "$i" -le 105 ]; do
  num="$(printf '%03d' "$i")"
  write_member "$large_ws/members/p$num" "m-$num" "定 值：数 为 $i；言 值；"
  if [ -n "$members_json" ]; then
    members_json="$members_json, \"members/p$num\""
  else
    members_json="\"members/p$num\""
  fi
  i=$((i + 1))
done

cat > "$large_ws/言序.toml" <<EOF
[包]
格式 = 2
名称 = "large-ws-root"
版本 = "0.1.0"
许可 = "MIT"
言序 = ">=1.1.12"
入口 = "src/主.yx"

[依赖]

[工作区]
成员 = [$members_json]
EOF

: > "$op_log"
YANXU_BIN="$wrapper" ./yanbao check --manifest-path "$large_ws" --workspace --message-format json \
  > "$tmp_root/large-check.json"

jq -e '
  .schema_version == 1
  and .type == "result"
  and .success == true
  and .exit_code == 0
  and (.projects | length) == 106
  and .workspace_summary.total == 106
  and .workspace_summary.passed == 106
  and .workspace_summary.failed == 0
' "$tmp_root/large-check.json" >/dev/null

ws_calls="$(awk '$0 == "workspace" { c += 1 } END { print c + 0 }' "$op_log")"
inspect_calls="$(awk '$0 == "inspect" { c += 1 } END { print c + 0 }' "$op_log")"
test "$ws_calls" -eq 1
test "$inspect_calls" -eq 0

# 2. Repeatable --member / --成员 filtering, deduplication, and error diagnostics
: > "$op_log"
YANXU_BIN="$wrapper" ./yanbao check --manifest-path "$large_ws" --workspace \
  --member m-001 --成员 members/p002 --member ./members/p001 --message-format json \
  > "$tmp_root/member-filter.json"

jq -e '
  .success == true
  and (.projects | length) == 2
  and .workspace_summary.total == 2
  and .workspace_summary.passed == 2
  and .workspace_summary.failed == 0
' "$tmp_root/member-filter.json" >/dev/null

ws_calls_filter="$(awk '$0 == "workspace" { c += 1 } END { print c + 0 }' "$op_log")"
inspect_calls_filter="$(awk '$0 == "inspect" { c += 1 } END { print c + 0 }' "$op_log")"
test "$ws_calls_filter" -eq 1
test "$inspect_calls_filter" -eq 0

set +e
./yanbao check --manifest-path "$large_ws" --workspace --member does-not-exist --message-format json \
  > "$tmp_root/member-missing.json" 2> "$tmp_root/member-missing.err"
missing_status=$?
set -e
test "$missing_status" -eq 1
jq -e '.success == false and ([.diagnostics[].code] | index("WORKSPACE_MEMBER_NOT_FOUND") != null)' \
  "$tmp_root/member-missing.json" >/dev/null

set +e
./yanbao check --manifest-path "$large_ws" --member m-001 --message-format json \
  > "$tmp_root/member-no-ws.json" 2> "$tmp_root/member-no-ws.err"
no_ws_status=$?
set -e
test "$no_ws_status" -eq 1
jq -e '.success == false and ([.diagnostics[].code] | index("CLI004") != null)' \
  "$tmp_root/member-no-ws.json" >/dev/null

# 3. Full workspace batch commands: install, doctor, outdated, pack, vendor, clean
small_ws="$tmp_root/small-ws"
mkdir -p "$small_ws/src"
printf '%s\n' '言 0；' > "$small_ws/src/主.yx"
cat > "$small_ws/言序.toml" <<'EOF'
[包]
格式 = 2
名称 = "small-ws-root"
版本 = "0.1.0"
许可 = "MIT"
言序 = ">=1.1.12"
入口 = "src/主.yx"

[依赖]

[工作区]
成员 = ["members/alpha", "members/beta"]
EOF
write_member "$small_ws/members/alpha" "alpha" '公 法 值（）：数 则 归 1；终'
write_member "$small_ws/members/beta" "beta" '公 法 值（）：数 则 归 2；终'

for cmd in install doctor outdated vendor clean; do
  ./yanbao "$cmd" --manifest-path "$small_ws" --workspace --message-format json \
    > "$tmp_root/ws-$cmd.json"
  jq -e '
    .success == true
    and (.projects | length) == 3
    and .workspace_summary.total == 3
    and .workspace_summary.passed == 3
    and .workspace_summary.failed == 0
  ' "$tmp_root/ws-$cmd.json" >/dev/null
done

./yanbao pack --manifest-path "$small_ws" --workspace --member alpha --member beta --message-format json \
  > "$tmp_root/ws-pack.json"
jq -e '
  .success == true
  and (.projects | length) == 2
  and .workspace_summary.total == 2
  and .workspace_summary.passed == 2
  and .workspace_summary.failed == 0
  and (.artifacts | length) == 2
' "$tmp_root/ws-pack.json" >/dev/null

# 4. Closed-loop deterministic pack -> local file:// registry -> add -> vendor -> offline -> yanked/vuln audit
lib_dir="$tmp_root/demo-lib"
mkdir -p "$lib_dir/src"
cat > "$lib_dir/言序.toml" <<'EOF'
[包]
格式 = 2
名称 = "demo-lib"
版本 = "1.0.0"
许可 = "MIT"
言序 = ">=1.1.12"
入口 = "src/主.yx"

[导出]
默认 = "src/主.yx"

[依赖]
EOF
printf '%s\n' '公 法 答（）：数 则 归 42；终' > "$lib_dir/src/主.yx"

./yanbao pack --manifest-path "$lib_dir" -o "$tmp_root/pack1.tar.gz" --message-format json > "$tmp_root/pack1.json"
./yanbao pack --manifest-path "$lib_dir" -o "$tmp_root/pack2.tar.gz" --message-format json > "$tmp_root/pack2.json"
cmp "$tmp_root/pack1.tar.gz" "$tmp_root/pack2.tar.gz"
lib_sha="$(jq -r '.artifacts[0].checksum' "$tmp_root/pack1.json")"
lib_sha2="$(jq -r '.artifacts[0].checksum' "$tmp_root/pack2.json")"
test -n "$lib_sha"
test "$lib_sha" != "null"
test "$lib_sha" = "$lib_sha2"

reg_dir="$tmp_root/registry"
mkdir -p "$reg_dir/demo-lib/1.0.0"
tar -xzf "$tmp_root/pack1.tar.gz" --strip-components=1 -C "$reg_dir/demo-lib/1.0.0"
cp "$tmp_root/pack1.tar.gz" "$reg_dir/demo-lib/demo-lib-1.0.0.tar.gz"
cat > "$reg_dir/demo-lib/index.json" <<EOF
{
  "versions": [
    {
      "version": "1.0.0",
      "url": "file://$reg_dir/demo-lib/demo-lib-1.0.0.tar.gz",
      "checksum": "$lib_sha",
      "yanked": false
    }
  ]
}
EOF

app_ws="$tmp_root/app-ws"
mkdir -p "$app_ws/src" "$app_ws/members/clean-app/src" "$app_ws/members/reg-app/src"
cat > "$app_ws/言序.toml" <<'EOF'
[包]
格式 = 2
名称 = "supply-ws"
版本 = "0.1.0"
许可 = "MIT"
言序 = ">=1.1.12"
入口 = "src/主.yx"

[依赖]

[工作区]
成员 = ["members/clean-app", "members/reg-app"]
EOF
printf '%s\n' '言 0；' > "$app_ws/src/主.yx"

cat > "$app_ws/members/clean-app/言序.toml" <<'EOF'
[包]
格式 = 2
名称 = "clean-app"
版本 = "0.1.0"
许可 = "MIT"
言序 = ">=1.1.12"
入口 = "src/主.yx"

[依赖]
EOF
printf '%s\n' '言 1；' > "$app_ws/members/clean-app/src/主.yx"

cat > "$app_ws/members/reg-app/言序.toml" <<'EOF'
[包]
格式 = 2
名称 = "reg-app"
版本 = "0.1.0"
许可 = "MIT"
言序 = ">=1.1.12"
入口 = "src/主.yx"

[依赖]
EOF
printf '%s\n' '引「包:demo-lib」为 库；言 库.答（）；' > "$app_ws/members/reg-app/src/主.yx"

./yanbao add demo-lib --manifest-path "$app_ws/members/reg-app" \
  --registry "file://$reg_dir" --version "^1.0" --message-format json > "$tmp_root/add.json"
jq -e '.success == true' "$tmp_root/add.json" >/dev/null

./yanbao check --manifest-path "$app_ws/members/reg-app" --message-format json > "$tmp_root/reg-check.json"
jq -e '.success == true' "$tmp_root/reg-check.json" >/dev/null

./yanbao vendor --manifest-path "$app_ws/members/reg-app" --message-format json > "$tmp_root/reg-vendor.json"
jq -e '.success == true and (.artifacts | length) >= 1' "$tmp_root/reg-vendor.json" >/dev/null

# Offline reproducibility after vendor (works with --offline)
./yanbao install --manifest-path "$app_ws/members/reg-app" --offline --message-format json > "$tmp_root/reg-offline.json"
jq -e '.success == true' "$tmp_root/reg-offline.json" >/dev/null
./yanbao check --manifest-path "$app_ws/members/reg-app" --message-format json > "$tmp_root/reg-offline-check.json"
jq -e '.success == true' "$tmp_root/reg-offline-check.json" >/dev/null

# Mark demo-lib 1.0.0 yanked + vulnerable in registry and verify audit
cat > "$reg_dir/demo-lib/index.json" <<EOF
{
  "versions": [
    {
      "version": "1.0.0",
      "url": "file://$reg_dir/demo-lib/demo-lib-1.0.0.tar.gz",
      "checksum": "$lib_sha",
      "yanked": true,
      "vulnerabilities": [
        {
          "id": "YXSA-2026-0001",
          "severity": "high",
          "summary": "测试高危漏洞",
          "url": "https://security.example.invalid/YXSA-2026-0001"
        }
      ]
    }
  ]
}
EOF

has_audit_caps="$("$YANXU_BIN" package protocol '{"protocol_version":1,"operation":"handshake"}' | jq -r '(.result.operation_capabilities.audit != null)')"
if [ "$has_audit_caps" = "true" ]; then
  set +e
  ./yanbao audit --manifest-path "$app_ws" --workspace --keep-going --message-format json \
    > "$tmp_root/ws-audit.json" 2> "$tmp_root/ws-audit.err"
  audit_status=$?
  set -e
  test "$audit_status" -eq 1
  jq -e '
    .success == false
    and .workspace_summary.total == 3
    and .workspace_summary.passed == 2
    and .workspace_summary.failed == 1
    and .workspace_summary.keep_going == true
    and ([.diagnostics[].code] | index("AUDIT_DENIED") != null)
    and ([.diagnostics[].code] | index("WORKSPACE_PROJECT_FAILED") != null)
  ' "$tmp_root/ws-audit.json" >/dev/null
else
  # Older toolchains (e.g. 1.1.17) must fail closed on audit handshake before touching members
  set +e
  ./yanbao audit --manifest-path "$app_ws" --workspace --message-format json \
    > "$tmp_root/ws-audit-old.json" 2> "$tmp_root/ws-audit-old.err"
  old_audit_status=$?
  set -e
  test "$old_audit_status" -eq 1
  jq -e '.success == false and ([.diagnostics[].code] | index("AUDIT_CAPABILITY_MISSING") != null)' \
    "$tmp_root/ws-audit-old.json" >/dev/null
fi

printf '%s\n' "workspace lifecycle and 105-member stress tests passed"
