#!/bin/sh
set -eu

YANXU_BIN="${1:-${YANXU_BIN:-yanxu}}"
export YANXU_BIN

tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/yanbao-m3-e2e.XXXXXX")"
cleanup() {
  rm -rf "$tmp_root"
}
trap cleanup EXIT INT TERM

write_pkg() {
  dir="$1"
  name="$2"
  ver="$3"
  deps="$4"
  source="$5"
  mkdir -p "$dir/src"
  cat > "$dir/言序.toml" <<EOF
[包]
格式 = 2
名称 = "$name"
版本 = "$ver"
许可 = "MIT"
言序 = ">=1.1.12"
入口 = "src/主.yx"

[导出]
默认 = "src/主.yx"

[依赖]
$deps
EOF
  printf '%s\n' "$source" > "$dir/src/主.yx"
}

# 1. Workspace controlled concurrency (-j/--jobs/--并发 + YANBAO_JOBS) & topological wave ordering
wave_ws="$tmp_root/wave-ws"
mkdir -p "$wave_ws/src"
cat > "$wave_ws/言序.toml" <<'EOF'
[包]
格式 = 2
名称 = "wave-root"
版本 = "0.1.0"
许可 = "MIT"
言序 = ">=1.1.12"
入口 = "src/主.yx"

[依赖]

[工作区]
成员 = ["members/app", "members/mid", "members/base"]
EOF
printf '%s\n' '言 0；' > "$wave_ws/src/主.yx"
write_pkg "$wave_ws/members/base" "wave-base" "1.0.0" "" '公 法 基值（）：数 则 归 10；终'
write_pkg "$wave_ws/members/mid" "wave-mid" "1.0.0" '底 = { 路径 = "../base", 包 = "wave-base" }' '引「包:底」为 底；公 法 中值（）：数 则 归 （底.基值（） 加 5）；终'
write_pkg "$wave_ws/members/app" "wave-app" "1.0.0" '中 = { 路径 = "../mid", 包 = "wave-mid" }' '引「包:中」为 中；言 中.中值（）；'

./yanbao check --manifest-path "$wave_ws" --workspace -j 4 --message-format json-lines \
  > "$tmp_root/wave-j4.jsonl"

jq -s -e '
  (map(select(.type == "result")) | length) == 1
  and (map(select(.type == "project" and .project.status == "passed")) | length) == 4
  and (map(select(.type == "result"))[0] |
    .success == true
    and .exit_code == 0
    and .workspace_summary.total == 4
    and .workspace_summary.passed == 4
    and .workspace_summary.failed == 0
    and .workspace_summary.jobs == 4
    and .workspace_summary.effective_jobs == 4
    and .workspace_summary.waves == 3
    and (.projects[0].wave == 1)
    and (.projects[1].wave == 1)
    and (.projects[1].path | endswith("/members/base"))
    and (.projects[2].wave == 2)
    and (.projects[2].path | endswith("/members/mid"))
    and (.projects[3].wave == 3)
    and (.projects[3].path | endswith("/members/app"))
  )
' "$tmp_root/wave-j4.jsonl" >/dev/null

# YANBAO_JOBS fallback and CLI override (--并发 overrides YANBAO_JOBS)
YANBAO_JOBS=8 ./yanbao check --manifest-path "$wave_ws" --workspace --message-format json \
  > "$tmp_root/wave-env.json"
jq -e '
  .success == true
  and .workspace_summary.jobs == 8
  and .workspace_summary.effective_jobs == 4
  and .workspace_summary.waves == 3
' "$tmp_root/wave-env.json" >/dev/null

YANBAO_JOBS=8 ./yanbao check --manifest-path "$wave_ws" --workspace --并发 2 --message-format json \
  > "$tmp_root/wave-override.json"
jq -e '
  .success == true
  and .workspace_summary.jobs == 2
  and .workspace_summary.effective_jobs == 2
  and .workspace_summary.waves == 3
' "$tmp_root/wave-override.json" >/dev/null

