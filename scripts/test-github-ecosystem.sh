#!/bin/sh
set -eu

YANXU_BIN="${1:-${YANXU_BIN:-yanxu}}"
export YANXU_BIN

if ! command -v python3 >/dev/null 2>&1; then
  printf '%s\n' "SKIP: python3 not available for GitHub ecosystem loopback mock test"
  exit 0
fi

tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/yanbao-gh-eco.XXXXXX")"
server_pid=""
cleanup() {
  if [ -n "$server_pid" ]; then
    kill "$server_pid" 2>/dev/null || true
    wait "$server_pid" 2>/dev/null || true
  fi
  rm -rf "$tmp_root"
}
trap cleanup EXIT INT TERM

port_file="$tmp_root/mock-gh.port"
state_file="$tmp_root/mock-gh-state.json"

python3 - "$port_file" "$state_file" <<'PYEOF' &
import http.server, json, pathlib, sys, urllib.parse

port_file = pathlib.Path(sys.argv[1])
state_file = pathlib.Path(sys.argv[2])
state = {
    "releases": {},
    "assets": {},
    "topics": {"alice/yanxu-demo": ["yanxu"]},
}

def save():
    state_file.write_text(json.dumps(state, ensure_ascii=False), encoding="utf-8")

COMMUNITY_INDEX = {
    "schema_version": 1,
    "generated_at": "2026-12-27T04:00:00Z",
    "official_count": 1,
    "community_count": 1,
    "total_count": 2,
    "packages": [
        {
            "tier": "official",
            "name": "yanxu-http",
            "repo": "yanxu-http",
            "full_name": "yanxulang/yanxu-http",
            "owner": "yanxulang",
            "version": "1.1.0",
            "category": "web",
            "description": "官方 HTTP 与 WebSocket 核心库",
            "install_command": "yanbao add yanxu-http --official",
            "topics": ["yanxu-package", "http"],
        },
        {
            "tier": "community",
            "name": "yanxu-redis",
            "repo": "yanxu-redis",
            "full_name": "alice/yanxu-redis",
            "owner": "alice",
            "version": "1.2.1",
            "category": "community",
            "description": "社区 Redis 异步客户端",
            "install_command": "yanbao add alice/yanxu-redis",
            "topics": ["yanxu-package", "redis"],
        },
    ],
}

