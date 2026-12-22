#!/bin/sh
# verify_handbook.sh — the wand Agent Handbook's own CI gate (v1.0, wand fe83c8f).
#
# POSIX shell + stdlib python3 only. Exit 0 means every gate passed; any failed gate
# prints FAIL and the script exits non-zero.
#
#   sh ./verify_handbook.sh            all static gates; live smoke runs if wand-agent exists
#   sh ./verify_handbook.sh --no-live  static gates only (never boots an agent)
#   sh ./verify_handbook.sh --live     require the live smoke (fails if wand-agent is missing)
#
# The live smoke boots wand-agent in a temp dir under /tmp against
# recipes/headless-daemon/spawn.json patched with a throwaway workspace and a dummy
# gateway, so no LLM is called; it verifies operating == "local",
# mcp == mcp_control == mcp_org, HTTP 401 on a bad bearer, and the tools/list counts
# org == 4, observer >= 17, full >= 40; then it shuts the agent down and deletes /tmp dir.

set -u

ACCEPT=0
REQUIRE_LIVE=0
for arg in "$@"; do
  case "$arg" in
    --live) REQUIRE_LIVE=1 ;;
    --no-live) ACCEPT=1 ;;
    -h|--help)
      sed -n '2,18p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      echo "verify_handbook.sh: unknown option: $arg" >&2
      exit 2
      ;;
  esac
done

here=$(cd "$(dirname "$0")" && pwd) || exit 2
cd "$here" || exit 2

FAILED=0
PASSED=0

say_pass() { PASSED=$((PASSED + 1)); printf 'PASS  %s\n' "$1"; }
say_fail() { FAILED=$((FAILED + 1)); printf 'FAIL  %s\n' "$1"; }

# gate <label> <command...>  — stdin is passed through to the command (for heredocs)
gate() {
  label=$1; shift
  out=$(mktemp "${TMPDIR:-/tmp}/verify-gate.XXXXXX" 2>/dev/null || echo /tmp/verify-gate.$$)
  if "$@" >"$out" 2>&1; then
    say_pass "$label"
    [ -n "${gate_quiet:-}" ] || sed -n '1,8p' "$out" | sed 's/^/      /'
  else
    say_fail "$label"
    sed -n '1,30p' "$out" | sed 's/^/      /'
  fi
  rm -f "$out"
}

command -v python3 >/dev/null 2>&1 || { echo "verify_handbook.sh: python3 is required" >&2; exit 2; }

echo "== 1. manifest and paths"

gate "index.json schema and every referenced path exists" python3 - <<'PY'
import json, os, sys

path = "index.json"
try:
    with open(path, encoding="utf-8") as fh:
        idx = json.load(fh)
except Exception as e:
    print("index.json is not readable JSON: %s" % e)
    sys.exit(1)

problems = []
for field in ("schema_version", "handbook_version", "wand_version", "root", "hats", "topics", "recipes"):
    if field not in idx:
        problems.append("index.json: missing field %r" % field)
if idx.get("schema_version") != 1:
    problems.append("index.json: schema_version must be 1, got %r" % idx.get("schema_version"))
if idx.get("handbook_version") != "1.0.0":
    problems.append("index.json: handbook_version must be 1.0.0, got %r" % idx.get("handbook_version"))
if idx.get("wand_version") != "fe83c8f":
    problems.append("index.json: wand_version must be fe83c8f, got %r" % idx.get("wand_version"))

topics = idx.get("topics") or []
recipes = idx.get("recipes") or []
hats = idx.get("hats") or []
if len(topics) != 6:
    problems.append("index.json: expected 6 topics, got %d" % len(topics))
if len(recipes) != 4:
    problems.append("index.json: expected 4 recipes, got %d" % len(recipes))
if not hats:
    problems.append("index.json: no hats listed")