# Deterministic project execution sequence across different -j values
jq -c '[.projects[] | {path, wave, status}]' "$tmp_root/wave-env.json" > "$tmp_root/seq-env.json"
jq -c '[.projects[] | {path, wave, status}]' "$tmp_root/wave-override.json" > "$tmp_root/seq-override.json"
cmp "$tmp_root/seq-env.json" "$tmp_root/seq-override.json"

# Invalid -j / YANBAO_JOBS -> CLI009, duplicate aliases -> CLI004
set +e
./yanbao check --manifest-path "$wave_ws" --workspace -j 0 --message-format json > "$tmp_root/bad-j.json" 2>/dev/null
bad_j_rc=$?
./yanbao check --manifest-path "$wave_ws" --workspace -j 2 --jobs 4 --message-format json > "$tmp_root/dup-j.json" 2>/dev/null
dup_j_rc=$?
set -e
test "$bad_j_rc" -eq 1
test "$dup_j_rc" -eq 1
jq -e '.success == false and ([.diagnostics[].code] | index("CLI009") != null)' "$tmp_root/bad-j.json" >/dev/null
jq -e '.success == false and ([.diagnostics[].code] | index("CLI004") != null)' "$tmp_root/dup-j.json" >/dev/null

# 2. Local/test registry publish & yank closed loop (+ offline vendor + audit verification)
reg_dir="$tmp_root/local-registry"
pub_lib="$tmp_root/demo-pub"
write_pkg "$pub_lib" "demo-pub" "1.0.0" "" '公 法 回答（）：数 则 归 42；终'

# Dry-run must succeed without writing into registry
./yanbao publish --manifest-path "$pub_lib" --registry "$reg_dir" --dry-run --message-format json \
  > "$tmp_root/pub-dry.json"
jq -e '
  .success == true
  and ([.changes[].kind] | index("publish_dry_run") != null)
' "$tmp_root/pub-dry.json" >/dev/null
test ! -e "$reg_dir/demo-pub/index.json"

# Remote HTTP/HTTPS publish must fail closed with PUBLISH_REGISTRY_UNSUPPORTED
set +e
./yanbao publish --manifest-path "$pub_lib" --registry "https://registry.example.invalid/v1" --message-format json \
  > "$tmp_root/pub-remote.json" 2>/dev/null
remote_rc=$?
set -e
test "$remote_rc" -eq 1
jq -e '.success == false and ([.diagnostics[].code] | index("PUBLISH_REGISTRY_UNSUPPORTED") != null)' \
  "$tmp_root/pub-remote.json" >/dev/null

# Real local publish
./yanbao publish --manifest-path "$pub_lib" --registry "$reg_dir" --message-format json \
  > "$tmp_root/pub-real.json"
jq -e '
  .success == true
  and (.artifacts | length) == 1
  and .artifacts[0].kind == "registry_package"
  and (.artifacts[0].checksum | test("^[0-9a-f]{64}$"))
  and ([.changes[].kind] | index("package_published") != null)
' "$tmp_root/pub-real.json" >/dev/null

test -f "$reg_dir/demo-pub/index.json"
test -f "$reg_dir/demo-pub/1.0.0/言序.toml"
test -f "$reg_dir/demo-pub/archives/demo-pub-1.0.0.yxp"
jq -e '
  (.versions | length) == 1
  and .versions[0].version == "1.0.0"
  and .versions[0].url == "archives/demo-pub-1.0.0.yxp"
  and (.versions[0].checksum | test("^[0-9a-f]{64}$"))
  and .versions[0].yanked == false
  and (.versions[0].vulnerabilities | length) == 0
' "$reg_dir/demo-pub/index.json" >/dev/null

# Re-publishing same version must fail with PUBLISH_VERSION_EXISTS
set +e
./yanbao publish --manifest-path "$pub_lib" --registry "$reg_dir" --message-format json \
  > "$tmp_root/pub-dup.json" 2>/dev/null
dup_pub_rc=$?
set -e
test "$dup_pub_rc" -eq 1
jq -e '.success == false and ([.diagnostics[].code] | index("PUBLISH_VERSION_EXISTS") != null)' \
  "$tmp_root/pub-dup.json" >/dev/null