class Handler(http.server.BaseHTTPRequestHandler):
    def log_message(self, fmt, *args):
        pass

    def send_json(self, code, payload):
        raw = json.dumps(payload, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(raw)))
        self.end_headers()
        self.wfile.write(raw)

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        qs = urllib.parse.parse_qs(parsed.query)

        if path == "/community-index.json":
            self.send_json(200, COMMUNITY_INDEX)
            return

        if path == "/search/repositories":
            if self.headers.get("Authorization") == "Bearer rate-limited":
                self.send_json(429, {"message": "API rate limit exceeded"})
                return
            q = qs.get("q", [""])[0]
            items = [
                {
                    "full_name": "alice/yanxu-redis",
                    "stargazers_count": 88,
                    "description": f"Live Redis match for {q}",
                    "html_url": "https://github.com/alice/yanxu-redis",
                }
            ]
            self.send_json(200, {"total_count": 1, "items": items})
            return

        if path == "/repos/alice/yanxu-redis":
            self.send_json(200, {
                "full_name": "alice/yanxu-redis",
                "default_branch": "main",
                "stargazers_count": 88,
                "description": "纯言序高速 Redis 客户端",
            })
            return

        if path == "/repos/alice/yanxu-redis/tags":
            self.send_json(200, [{"name": "v1.2.1"}, {"name": "v1.2.0"}])
            return

        if path == "/repos/alice/yanxu-redis/releases/latest":
            self.send_json(200, {
                "tag_name": "v1.2.1",
                "assets": [
                    {
                        "name": "yanxu-redis-1.2.1.yxp",
                        "browser_download_url": "https://github.com/alice/yanxu-redis/releases/download/v1.2.1/yanxu-redis-1.2.1.yxp",
                    }
                ],
            })
            return

        if path == "/raw/alice/yanxu-redis/main/%E8%A8%80%E5%BA%8F.toml":
            toml_text = (
                '[包]\n格式 = 2\n名称 = "yanxu-redis"\n版本 = "1.2.1"\n许可 = "MIT"\n'
                '[权限]\n网络 = ["127.0.0.1:6379"]\n进程 = false\n'
            ).encode("utf-8")
            self.send_response(200)
            self.send_header("Content-Type", "text/plain; charset=utf-8")
            self.send_header("Content-Length", str(len(toml_text)))
            self.end_headers()
            self.wfile.write(toml_text)
            return

        if path.startswith("/repos/alice/yanxu-demo/releases/tags/"):
            tag = path.split("/")[-1]
            if tag in state["releases"]:
                self.send_json(200, state["releases"][tag])
            else:
                self.send_json(404, {"message": "Not Found"})
            return

        if path == "/repos/alice/yanxu-demo/topics":
            self.send_json(200, {"names": state["topics"].get("alice/yanxu-demo", [])})
            return

        self.send_json(404, {"message": "Not Found"})

    def do_POST(self):
        parsed = urllib.parse.urlparse(self.path)
        path = parsed.path
        qs = urllib.parse.parse_qs(parsed.query)
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length)

        if self.headers.get("Authorization") != "Bearer gh-test-token":
            self.send_json(401, {"message": "Bad credentials"})
            return

        if path == "/repos/alice/yanxu-demo/releases":
            req = json.loads(body.decode("utf-8"))
            tag = req["tag_name"]
            port = self.server.server_address[1]
            rel = {
                "tag_name": tag,
                "html_url": f"https://github.com/alice/yanxu-demo/releases/tag/{tag}",
                "upload_url": f"http://127.0.0.1:{port}/uploads/alice/yanxu-demo/{tag}{{?name,label}}",
            }
            state["releases"][tag] = rel
            save()
            self.send_json(201, rel)
            return

        if path.startswith("/uploads/alice/yanxu-demo/"):
            name = qs.get("name", ["unnamed"])[0]
            state["assets"][name] = len(body)
            save()
            self.send_json(201, {"name": name, "size": len(body)})
            return

        self.send_json(404, {"message": "Not Found"})

    def do_PUT(self):
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length)
        if self.headers.get("Authorization") != "Bearer gh-test-token":
            self.send_json(401, {"message": "Bad credentials"})
            return
        if self.path == "/repos/alice/yanxu-demo/topics":
            req = json.loads(body.decode("utf-8"))
            state["topics"]["alice/yanxu-demo"] = req.get("names", [])
            save()
            self.send_json(200, {"names": state["topics"]["alice/yanxu-demo"]})
            return
        self.send_json(404, {"message": "Not Found"})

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
port="$(cat "$port_file")"
api_url="http://127.0.0.1:$port"
raw_url="http://127.0.0.1:$port/raw"
index_url="http://127.0.0.1:$port/community-index.json"

# 1. Static community-index search (all, keyword, official-only, limit)
./yanbao search --index-url "$index_url" --message-format json > "$tmp_root/search-all.json"
jq -e '.success == true and (.changes | length) == 2' "$tmp_root/search-all.json" >/dev/null

./yanbao search redis --index-url "$index_url" --message-format json > "$tmp_root/search-redis.json"
jq -e '.success == true and (.changes | length) == 1 and .changes[0].path == "alice/yanxu-redis"' "$tmp_root/search-redis.json" >/dev/null

./yanbao search --index-url "$index_url" --official-only --message-format json > "$tmp_root/search-official.json"
jq -e '.success == true and (.changes | length) == 1 and .changes[0].path == "yanxulang/yanxu-http"' "$tmp_root/search-official.json" >/dev/null

# 2. Live GitHub Search API + rate-limit diagnostic
./yanbao search redis --live --github-api "$api_url" --message-format json > "$tmp_root/search-live.json"
jq -e '.success == true and (.changes | length) == 1 and .changes[0].details.stars == 88' "$tmp_root/search-live.json" >/dev/null

set +e
./yanbao search redis --live --github-api "$api_url" --token "rate-limited" --message-format json > "$tmp_root/search-rl.json" 2>/dev/null
rl_rc=$?
set -e
test "$rl_rc" -eq 1
jq -e '.success == false and ([.diagnostics[].code] | index("GITHUB_RATE_LIMITED") != null)' "$tmp_root/search-rl.json" >/dev/null