def walk(node, where):
    if isinstance(node, dict):
        for k, v in node.items():
            if k in ("path", "self", "root") and isinstance(v, str):
                if not os.path.isfile(v):
                    problems.append("%s: missing file %s" % (where, v))
            elif k in ("files", "related") and isinstance(v, list):
                for item in v:
                    if isinstance(item, str) and not os.path.isfile(item):
                        problems.append("%s: missing file %s" % (where, item))
            else:
                walk(v, where)
    elif isinstance(node, list):
        for item in node:
            walk(item, where)

walk(idx, "index.json")

required = [
    "HAT.md", "HANDBOOK.md", "README.md", "index.json", "verify_handbook.sh",
    "topics/mcp-and-roles.md", "topics/workflows-and-teams.md", "topics/hats-and-queries.md",
    "topics/clocks-and-daemons.md", "topics/org-caps-and-modes.md",
    "topics/troubleshooting-and-gotchas.md",
    "recipes/headless-daemon/spawn.json", "recipes/headless-daemon/README.md",
    "recipes/mcp-driver/drive_mcp.py", "recipes/mcp-driver/README.md",
    "recipes/parallel-team/workflow.txt", "recipes/parallel-team/setup_commands.json",
    "recipes/parallel-team/README.md",
    "recipes/workspace-sync-monitor/spawn.json", "recipes/workspace-sync-monitor/README.md",
]
for rel in required:
    if not os.path.isfile(rel):
        problems.append("required file missing: %s" % rel)

listed = set()
for h in hats:
    listed.add(h.get("path"))
for t in topics:
    listed.add(t.get("path"))
    for rel in (t.get("links") or {}).get("related", []):
        listed.add(rel)
for r in recipes:
    listed.add(r.get("path"))
    for rel in r.get("files", []):
        listed.add(rel)

for rel in required:
    if rel.startswith(("topics/", "recipes/")) or rel == "HAT.md":
        if rel not in listed:
            problems.append("not referenced by index.json: %s" % rel)

if problems:
    print("\n".join(problems))
    sys.exit(1)
print("index.json: schema ok, %d topics, %d recipes, every path exists" % (len(topics), len(recipes)))
PY

echo
echo "== 2. token budgets"

gate "HAT.md fenced body <= 1500 and HANDBOOK.md <= 4500 approx tokens" python3 - <<'PY'
import math, re, sys

def approx_tokens(text):
    return int(math.ceil(len(text) / 4.0))

problems = []
try:
    hat = open("HAT.md", encoding="utf-8").read()
except OSError as e:
    problems.append("HAT.md unreadable: %s" % e)
    hat = ""

blocks = re.findall(r"^```markdown\n(.*?)^```\s*$", hat, re.S | re.M)
if len(blocks) != 1:
    problems.append("HAT.md: expected exactly one ```markdown fenced block, found %d" % len(blocks))
    body = hat
else:
    body = blocks[0]
n_hat = approx_tokens(body)
if n_hat > 1500:
    problems.append("HAT.md: fenced body is %d approx tokens (budget 1500)" % n_hat)

try:
    handbook = open("HANDBOOK.md", encoding="utf-8").read()
except OSError as e:
    problems.append("HANDBOOK.md unreadable: %s" % e)
    handbook = ""
n_handbook = approx_tokens(handbook)
if n_handbook > 4500:
    problems.append("HANDBOOK.md: %d approx tokens (budget 4500)" % n_handbook)

want = [
    "topics/mcp-and-roles.md", "topics/workflows-and-teams.md", "topics/hats-and-queries.md",
    "topics/clocks-and-daemons.md", "topics/org-caps-and-modes.md",
    "topics/troubleshooting-and-gotchas.md",
    "recipes/headless-daemon/README.md", "recipes/mcp-driver/README.md",
    "recipes/parallel-team/README.md", "recipes/workspace-sync-monitor/README.md",
]
for rel in want:
    if rel not in handbook:
        problems.append("HANDBOOK.md: does not link to %s" % rel)

if problems:
    print("\n".join(problems))
    sys.exit(1)
print("HAT.md fenced body: %d approx tokens (<= 1500)" % n_hat)
print("HANDBOOK.md: %d approx tokens (<= 4500)" % n_handbook)
print("HANDBOOK.md links all 6 topics and all 4 recipes")
PY