# Consumer adds from published local registry -> check -> vendor -> offline install -> check
consumer="$tmp_root/consumer"
write_pkg "$consumer" "demo-consumer" "0.1.0" "" '引「包:demo-pub」为 库；言 库.回答（）；'

./yanbao add demo-pub --manifest-path "$consumer" --registry "file://$reg_dir" --version "^1.0" --message-format json \
  > "$tmp_root/add.json"
jq -e '.success == true' "$tmp_root/add.json" >/dev/null

./yanbao check --manifest-path "$consumer" --message-format json > "$tmp_root/check1.json"
jq -e '.success == true' "$tmp_root/check1.json" >/dev/null

./yanbao vendor --manifest-path "$consumer" --message-format json > "$tmp_root/vendor.json"
jq -e '.success == true and (.artifacts | length) >= 1' "$tmp_root/vendor.json" >/dev/null

./yanbao install --manifest-path "$consumer" --offline --message-format json > "$tmp_root/offline.json"
jq -e '.success == true' "$tmp_root/offline.json" >/dev/null

# Audit on published package (when toolchain exposes Schema 1 audit capabilities)
has_audit_caps="$("$YANXU_BIN" package protocol '{"protocol_version":1,"operation":"handshake"}' | jq -r '(.result.operation_capabilities.audit != null)')"
if [ "$has_audit_caps" = "true" ]; then
  ./yanbao audit --manifest-path "$consumer" --deny-level medium --message-format json > "$tmp_root/audit-clean.json"
  jq -e '.success == true and ([.diagnostics[]] | length) == 0' "$tmp_root/audit-clean.json" >/dev/null
fi

# Yank dry-run leaves index untouched
./yanbao yank demo-pub --version 1.0.0 --registry "$reg_dir" --dry-run --message-format json > "$tmp_root/yank-dry.json"
jq -e '.success == true and ([.changes[].kind] | index("yank_dry_run") != null)' "$tmp_root/yank-dry.json" >/dev/null
jq -e '.versions[0].yanked == false' "$reg_dir/demo-pub/index.json" >/dev/null

# Real yank marks yanked=true and preserves checksum & vulnerabilities
./yanbao yank demo-pub --version 1.0.0 --registry "$reg_dir" --reason "安全回归测试" --message-format json > "$tmp_root/yank-real.json"
jq -e '.success == true and ([.changes[].kind] | index("package_yanked") != null)' "$tmp_root/yank-real.json" >/dev/null
jq -e '.versions[0].yanked == true and (.versions[0].vulnerabilities | length) == 0' "$reg_dir/demo-pub/index.json" >/dev/null

if [ "$has_audit_caps" = "true" ]; then
  # Fresh unpinned consumer cannot resolve yanked-only version (supported on yanxu >= 1.1.20)
  fresh_consumer="$tmp_root/fresh-consumer"
  write_pkg "$fresh_consumer" "fresh-consumer" "0.1.0" "" '引「包:demo-pub」为 库；言 库.回答（）；'
  set +e
  ./yanbao add demo-pub --manifest-path "$fresh_consumer" --registry "file://$reg_dir" --version "^1.0" --message-format json \
    > "$tmp_root/add-yanked.json" 2>/dev/null
  yanked_add_rc=$?
  set -e
  test "$yanked_add_rc" -eq 1
  jq -e '.success == false' "$tmp_root/add-yanked.json" >/dev/null

  set +e
  ./yanbao audit --manifest-path "$consumer" --deny-level medium --message-format json > "$tmp_root/audit-yanked.json" 2>/dev/null
  audit_yanked_rc=$?
  set -e
  test "$audit_yanked_rc" -eq 1
  jq -e '.success == false and ([.diagnostics[].code] | index("AUDIT_YANKED") != null) and ([.diagnostics[].code] | index("AUDIT_DENIED") != null)' \
    "$tmp_root/audit-yanked.json" >/dev/null
fi

# Unyank (--undo) restores yanked=false and audit passes again
./yanbao yank demo-pub --version 1.0.0 --registry "file://$reg_dir" --undo --message-format json > "$tmp_root/unyank.json"
jq -e '.success == true and ([.changes[].kind] | index("package_unyanked") != null)' "$tmp_root/unyank.json" >/dev/null
jq -e '.versions[0].yanked == false' "$reg_dir/demo-pub/index.json" >/dev/null

