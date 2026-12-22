#!/usr/bin/env python3
"""drive_mcp.py — drive a running wand agent over its single role-based /mcp door.

Zero dependencies: Python 3 standard library only. Targets `wand 76b9c8d`
(nightly-2026-12-22-2-g76b9c8d), where `wand-agent` serves ONE Streamable HTTP
MCP door on loopback and admits each bearer to its own rows:

    token            the agent's own bearer: every row (~48: Desk__*, Admin__*, Org__*)
    token.org        what sits above the agent: exactly 4 rows
                     (Org__identity, Org__status, Org__goal, Org__answer)
    token.observer   18 read-only rows (Admin__events, kb, kb_search, kb_topics,
                     ledger, models, plan_show, record, rules, sessions,
                     settings_get, streams, tasks, team_show, ui_get, vault_check,
                     Org__identity, Org__status)

Commands
    agents      list registry records (agent.json) under the agents directories
    info        print one record: pid, session, operating, mcp URLs, bearer files
    tools       tools/list for a bearer (token | token.org | token.observer | file)
    call        tools/call a row by name with JSON arguments
    command     Desk__command {"conv"?, "scope": "/" or ":", "text": "..."}
    goal        Desk__goal {"conv": ..., "objective": "..."} or {"conv": ..., "stop": true}
    org-goal    Org__goal {"text": "...", "pri": 1..3} or {"drop": "G-1"} (token.org)
    tail        print / follow .wand/conversations/*.jsonl
    smoke       the handbook's assertion set: operating == local, one /mcp URL,
                HTTP 401 on a bad bearer, tools/list counts org == 4,
                observer == 17, full >= 40

Facts this driver depends on (wand 76b9c8d)
    * agent.json is the thing to wait for. The first log line is version and mode
      (`wand-agent nightly-... - LOCAL`) and is NOT a startup failure.
    * A bearer is read from the file agent.json names, never pasted in a script.
    * tools/list is filtered per bearer; an out-of-scope call comes back as
      JSON-RPC -32005; a missing or wrong bearer is refused at the HTTP layer
      with 401.
    * The door is Streamable HTTP MCP: send Accept: application/json,
      text/event-stream and read either plain JSON or SSE `data: {...}` frames.
      A server that wants a session first is handed one (initialize first).

Nothing here is a secret: the bearer lives in a file on the agent's record.
"""


import argparse
import glob
import json
import os
import socket
import sys
import time
import urllib.error
import urllib.request

VERSION = "1.0.0"
DEFAULT_TIMEOUT = 30.0

# agent.json field -> bearer purpose
BEARER_KEYS = {
    "token": "token_file",
    "token.org": "org_token_file",
    "token.observer": "observer_token_file",
}
# conventional file names inside the agent directory, if the record omits them
BEARER_FILES = {
    "token": "token",
    "token.org": "token.org",
    "token.observer": "token.observer",
}

EXAMPLES = """examples
  drive_mcp.py agents
  drive_mcp.py info --agent watchtower
  drive_mcp.py tools --agent watchtower --bearer token.org
  drive_mcp.py tools --agent watchtower --bearer token --json
  drive_mcp.py command --agent watchtower --conv c1 --scope / --text "parallel 2"
  drive_mcp.py command --agent watchtower --scope : --text "new"
  drive_mcp.py call --agent watchtower --tool Admin__events --args '{"conv": "c1", "last": 20}'
  drive_mcp.py goal --agent watchtower --conv c1 --objective "ship the handbook"
  drive_mcp.py goal --agent watchtower --conv c1 --stop
  drive_mcp.py org-goal --agent watchtower --text "keep the tree clean" --pri 1
  drive_mcp.py org-goal --agent watchtower --drop G-1
  drive_mcp.py tail --dir .wand/conversations --lines 20 --follow
  drive_mcp.py smoke --record /tmp/wand-agents/watchtower/agent.json

Exit codes: 0 ok, 1 refused / failed, 2 the tool itself said isError,
            3 no record or bad arguments.
"""


# --------------------------------------------------------------------------- errors

class DriverError(Exception):
    """Something the operator can act on."""