echo
echo "== 3. relative markdown links"

gate "zero broken relative markdown links across all .md files" python3 - <<'PY'
import os, re, sys

link_re = re.compile(r"!?\[[^\]]*\]\(([^)\s]+)")
skip_schemes = ("http://", "https://", "mailto:", "#", "mcp://", "notes://")

problems = []
count = 0
for root, dirs, files in os.walk("."):
    dirs[:] = [d for d in dirs if d not in (".git", ".wand", "__pycache__")]
    for fn in files:
        if not fn.endswith(".md"):
            continue
        path = os.path.join(root, fn)
        if path.startswith("./"):
            path = path[2:]
        try:
            text = open(path, encoding="utf-8").read()
        except OSError:
            continue
        for target in link_re.findall(text):
            if target.startswith(skip_schemes):
                continue
            target = target.split("#", 1)[0]
            if not target:
                continue
            count += 1
            resolved = os.path.normpath(os.path.join(os.path.dirname(path), target))
            if not os.path.exists(resolved):
                problems.append("%s: broken link -> %s" % (path, target))

if problems:
    print("\n".join(problems))
    sys.exit(1)
print("%d relative links resolved, 0 broken" % count)
PY

echo
echo "== 4. recipe files: JSON, python, no removed switches"

for f in recipes/headless-daemon/spawn.json \
         recipes/parallel-team/setup_commands.json \
         recipes/workspace-sync-monitor/spawn.json; do
  gate "valid JSON: $f" python3 -m json.tool "$f"
done

gate "python3 -m py_compile recipes/mcp-driver/drive_mcp.py" \
  python3 -m py_compile recipes/mcp-driver/drive_mcp.py
rm -rf recipes/mcp-driver/__pycache__

# The removed switches may be named, but never recommended: any mention must sit on a
# line that says they are gone / removed / do not pass them.
gate "no removed switch (WAND_STORE, launch-backend) recommended" python3 - <<'PY'
import os, re, subprocess, sys

removed = ("WAND_STORE", "launch-backend")
negation = re.compile(r"gone|removed|no longer|do not (pass|recommend)|never (pass|recommend)|stale", re.I)

# Walk the working tree, not `git ls-files`: a document about to be added must be
# held to the same gate as one that is already tracked.
paths = []
for root, dirs, files in os.walk("."):
    dirs[:] = [d for d in dirs if d not in (".git", ".wand", "__pycache__")]
    for fn in files:
        rel = os.path.join(root, fn)
        if rel.startswith("./"):
            rel = rel[2:]
        paths.append(rel)
paths.sort()

problems = []
mentions = 0
for path in paths:
    if path in ("SPEC.md", "verify_handbook.sh"):
        continue  # the brief names them; the script is this gate itself
    if not path.endswith((".md", ".json", ".py", ".txt")):
        continue
    try:
        lines = open(path, encoding="utf-8", errors="replace").read().splitlines()
    except OSError:
        continue
    for i, line in enumerate(lines, 1):
        for word in removed:
            if word in line:
                mentions += 1
                # the verdict may be on the same line or the one that follows it
                window = " ".join(lines[i - 1:i + 2])
                if not negation.search(window):
                    problems.append("%s:%d recommends removed switch %s: %s"
                                    % (path, i, word, line.strip()[:140]))

if problems:
    print("\n".join(problems))
    sys.exit(1)
print("removed switches named %d times, each inside a do-not-pass sentence" % mentions)
PY

echo
echo "== 5. privacy"

gate "privacy: no personal home paths, no private hostname, no real tokens" python3 - <<'PY'
import os, re, subprocess, sys

problems = []

# Scan the whole working tree, tracked or not: a file about to be committed must be
# just as clean as one that already is. universal_newlines, not text=: the latter is
# Python 3.7+ and this gate runs on 3.6.
files = []
for root, dirs, fns in os.walk("."):
    dirs[:] = [d for d in dirs if d not in (".git", ".wand", "__pycache__")]
    for fn in fns:
        rel = os.path.join(root, fn)
        if rel.startswith("./"):
            rel = rel[2:]
        files.append(rel)