if [ "$has_audit_caps" = "true" ]; then
  ./yanbao audit --manifest-path "$consumer" --deny-level medium --message-format json > "$tmp_root/audit-restored.json"
  jq -e '.success == true and ([.diagnostics[]] | length) == 0' "$tmp_root/audit-restored.json" >/dev/null
fi

# Workspace batch publish
pub_ws="$tmp_root/pub-ws"
mkdir -p "$pub_ws/src"
cat > "$pub_ws/言序.toml" <<'EOF'
[包]
格式 = 2
名称 = "pub-ws-root"
版本 = "0.1.0"
许可 = "MIT"
言序 = ">=1.1.12"
入口 = "src/主.yx"

[依赖]

[工作区]
成员 = ["members/pkg-a", "members/pkg-b"]
EOF
printf '%s\n' '言 0；' > "$pub_ws/src/主.yx"
write_pkg "$pub_ws/members/pkg-a" "pkg-a" "1.0.0" "" '公 法 甲（）：数 则 归 1；终'
write_pkg "$pub_ws/members/pkg-b" "pkg-b" "1.0.0" "" '公 法 乙（）：数 则 归 2；终'

./yanbao publish --manifest-path "$pub_ws" --workspace --member pkg-a --member pkg-b --registry "$reg_dir" -j 2 --message-format json \
  > "$tmp_root/ws-pub.json"
jq -e '
  .success == true
  and .workspace_summary.total == 2
  and .workspace_summary.passed == 2
  and .workspace_summary.jobs == 2
  and (.artifacts | length) == 2
' "$tmp_root/ws-pub.json" >/dev/null
test -f "$reg_dir/pkg-a/index.json"
test -f "$reg_dir/pkg-b/index.json"

# 3. Unified workspace lockfile generation on workspace install
./yanbao install --manifest-path "$wave_ws" --workspace -j 2 --message-format json \
  > "$tmp_root/ws-install.json"
jq -e '
  .success == true
  and ([.changes[].kind] | index("workspace_lock_updated") != null)
' "$tmp_root/ws-install.json" >/dev/null
test -f "$wave_ws/言序.workspace.lock"
jq -e '
  .schema_version == 1
  and (.generator | startswith("yanbao "))
  and (.members | length) == 4
  and all(.members[]; (.lock_sha256 | test("^[0-9a-f]{64}$")))
' "$wave_ws/言序.workspace.lock" >/dev/null

# 4. Authenticated remote HTTP/HTTPS registry publish & yank E2E (loopback mock server)
if command -v python3 >/dev/null 2>&1; then
  set +e
  ./yanbao publish --manifest-path "$pub_lib" --registry "http://example.invalid" --token "tok-1" --message-format json \
    > "$tmp_root/pub-insecure.json" 2>/dev/null
  insecure_rc=$?
  set -e
  test "$insecure_rc" -eq 1
  jq -e '.success == false and ([.diagnostics[].code] | index("PUBLISH_REGISTRY_INSECURE") != null)' "$tmp_root/pub-insecure.json" >/dev/null

  port_file="$tmp_root/mock-reg.port"
  state_file="$tmp_root/mock-reg.json"
  python3 - "$port_file" "$state_file" <<'PYEOF' &
import http.server, json, sys, pathlib

port_file = pathlib.Path(sys.argv[1])
state_file = pathlib.Path(sys.argv[2])
packages = {}

def save():
    state_file.write_text(json.dumps(packages), encoding="utf-8")