class McpHttpError(DriverError):
    def __init__(self, status, body="", headers=None):
        self.status = int(status or 0)
        self.body = body or ""
        self.headers = headers or {}
        detail = " ".join(self.body.split())[:300]
        msg = "HTTP %s" % (self.status or "connection error")
        if detail:
            msg += ": " + detail
        super().__init__(msg)


class McpRpcError(DriverError):
    def __init__(self, code, message="", data=None):
        self.code = code
        self.message = message or ""
        self.data = data
        hint = ""
        if code == -32005:
            hint = " (unauthorized: that row is outside this bearer's admission)"
        elif code == -32601:
            hint = " (method not found on this door)"
        super().__init__("JSON-RPC %s: %s%s" % (code, self.message, hint))


class McpError(DriverError):
    pass


# ------------------------------------------------------------------------ wire format

def _sse_frames(text):
    """Parse complete SSE frames (`data:` lines) into JSON objects."""
    frames = []
    for block in text.replace("\r\n", "\n").split("\n\n"):
        if not block.strip():
            continue
        data_lines = []
        for line in block.split("\n"):
            if line.startswith("data:"):
                data_lines.append(line[5:].lstrip())
            elif line.startswith(":"):
                continue
            # event:, id:, retry: are ignored on purpose
        if not data_lines:
            continue
        payload = "\n".join(data_lines).strip()
        if not payload:
            continue
        try:
            frames.append(json.loads(payload))
        except ValueError:
            continue
    return frames