home_re = re.compile(r"/Users/|/home/[A-Za-z0-9._-]+/")
host_re = re.compile(r"[a-z0-9-]+\.lab\.dark\.coffee")
# a bearer-looking literal: a long opaque run of hex, or of letters+digits
secret_re = re.compile(r"\b(?=[A-Za-z0-9_-]*[0-9])[A-Za-z0-9_]{28,}\b")
hash_re = re.compile(r"\b[0-9a-f]{7,40}\b")

for path in files:
    if not path.endswith((".md", ".json", ".py", ".txt", ".sh")):
        continue
    if path in ("verify_handbook.sh",):
        continue
    try:
        text = open(path, encoding="utf-8", errors="replace").read()
    except OSError:
        continue
    for i, line in enumerate(text.splitlines(), 1):
        if path != "SPEC.md":  # the brief states the rule in prose
            if home_re.search(line):
                problems.append("%s:%d personal home path: %s" % (path, i, line.strip()[:140]))
            if host_re.search(line):
                problems.append("%s:%d private hostname: %s" % (path, i, line.strip()[:140]))
        for m in secret_re.finditer(line):
            tok = m.group(0)
            if hash_re.fullmatch(tok):
                continue  # a git commit id, fine
            if tok.startswith(("http", "127.", "nightly-", "HALE_", "WAND_")):
                continue
            if tok.endswith((".json", ".md")) or "/" in tok:
                continue
            problems.append("%s:%d token-like literal: %s" % (path, i, tok))

# The three bearer files are read at run time and must never be tracked.
try:
    tracked = set(p for p in subprocess.check_output(
        ["git", "ls-files"], universal_newlines=True,
        stderr=subprocess.DEVNULL).splitlines() if p)
except Exception:
    tracked = set()
for leak in ("token", "token.org", "token.observer"):
    for path in tracked:
        if path == leak or path.endswith("/" + leak):
            problems.append("bearer file tracked in the tree: %s" % path)

if problems:
    print("\n".join(problems))
    sys.exit(1)
print("no personal home paths, no private hostnames, no real tokens (%d files scanned)" % len(files))
PY

echo
echo "== 6. live smoke (wand-agent)"

LIVE_WANTED=0
if [ "$REQUIRE_LIVE" = 1 ]; then
  LIVE_WANTED=1
elif [ "$ACCEPT" = 0 ] && command -v wand-agent >/dev/null 2>&1; then
  LIVE_WANTED=1
fi

if [ "$LIVE_WANTED" = 0 ]; then
  echo "SKIP  live smoke (--no-live, or wand-agent not on PATH)"
else
  if ! command -v wand-agent >/dev/null 2>&1; then
    say_fail "live smoke: wand-agent is not on PATH"
  else
    TMP=$(mktemp -d "${TMPDIR:-/tmp}/wand-handbook-live.XXXXXX") || TMP=""
    if [ -z "$TMP" ]; then
      say_fail "live smoke: cannot create a temp dir"
    else
      WORK="$TMP/tree"
      AGENTS="$TMP/agents"
      XDG1="$TMP/xdg1"
      WORK2="$TMP/tree2"
      XDG2="$TMP/xdg2"
      mkdir -p "$WORK" "$AGENTS" "$XDG1/wand" "$WORK2" "$XDG2/wand" || true

      # Test recipes/headless-daemon/spawn.json verbatim except caps.goals=1 so we prove
      # the spawn record actually decoded (never silently discarded) and caps evict live.
      python3 - "$TMP" <<'PY'
import json, os, sys
tmp = sys.argv[1]
with open("recipes/headless-daemon/spawn.json", encoding="utf-8") as fh:
    cfg = json.load(fh)
cfg["settings"]["caps"]["goals"] = 1
with open(os.path.join(tmp, "spawn.json"), "w", encoding="utf-8") as fh:
    json.dump(cfg, fh, indent=2)