# 3. yanbao info with .yxp fast-path and permissions preview + 404
YANBAO_GITHUB_RAW="$raw_url" ./yanbao info alice/yanxu-redis --github-api "$api_url" --message-format json > "$tmp_root/info-redis.json"
jq -e '
  .success == true
  and .changes[0].kind == "package_info"
  and .changes[0].details.latest_release == "v1.2.1"
  and (.changes[0].details.yxp_archive_url | endswith(".yxp"))
  and .changes[0].details.has_manifest == true
  and (.changes[0].details.permissions_preview | length) == 1
' "$tmp_root/info-redis.json" >/dev/null

set +e
./yanbao info nobody/yanxu-missing --github-api "$api_url" --message-format json > "$tmp_root/info-404.json" 2>/dev/null
nf_rc=$?
set -e
test "$nf_rc" -eq 1
jq -e '.success == false and ([.diagnostics[].code] | index("PACKAGE_NOT_FOUND") != null)' "$tmp_root/info-404.json" >/dev/null

# 4. yanbao publish --github (dry-run, missing token, live publish + asset upload + topic tagging + duplicate reject)
demo_pkg="$tmp_root/yanxu-demo"
mkdir -p "$demo_pkg/src"
cat > "$demo_pkg/言序.toml" <<'EOF'
[包]
格式 = 2
名称 = "yanxu-demo"
版本 = "1.0.0"
许可 = "MIT"
言序 = ">=1.5.0"
入口 = "src/主.yx"

[导出]
默认 = "src/主.yx"

[依赖]
EOF
printf '%s\n' '公 法 答（）：数 则 归 42；终' > "$demo_pkg/src/主.yx"

./yanbao publish --github --repo alice/yanxu-demo --manifest-path "$demo_pkg" --dry-run --message-format json > "$tmp_root/pub-gh-dry.json"
jq -e '.success == true and ([.changes[].kind] | index("publish_dry_run") != null)' "$tmp_root/pub-gh-dry.json" >/dev/null

set +e
GITHUB_TOKEN="" GH_TOKEN="" YANBAO_REGISTRY_TOKEN="" ./yanbao publish --github --repo alice/yanxu-demo --github-api "$api_url" --manifest-path "$demo_pkg" --message-format json > "$tmp_root/pub-gh-notok.json" 2>/dev/null
notok_rc=$?
set -e
test "$notok_rc" -eq 1
jq -e '.success == false and ([.diagnostics[].code] | index("GITHUB_TOKEN_REQUIRED") != null)' "$tmp_root/pub-gh-notok.json" >/dev/null

GITHUB_TOKEN="gh-test-token" ./yanbao publish --github --repo alice/yanxu-demo --github-api "$api_url" --manifest-path "$demo_pkg" --message-format json > "$tmp_root/pub-gh-live.json"
jq -e '
  .success == true
  and (.artifacts | length) == 1
  and .artifacts[0].kind == "github_release_package"
  and .artifacts[0].details.topic_tagged == true
  and ([.changes[].kind] | index("package_published") != null)
' "$tmp_root/pub-gh-live.json" >/dev/null

jq -e '
  .assets["yanxu-demo-1.0.0.yxp"] > 0
  and .assets["yanxu-demo-1.0.0.yxp.sha256"] > 0
  and (.topics["alice/yanxu-demo"] | index("yanxu-package") != null)
' "$state_file" >/dev/null

# Duplicate release must fail closed with PUBLISH_VERSION_EXISTS
set +e
GITHUB_TOKEN="gh-test-token" ./yanbao publish --github --repo alice/yanxu-demo --github-api "$api_url" --manifest-path "$demo_pkg" --message-format json > "$tmp_root/pub-gh-dup.json" 2>/dev/null
dup_rc=$?
set -e
test "$dup_rc" -eq 1
jq -e '.success == false and ([.diagnostics[].code] | index("PUBLISH_VERSION_EXISTS") != null)' "$tmp_root/pub-gh-dup.json" >/dev/null

printf '%s\n' "GitHub-as-Server ecosystem tests (search, info, publish --github) passed"