class McpClient:
    """A tiny Streamable HTTP MCP client for one bearer."""

    def __init__(self, url, bearer, timeout=DEFAULT_TIMEOUT):
        if not url:
            raise DriverError("no /mcp URL")
        self.url = url
        self.bearer = bearer
        self.timeout = float(timeout)
        self._next_id = 0
        self._session = None
        self._hello = False

    def _new_id(self):
        self._next_id += 1
        return "drive-mcp-%d-%d" % (os.getpid(), self._next_id)

    # -- transport -------------------------------------------------------------

    def _post(self, payload):
        body = json.dumps(payload).encode("utf-8")
        headers = {
            "Content-Type": "application/json",
            "Accept": "application/json, text/event-stream",
            "Authorization": "Bearer " + self.bearer,
        }
        if self._session:
            headers["Mcp-Session-Id"] = self._session
        req = urllib.request.Request(self.url, data=body, headers=headers, method="POST")
        try:
            with urllib.request.urlopen(req, timeout=self.timeout) as resp:
                sid = resp.headers.get("Mcp-Session-Id") or resp.headers.get("mcp-session-id")
                if sid:
                    self._session = sid.strip()
                ctype = (resp.headers.get("Content-Type") or "").lower()
                raw = self._read_body(resp, ctype)
                return ctype, raw
        except urllib.error.HTTPError as e:
            err_body = ""
            try:
                err_body = e.read().decode("utf-8", "replace")
            except Exception:
                pass
            raise McpHttpError(e.code, err_body, dict(e.headers or {}))
        except urllib.error.URLError as e:
            raise McpHttpError(0, "cannot reach %s: %s" % (self.url, e.reason))
        except (socket.timeout, TimeoutError, OSError) as e:
            raise McpHttpError(0, "request to %s failed: %s" % (self.url, e))

    @staticmethod
    def _looks_complete(text, want_sse):
        if not text.strip():
            return False
        head = text.lstrip()
        if want_sse or head.startswith(("event:", "data:", ":")):
            for obj in _sse_frames(text):
                if isinstance(obj, dict) and ("result" in obj or "error" in obj):
                    return True
            return False
        try:
            obj = json.loads(text)
        except ValueError:
            return False
        return isinstance(obj, dict) and ("result" in obj or "error" in obj)

    def _read_body(self, resp, ctype):
        """Read until a full JSON-RPC answer is in hand (SSE may stay open)."""
        want_sse = "text/event-stream" in ctype
        parts = []
        deadline = time.time() + max(1.0, self.timeout)
        while True:
            try:
                chunk = resp.read1(65536) if hasattr(resp, "read1") else resp.read(65536)
            except (socket.timeout, TimeoutError, OSError):
                break
            if not chunk:
                break
            parts.append(chunk.decode("utf-8", "replace"))
            text = "".join(parts)
            if self._looks_complete(text, want_sse):
                break
            if time.time() > deadline:
                break
        return "".join(parts)

    # -- protocol --------------------------------------------------------------

    @staticmethod
    def _extract(raw, ctype, want_id):
        text = raw.strip()
        if not text:
            raise McpError("empty response body")
        objects = []
        if "text/event-stream" in ctype or text.startswith(("event:", "data:", ":")):
            objects = _sse_frames(text)
        else:
            try:
                parsed = json.loads(text)
            except ValueError:
                objects = _sse_frames(text)
                if not objects:
                    raise McpError("unparseable response: %r" % text[:200])
            else:
                objects = parsed if isinstance(parsed, list) else [parsed]
        for obj in objects:
            if isinstance(obj, dict) and obj.get("id") == want_id:
                return obj
        for obj in objects:
            if isinstance(obj, dict) and ("result" in obj or "error" in obj):
                return obj
        if objects:
            return objects[-1]
        raise McpError("no JSON-RPC object in response: %r" % text[:200])

    def initialize(self):
        """Say hello; a door that wants a session first hands one back here."""
        if self._hello:
            return None
        msg = {
            "jsonrpc": "2.0",
            "id": self._new_id(),
            "method": "initialize",
            "params": {
                "protocolVersion": "2025-03-26",
                "capabilities": {},
                "clientInfo": {"name": "drive_mcp.py", "version": VERSION},
            },
        }
        ctype, raw = self._post(msg)
        obj = self._extract(raw, ctype, msg["id"])
        if "error" in obj:
            err = obj.get("error") or {}
            raise McpRpcError(err.get("code"), err.get("message", ""), err.get("data"))
        self._hello = True
        try:
            self._post({"jsonrpc": "2.0", "method": "notifications/initialized"})
        except McpHttpError:
            pass
        return obj.get("result")

    def rpc(self, method, params=None):
        if not self._hello:
            self.initialize()
        msg = {
            "jsonrpc": "2.0",
            "id": self._new_id(),
            "method": method,
            "params": params or {},
        }
        try:
            ctype, raw = self._post(msg)
        except McpHttpError as e:
            if e.status in (400, 404) and (not self._session or "session" in e.body.lower()):
                # refused without a session: say hello, then try once more
                self._hello = False
                self._session = None
                self.initialize()
                ctype, raw = self._post(msg)
            else:
                raise
        obj = self._extract(raw, ctype, msg["id"])
        if "error" in obj:
            err = obj.get("error") or {}
            raise McpRpcError(err.get("code"), err.get("message", ""), err.get("data"))
        return obj.get("result")

    def tools_list(self):
        res = self.rpc("tools/list")
        if isinstance(res, dict) and isinstance(res.get("tools"), list):
            return res["tools"]
        return []

    def call(self, name, arguments=None):
        return self.rpc("tools/call", {"name": name, "arguments": arguments or {}})


# -------------------------------------------------------------------------- discovery

def agent_search_dirs(extra=None):
    """Where wand-agent registers records, in order of preference."""
    if extra:
        return [os.path.expanduser(extra)]
    out = []
    env = os.environ.get("WAND_AGENTS_DIR")
    if env:
        out.append(os.path.expanduser(env))
    if os.path.isdir("/opt/hale/agents"):
        out.append("/opt/hale/agents")
    out.append(os.path.expanduser("~/.local/share/wand/agents"))
    seen, uniq = set(), []
    for d in out:
        if d not in seen and os.path.isdir(d):
            seen.add(d)
            uniq.append(d)
    return uniq