PY

      # Isolated XDG_CONFIG_HOME prevents writing watchtower.md into the user's ~/.config/wand/.
      # `exec` inside the subshell ensures $! is wand-agent itself.
      ( cd "$WORK" && XDG_CONFIG_HOME="$XDG1" exec wand-agent --config "$TMP/spawn.json" \
            --id handbook-smoke --agents-dir "$AGENTS" --manage >"$TMP/agent.log" 2>&1 ) &
      PID=$!

      i=0
      while [ "$i" -lt 60 ]; do
        if [ -f "$AGENTS/handbook-smoke/agent.json" ]; then break; fi
        i=$((i + 1))
        sleep 1
      done

      if [ ! -f "$AGENTS/handbook-smoke/agent.json" ]; then
        say_fail "live smoke: agent.json did not appear within 60s"
        sed -n '1,12p' "$TMP/agent.log" 2>/dev/null | sed 's/^/      /'
      else
        REC="$AGENTS/handbook-smoke/agent.json"
        gate "live: operating==local, mcp==mcp_control==mcp_org, 401 on bad bearer, tools/list org==4 observer>=17 full>=40" \
          python3 recipes/mcp-driver/drive_mcp.py smoke --record "$REC"

        gate "live: headless-daemon spawn.json decoded (hat non-empty, flow kept, caps.goals=1 eviction, observer -32005, Desk__goal objective/stop, parallel-team setup)" \
          python3 - "$REC" "$XDG1" <<'PY'
import json, os, subprocess, sys, time

rec, xdg1 = sys.argv[1], sys.argv[2]
drv = [sys.executable, "recipes/mcp-driver/drive_mcp.py"]

def run(args, expect_ok=True):
    p = subprocess.run(drv + args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, universal_newlines=True)
    if expect_ok and p.returncode != 0:
        raise AssertionError("cmd failed (%d): %s\n%s" % (p.returncode, " ".join(args), p.stdout))
    if not expect_ok and p.returncode == 0:
        raise AssertionError("expected refusal but succeeded: %s\n%s" % (" ".join(args), p.stdout))
    return p.stdout

# 1. Create session c1 and verify spawn.json decoded (watchtower hat + watchtower flow)
run(["call", "--record", rec, "--tool", "Desk__new_session", "--args", "{}"])
time.sleep(0.3)
team = run(["call", "--record", rec, "--tool", "Admin__team_show", "--args", '{"conv":"c1"}'])
assert "watchtower" in team, "watchtower hat/flow missing from Admin__team_show: " + team
assert "flows kept: none" not in team, "flows silently discarded! team_show=" + team
hat_path = os.path.join(xdg1, "wand", "hats", "watchtower.md")
if os.path.isfile(hat_path):
    body = open(hat_path, encoding="utf-8").read()
    assert "{mind}" in body, "watchtower.md hat body was empty: %r" % (body,)

# 2. Verify caps.goals=1 eviction via drive_mcp.py org-goal + observer read + observer refusal
run(["org-goal", "--record", rec, "--text", "Lower priority goal", "--pri", "3"])
time.sleep(0.25)
run(["org-goal", "--record", rec, "--text", "Higher priority goal", "--pri", "1"])
time.sleep(0.4)
st = run(["call", "--record", rec, "--bearer", "token.observer", "--tool", "Org__status", "--args", "{}"])
assert "over the cap of 1" in st, "caps.goals=1 did not evict! Org__status=" + st
ref = run(["org-goal", "--record", rec, "--bearer", "token.observer", "--text", "blocked", "--pri", "1"], expect_ok=False)
assert "-32005" in ref or "unauthorized" in ref, "expected -32005 for observer Org__goal: " + ref

# 3. Verify drive_mcp.py goal --objective and --stop
run(["goal", "--record", rec, "--conv", "c1", "--objective", "Verify handbook goal"])
time.sleep(0.2)
run(["goal", "--record", rec, "--conv", "c1", "--stop"])
run(["command", "--record", rec, "--conv", "c1", "--scope", "/", "--text", "cancel turn"])