class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass
    def check_auth(self):
        if self.headers.get("Authorization") != "Bearer test-secret-token":
            self.send_response(401)
            self.end_headers()
            self.wfile.write(b"unauthorized")
            return False
        return True
    def do_PUT(self):
        if not self.check_auth():
            return
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length)
        if not self.path.startswith("/api/v1/packages/"):
            self.send_response(404)
            self.end_headers()
            return
        key = self.path[len("/api/v1/packages/"):]
        if key in packages:
            self.send_response(409)
            self.end_headers()
            self.wfile.write(b"exists")
            return
        packages[key] = {
            "bytes": len(body),
            "checksum": self.headers.get("X-Yanxu-Checksum", ""),
            "yanked": False,
            "reason": "",
        }
        save()
        self.send_response(201)
        self.end_headers()
        self.wfile.write(b'{"ok":true}')
    def do_POST(self):
        if not self.check_auth():
            return
        length = int(self.headers.get("Content-Length", "0"))
        payload = json.loads(self.rfile.read(length).decode("utf-8"))
        if self.path.endswith("/yank"):
            key = self.path[len("/api/v1/packages/"):-len("/yank")]
            target = True
        elif self.path.endswith("/unyank"):
            key = self.path[len("/api/v1/packages/"):-len("/unyank")]
            target = False
        else:
            self.send_response(404)
            self.end_headers()
            return
        if key not in packages:
            self.send_response(404)
            self.end_headers()
            self.wfile.write(b"not found")
            return
        packages[key]["yanked"] = target
        packages[key]["reason"] = payload.get("reason", "")
        save()
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b'{"ok":true}')

server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
port_file.write_text(str(server.server_address[1]), encoding="utf-8")
server.serve_forever()
PYEOF
  server_pid=$!
  i=0
  while [ ! -s "$port_file" ] && [ "$i" -lt 50 ]; do
    sleep 0.1
    i=$((i + 1))
  done
  reg_port="$(cat "$port_file")"
  reg_url="http://127.0.0.1:$reg_port"

  ./yanbao publish --manifest-path "$pub_lib" --registry "$reg_url" --token "test-secret-token" --dry-run --message-format json \
    > "$tmp_root/remote-pub-dry.json"
  jq -e '.success == true and ([.changes[].kind] | index("publish_dry_run") != null)' "$tmp_root/remote-pub-dry.json" >/dev/null

  ./yanbao publish --manifest-path "$pub_lib" --registry "$reg_url" --token "test-secret-token" --message-format json \
    > "$tmp_root/remote-pub.json"
  jq -e '.success == true and ([.changes[].kind] | index("package_published") != null) and (.artifacts | length) == 1' "$tmp_root/remote-pub.json" >/dev/null
  jq -e '."demo-pub/1.0.0".bytes > 0 and ."demo-pub/1.0.0".yanked == false' "$state_file" >/dev/null

  set +e
  ./yanbao publish --manifest-path "$pub_lib" --registry "$reg_url" --token "test-secret-token" --message-format json \
    > "$tmp_root/remote-pub-dup.json" 2>/dev/null
  dup_remote_rc=$?
  set -e
  test "$dup_remote_rc" -eq 1
  jq -e '.success == false and ([.diagnostics[].code] | index("PUBLISH_VERSION_EXISTS") != null)' "$tmp_root/remote-pub-dup.json" >/dev/null

  YANBAO_REGISTRY_TOKEN="test-secret-token" ./yanbao yank demo-pub --version 1.0.0 --registry "$reg_url" --reason "远程安全测试" --message-format json \
    > "$tmp_root/remote-yank.json"
  jq -e '.success == true and ([.changes[].kind] | index("package_yanked") != null)' "$tmp_root/remote-yank.json" >/dev/null
  jq -e '."demo-pub/1.0.0".yanked == true' "$state_file" >/dev/null

  YANBAO_REGISTRY_TOKEN="test-secret-token" ./yanbao yank demo-pub --version 1.0.0 --registry "$reg_url" --undo --message-format json \
    > "$tmp_root/remote-unyank.json"
  jq -e '.success == true and ([.changes[].kind] | index("package_unyanked") != null)' "$tmp_root/remote-unyank.json" >/dev/null
  jq -e '."demo-pub/1.0.0".yanked == false' "$state_file" >/dev/null

  kill "$server_pid" 2>/dev/null || true
  wait "$server_pid" 2>/dev/null || true
fi

printf '%s\n' "M3/1.0 workspace parallel concurrency, unified workspace lockfile, and registry publish/yank tests passed"