def _pid_alive(pid):
    try:
        n = int(pid)
    except (TypeError, ValueError):
        return False
    if n <= 0:
        return False
    try:
        os.kill(n, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True
    except OSError:
        return False


def find_records(extra_dir=None):
    """Every agent.json record under the agents dirs, as (path, record)."""
    records = []
    for d in agent_search_dirs(extra_dir):
        patterns = [os.path.join(d, "*", "agent.json"), os.path.join(d, "agent.json")]
        for pat in patterns:
            for path in sorted(glob.glob(pat)):
                try:
                    with open(path, "r", encoding="utf-8") as fh:
                        rec = json.load(fh)
                except (OSError, ValueError):
                    continue
                if isinstance(rec, dict):
                    records.append((path, rec))
    return records


class Target:
    def __init__(self, rec, path, url, agent_dir):
        self.rec = rec or {}
        self.path = path
        self.url = url
        self.agent_dir = agent_dir


def load_target(args):
    rec, path = None, None
    record_arg = getattr(args, "record", None)
    agent_arg = getattr(args, "agent", None)
    extra_dir = getattr(args, "agents_dir", None)
    url_arg = getattr(args, "url", None)

    if record_arg:
        path = os.path.expanduser(record_arg)
        try:
            with open(path, "r", encoding="utf-8") as fh:
                rec = json.load(fh)
        except OSError as e:
            raise DriverError("cannot read record %s: %s" % (path, e))
        except ValueError as e:
            raise DriverError("record %s is not JSON: %s" % (path, e))
    elif agent_arg:
        for p, r in find_records(extra_dir):
            if (os.path.basename(os.path.dirname(p)) == agent_arg
                    or r.get("id") == agent_arg
                    or r.get("agent") == agent_arg
                    or r.get("session") == agent_arg
                    or r.get("title") == agent_arg):
                rec, path = r, p
                break
        if rec is None:
            dirs = ", ".join(agent_search_dirs(extra_dir)) or "(no existing dir)"
            raise DriverError("no agent.json for %r; looked in %s" % (agent_arg, dirs))
    elif url_arg:
        rec = {}
    else:
        found = find_records(extra_dir)
        if not found:
            dirs = ", ".join(agent_search_dirs(extra_dir)) or "(no existing dir)"
            raise DriverError("no agent.json found; looked in %s" % dirs)
        live = [pr for pr in found if _pid_alive(pr[1].get("pid"))]
        pool = live or found
        pool.sort(key=lambda pr: os.path.getmtime(pr[0]))
        path, rec = pool[-1]

    agent_dir = os.path.dirname(os.path.abspath(path)) if path else os.getcwd()
    url = url_arg or rec.get("mcp") or rec.get("mcp_control") or rec.get("mcp_org")
    if not url:
        raise DriverError("no /mcp URL in %s and none given with --url" % (path or "the arguments"))
    return Target(rec, path, url, agent_dir)


def bearer_path(rec, agent_dir, name):
    key = BEARER_KEYS.get(name)
    if key and rec.get(key):
        value = rec.get(key)
        if isinstance(value, dict):
            value = value.get("file") or value.get("name") or ""
        value = os.path.expanduser(str(value))
        if not os.path.isabs(value):
            value = os.path.join(agent_dir, value)
        return value
    return os.path.join(agent_dir, BEARER_FILES.get(name, name))


def read_token(path):
    try:
        with open(path, "r", encoding="utf-8") as fh:
            token = fh.read().strip()
    except OSError as e:
        raise DriverError("cannot read bearer file %s: %s" % (path, e))
    if not token:
        raise DriverError("bearer file is empty: %s" % path)
    return token


def resolve_bearer(rec, agent_dir, name=None, bearer_file=None):
    """Turn a bearer name (`token`, `token.org`, `token.observer`), a file or a
    literal token into the bearer string. Files always win over literals."""
    if bearer_file:
        p = os.path.expanduser(bearer_file)
        if not os.path.isfile(p):
            raise DriverError("bearer file not found: %s" % p)
        return read_token(p)
    if not name:
        raise DriverError("no bearer given (--bearer token|token.org|token.observer|<file>)")
    if name in BEARER_KEYS:
        p = bearer_path(rec or {}, agent_dir, name)
        if os.path.isfile(p):
            return read_token(p)
        raise DriverError("bearer file for %s not found: %s" % (name, p))
    p = os.path.expanduser(name)
    if os.path.isfile(p):
        return read_token(p)
    return name  # a literal token (for a bad-bearer check, say)


def make_client(args, target, default_bearer="token"):
    explicit = getattr(args, "bearer", None)
    bfile = getattr(args, "bearer_file", None)
    if explicit is None and bfile is None:
        explicit = default_bearer
    bearer = resolve_bearer(target.rec, target.agent_dir, explicit, bfile)
    timeout = float(getattr(args, "timeout", DEFAULT_TIMEOUT))
    return McpClient(target.url, bearer, timeout=timeout)


# ----------------------------------------------------------------------------- output

def render_result(result):
    """Return (text, is_error) for a tools/call result."""
    if isinstance(result, dict):
        content = result.get("content")
        if isinstance(content, list):
            parts = []
            for item in content:
                if isinstance(item, dict) and item.get("type") == "text":
                    parts.append(item.get("text", ""))
                else:
                    parts.append(json.dumps(item, ensure_ascii=False))
            return "\n".join(parts), bool(result.get("isError"))
        if "structuredContent" in result:
            return json.dumps(result["structuredContent"], indent=2, ensure_ascii=False), False
    return json.dumps(result, indent=2, ensure_ascii=False), False


def emit_result(result, as_json=False):
    if as_json:
        print(json.dumps(result, indent=2, ensure_ascii=False))
        return 0
    text, is_error = render_result(result)
    print(text, file=sys.stderr if is_error else sys.stdout)
    return 2 if is_error else 0


# --------------------------------------------------------------------------- commands

def cmd_agents(args):
    all_records = find_records(getattr(args, "agents_dir", None))
    show_all = getattr(args, "all", False)
    records = [(p, r, _pid_alive(r.get("pid"))) for p, r in all_records]
    shown = records if show_all else [x for x in records if x[2]]
    if getattr(args, "json", False):
        payload = []
        for path, rec, alive in shown:
            item = {"record": path, "alive": alive}
            item.update(rec)
            payload.append(item)
        print(json.dumps(payload, indent=2, ensure_ascii=False))
        return 0
    if not all_records:
        dirs = ", ".join(agent_search_dirs(getattr(args, "agents_dir", None))) or "(none exist yet)"
        print("no agent.json records found in: " + dirs)
        return 0
    if not shown:
        print("no live agents (%d stale record(s); pass --all to list)" % len(all_records))
        return 0
    for path, rec, alive in shown:
        state = "live" if alive else "dead"
        print("%s  [%s] pid=%s operating=%s session=%s" % (
            os.path.dirname(path), state, rec.get("pid", "?"), rec.get("operating", "?"),
            rec.get("session", rec.get("id", "?"))))
        print("    mcp=%s" % (rec.get("mcp") or rec.get("mcp_control") or "?"))
    return 0


def cmd_info(args):
    target = load_target(args)
    info = {"record": target.path, "agent_dir": target.agent_dir, "mcp": target.url}
    for key in ("pid", "session", "id", "title", "state", "operating", "upstream",
                "mcp", "mcp_control", "mcp_org", "token_file", "org_token_file",
                "observer_token_file"):
        if key in target.rec:
            info[key] = target.rec.get(key)
    for name in ("token", "token.org", "token.observer"):
        p = bearer_path(target.rec, target.agent_dir, name)
        info[name + "_path"] = p
        info[name + "_present"] = os.path.isfile(p)
    print(json.dumps(info, indent=2, ensure_ascii=False))
    return 0


def cmd_tools(args):
    target = load_target(args)
    client = make_client(args, target)
    tools = client.tools_list()
    if getattr(args, "json", False):
        print(json.dumps(tools, indent=2, ensure_ascii=False))
        return 0
    label = getattr(args, "bearer", None) or getattr(args, "bearer_file", None) or "token"
    print("%d tool(s) for bearer %s at %s" % (len(tools), label, target.url))
    for tool in tools:
        if not isinstance(tool, dict):
            continue
        desc = " ".join((tool.get("description") or "").split())[:88]
        print("  %-34s %s" % (tool.get("name", "?"), desc))
    return 0


def cmd_call(args):
    target = load_target(args)
    client = make_client(args, target)
    if getattr(args, "args_file", None):
        with open(os.path.expanduser(args.args_file), "r", encoding="utf-8") as fh:
            try:
                arguments = json.load(fh)
            except ValueError as e:
                raise DriverError("--args-file is not JSON: %s" % e)
    else:
        raw = getattr(args, "args", None) or "{}"
        try:
            arguments = json.loads(raw)
        except ValueError as e:
            raise DriverError("--args is not JSON: %s" % e)
    if not isinstance(arguments, dict):
        raise DriverError("--args must be a JSON object")
    result = client.call(args.tool, arguments)
    return emit_result(result, getattr(args, "json", False))


def cmd_command(args):
    text = getattr(args, "text", None)
    if text is None:
        text = " ".join(getattr(args, "words", []) or [])
    text = text.strip()
    if not text:
        raise DriverError('give --text "..." (or the words to send as the command)')
    scope = getattr(args, "scope", "/") or "/"
    if scope not in ("/", ":"):
        raise DriverError('--scope must be "/" (session commands) or ":" (wand-level commands)')
    target = load_target(args)
    client = make_client(args, target)
    payload = {"scope": scope, "text": text}
    conv = getattr(args, "conv", None)
    if conv:
        payload["conv"] = conv
    result = client.call("Desk__command", payload)
    return emit_result(result, getattr(args, "json", False))


def cmd_goal(args):
    target = load_target(args)
    conv = getattr(args, "conv", None) or target.rec.get("session")
    if not conv:
        raise DriverError("--conv is required when agent.json has no active session (call Desk__new_session first)")
    payload = {"conv": conv}
    if getattr(args, "stop", False):
        payload["stop"] = True
    else:
        obj = getattr(args, "objective", None)
        if obj is None:
            raise DriverError('give --objective "..." or --stop')
        payload["objective"] = obj
    client = make_client(args, target)
    result = client.call("Desk__goal", payload)
    return emit_result(result, getattr(args, "json", False))


def cmd_org_goal(args):
    target = load_target(args)
    if not hasattr(args, "bearer") and not hasattr(args, "bearer_file"):
        args.bearer = "token.org"
    payload = {}
    if getattr(args, "drop", None):
        payload["drop"] = args.drop
    else:
        text = getattr(args, "text", None)
        if not text:
            raise DriverError('give --text "..." (with optional --pri 1..3) or --drop <id>')
        payload["text"] = text
        pri = getattr(args, "pri", None)
        if pri is not None:
            payload["pri"] = pri
    client = make_client(args, target)
    result = client.call("Org__goal", payload)
    return emit_result(result, getattr(args, "json", False))


def _tail_line(path, raw, pretty):
    try:
        text = raw.decode("utf-8", "replace").rstrip("\n")
    except Exception:
        text = str(raw)
    if pretty:
        try:
            text = json.dumps(json.loads(text), indent=2, ensure_ascii=False)
        except ValueError:
            pass
    return "%s: %s" % (os.path.basename(path), text)


def cmd_tail(args):
    dirpath = getattr(args, "dir", None) or os.path.join(".wand", "conversations")
    dirpath = os.path.expanduser(dirpath)
    if not os.path.isdir(dirpath):
        raise DriverError("no conversations directory: %s" % dirpath)
    pretty = bool(getattr(args, "pretty", False))
    offsets = {}

    def flush(path, data, whole=False):
        lines = [raw for raw in data.split(b"\n") if raw.strip()]
        if whole:
            limit = getattr(args, "lines", 20) or 0
            if limit:
                lines = lines[-limit:]
        for raw in lines:
            print(_tail_line(path, raw, pretty), flush=True)

    for path in sorted(glob.glob(os.path.join(dirpath, "*.jsonl"))):
        try:
            with open(path, "rb") as fh:
                flush(path, fh.read(), whole=True)
            offsets[path] = os.path.getsize(path)
        except OSError:
            continue

    if not getattr(args, "follow", False):
        return 0

    interval = float(getattr(args, "interval", 0.5) or 0.5)
    try:
        while True:
            for path in sorted(glob.glob(os.path.join(dirpath, "*.jsonl"))):
                try:
                    size = os.path.getsize(path)
                except OSError:
                    continue
                if path not in offsets or size < offsets[path]:
                    offsets[path] = 0 if path in offsets else size
                if size > offsets[path]:
                    with open(path, "rb") as fh:
                        fh.seek(offsets[path])
                        data = fh.read(size - offsets[path])
                    offsets[path] = size
                    flush(path, data)
            time.sleep(interval)
    except KeyboardInterrupt:
        return 0


def cmd_smoke(args):
    """The handbook gate's assertions against one live record."""
    target = load_target(args)
    failures = []

    def check(ok, label, detail=""):
        status = "PASS" if ok else "FAIL"
        print("%s  %s%s" % (status, label, ("  [" + detail + "]") if detail else ""))
        if not ok:
            failures.append(label)

    operating = target.rec.get("operating")
    check(operating == "local", "operating == local", "got %r" % (operating,))

    mcp = target.rec.get("mcp")
    same = bool(mcp) and mcp == target.rec.get("mcp_control") == target.rec.get("mcp_org")
    check(same, "mcp == mcp_control == mcp_org",
          "mcp=%r mcp_control=%r mcp_org=%r" % (
              mcp, target.rec.get("mcp_control"), target.rec.get("mcp_org")))

    timeout = float(getattr(args, "timeout", DEFAULT_TIMEOUT))

    # a wrong bearer is refused at the HTTP layer with 401
    bad = McpClient(target.url, "wand-not-a-real-bearer", timeout=timeout)
    status = None
    try:
        bad.tools_list()
        status = 200
    except McpHttpError as e:
        status = e.status
    except DriverError as e:
        status = str(e)
    check(status == 401, "a bad bearer gets HTTP 401", "got %r" % (status,))

    expected = (("token.org", 4, "=="), ("token.observer", 17, ">="), ("token", 40, ">="))
    for name, want, op in expected:
        try:
            bearer = resolve_bearer(target.rec, target.agent_dir, name)
        except DriverError as e:
            check(False, "tools/list count for %s" % name, str(e))
            continue
        client = McpClient(target.url, bearer, timeout=timeout)
        try:
            count = len(client.tools_list())
        except DriverError as e:
            check(False, "tools/list count for %s" % name, str(e))
            continue
        ok = count == want if op == "==" else count >= want
        check(ok, "tools/list for %s %s %d" % (name, op, want), "got %d" % count)

    if failures:
        print("\n%d gate failure(s)." % len(failures))
        return 1
    print("\nall smoke gates green for %s" % (target.path or target.url))
    return 0


# ------------------------------------------------------------------------------- CLI

def build_parser():
    shared = argparse.ArgumentParser(add_help=False)
    shared.add_argument("--agents-dir", default=argparse.SUPPRESS,
                        help="directory holding <id>/agent.json records")
    shared.add_argument("--agent", default=argparse.SUPPRESS,
                        help="agent id (directory name or session) under the agents dir")
    shared.add_argument("--record", "--agent-json", dest="record", default=argparse.SUPPRESS,
                        help="path to an agent.json record")
    shared.add_argument("--url", default=argparse.SUPPRESS,
                        help="the /mcp URL (defaults to the record's mcp field)")
    shared.add_argument("--bearer", default=argparse.SUPPRESS,
                        help="token | token.org | token.observer | a bearer file | a raw token")
    shared.add_argument("--bearer-file", default=argparse.SUPPRESS,
                        help="path to a bearer file to use as-is")
    shared.add_argument("--timeout", type=float, default=argparse.SUPPRESS,
                        help="seconds per HTTP request (default %g)" % DEFAULT_TIMEOUT)
    shared.add_argument("--json", action="store_true", default=argparse.SUPPRESS,
                        help="machine-readable output")

    ap = argparse.ArgumentParser(
        prog="drive_mcp.py",
        description="Drive a wand agent over its single role-based /mcp door "
                    "(wand 76b9c8d). Zero dependencies: Python 3 stdlib only.",
        epilog=EXAMPLES,
        formatter_class=argparse.RawDescriptionHelpFormatter,
        parents=[shared],
    )
    sub = ap.add_subparsers(dest="cmd", metavar="command")
    sub.required = True

    p = sub.add_parser("agents", parents=[shared], help="list live agent.json records under the agents dirs (--all includes dead)")
    p.add_argument("--all", action="store_true", help="include stale/dead agent records")
    sub.add_parser("info", parents=[shared], help="print one record (no secret, only bearer file names)")

    p = sub.add_parser("tools", parents=[shared], help="tools/list for a bearer")
    p.set_defaults(func=cmd_tools)

    p = sub.add_parser("call", parents=[shared], help="tools/call any row by name")
    p.add_argument("--tool", required=True, help="row name, e.g. Desk__prompt or Admin__events")
    p.add_argument("--args", default="{}", help="JSON object of arguments (default {})")
    p.add_argument("--args-file", help="read the arguments JSON from this file")
    p.set_defaults(func=cmd_call)

    p = sub.add_parser("command", parents=[shared], help='Desk__command {"conv"?, "scope", "text"}')
    p.add_argument("--conv", help="optional conversation/session id (e.g. c1)")
    p.add_argument("--scope", default="/", help='/ for session commands (default), : for wand-level ones')
    p.add_argument("--text", help="the command verb and its words")
    p.add_argument("words", nargs="*", help="the command words when --text is not given")
    p.set_defaults(func=cmd_command)

    p = sub.add_parser("goal", parents=[shared], help='Desk__goal {"conv", "objective"} or {"conv", "stop": true}')
    p.add_argument("--conv", help="conversation/session id (defaults to agent.json session; call Desk__new_session first if empty)")
    p.add_argument("--objective", "--text", dest="objective", help="the goal objective string")
    p.add_argument("--stop", action="store_true", help='stop the active goal: {"conv", "stop": true}')
    p.set_defaults(func=cmd_goal)

    p = sub.add_parser("org-goal", parents=[shared], help='Org__goal {"text", "pri"} or {"drop": "G-1"} (defaults to token.org)')
    p.add_argument("--text", help="goal text pushed from above")
    p.add_argument("--pri", type=int, help="priority: 1 most urgent, to 3")
    p.add_argument("--drop", help="goal id to drop (e.g. G-1)")
    p.set_defaults(func=cmd_org_goal)

    p = sub.add_parser("tail", parents=[shared], help="print or follow .wand/conversations/*.jsonl")
    p.add_argument("--dir", default=os.path.join(".wand", "conversations"), help="conversations directory")
    p.add_argument("--lines", type=int, default=20, help="how many trailing lines per file to print first")
    p.add_argument("--follow", action="store_true", help="keep following new lines")
    p.add_argument("--interval", type=float, default=0.5, help="poll interval in seconds when following")
    p.add_argument("--pretty", action="store_true", help="pretty-print each JSON line")
    p.set_defaults(func=cmd_tail)

    p = sub.add_parser("smoke", parents=[shared],
                       help="assert operating/mcp URL/401/tools-list counts for one record")
    p.set_defaults(func=cmd_smoke)

    return ap


def main(argv=None):
    ap = build_parser()
    args = ap.parse_args(argv)
    if args.cmd == "agents":
        args.func = cmd_agents
    elif args.cmd == "info":
        args.func = cmd_info
    try:
        return int(args.func(args) or 0)
    except McpHttpError as e:
        hint = ""
        if e.status == 401:
            hint = "\n  (401: the bearer is missing or wrong - read it from the file agent.json names)"
        elif e.status == 0:
            hint = "\n  (is wand-agent running? read agent.json for the /mcp URL)"
        print("refused: %s%s" % (e, hint), file=sys.stderr)
        return 1
    except McpRpcError as e:
        print("refused: %s" % e, file=sys.stderr)
        return 1
    except DriverError as e:
        print("error: %s" % e, file=sys.stderr)
        return 3


if __name__ == "__main__":
    sys.exit(main())