# 4. Verify parallel-team setup_commands.json (Notes owned by @{notes}, Desk__command args shape)
setup = json.load(open("recipes/parallel-team/setup_commands.json", encoding="utf-8"))
for entry in setup["commands"]:
    assert "args" in entry and isinstance(entry["args"], dict), "entry missing args dict: %r" % (entry,)
    if entry["tool"] == "Desk__command":
        a = dict(entry["args"])
        if a.get("conv") == "<conv>":
            a["conv"] = "c1"
        run(["call", "--record", rec, "--tool", "Desk__command", "--args", json.dumps(a)])
        if a["text"].startswith("flow define "):
            assert "Notes @{notes}" in a["text"], "Notes step must be assigned to @{notes}"
print("headless-daemon decode + caps=1 eviction + observer refusal + Desk__goal + parallel-team verified")
PY
      fi

      # Also verify recipes/workspace-sync-monitor/spawn.json boots & decodes cleanly
      SYNC_CFG="$(pwd)/recipes/workspace-sync-monitor/spawn.json"
      ( cd "$WORK2" && XDG_CONFIG_HOME="$XDG2" exec wand-agent \
            --config "$SYNC_CFG" \
            --id handbook-smoke-sync --agents-dir "$AGENTS" --manage >"$TMP/agent2.log" 2>&1 ) &
      PID2=$!
      i=0
      while [ "$i" -lt 60 ]; do
        if [ -f "$AGENTS/handbook-smoke-sync/agent.json" ]; then break; fi
        i=$((i + 1))
        sleep 1
      done
      if [ ! -f "$AGENTS/handbook-smoke-sync/agent.json" ]; then
        say_fail "live smoke: workspace-sync-monitor agent.json did not appear"
      else
        REC2="$AGENTS/handbook-smoke-sync/agent.json"
        gate "live: workspace-sync-monitor spawn.json decoded (drift hat non-empty, drift flow kept)" \
          python3 - "$REC2" "$XDG2" <<'PY'
import os, subprocess, sys, time
rec2, xdg2 = sys.argv[1], sys.argv[2]
drv = [sys.executable, "recipes/mcp-driver/drive_mcp.py"]
subprocess.run(drv + ["call", "--record", rec2, "--tool", "Desk__new_session", "--args", "{}"], check=True, stdout=subprocess.PIPE)
time.sleep(0.3)
team = subprocess.check_output(drv + ["call", "--record", rec2, "--tool", "Admin__team_show", "--args", '{"conv":"c1"}'], universal_newlines=True)
assert "drift" in team and "flows kept: none" not in team, "workspace-sync-monitor failed to decode: " + team
hat_path = os.path.join(xdg2, "wand", "hats", "drift.md")
if os.path.isfile(hat_path):
    body = open(hat_path, encoding="utf-8").read()
    assert "{sync_tree}" in body, "drift.md hat body was empty: %r" % (body,)
print("workspace-sync-monitor decode + drift hat + drift flow verified")
PY
      fi

      for P in "${PID:-}" "${PID2:-}"; do
        if [ -n "$P" ]; then
          kill "$P" 2>/dev/null || true
        fi
      done
      sleep 1
      pkill -f "id handbook-smoke" 2>/dev/null || true
      i=0
      while [ "$i" -lt 5 ] && pgrep -f "id handbook-smoke" >/dev/null 2>&1; do
        i=$((i + 1)); sleep 1
      done
      pkill -9 -f "id handbook-smoke" 2>/dev/null || true

      # Everything the agent wrote lives under $WORK/$TMP/$XDG1/$XDG2, so removing $TMP cleans up.
      rm -rf "$TMP"
    fi
  fi
fi

echo
if [ "$FAILED" -ne 0 ]; then
  printf 'GATES: %d passed, %d FAILED\n' "$PASSED" "$FAILED"
  exit 1
fi
printf 'GATES: %d passed, 0 failed — ALL GATES GREEN\n' "$PASSED"
exit 0
