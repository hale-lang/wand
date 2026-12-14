#!/bin/sh
# Regenerate what the admin thread knows about the harness, from the tree
# itself so it never drifts:
#   core/design_gen.hl  the design layer in its prompt (README, hands, settings, laws)
#   core/kb_gen.hl      the knowledge base its hands query: every README and
#                      FRICTION section, every module's header and exports,
#                      the hands, the admin hands, the settings, the laws,
#                      the commands and the keys
# Run after changing any of those.
set -eu
cd "$(dirname "$0")/.."
python3 - <<'PY'
import json, re, glob, os, subprocess

def sections(path, prefix):
    text = open(path).read()
    out = []
    title, body = None, []
    for line in text.splitlines():
        if line.startswith("## "):
            if title is not None:
                out.append((prefix + "/" + slug(title), title, "\n".join(body).strip()))
            title, body = line[3:].strip(), []
        elif title is not None:
            body.append(line)
    if title is not None:
        out.append((prefix + "/" + slug(title), title, "\n".join(body).strip()))
    return out

def slug(s):
    return re.sub(r"[^a-z0-9]+", "-", s.lower()).strip("-")

readme = open("README.md").read().strip()
entries = []
entries.append(("readme", "wand, in full", readme))
entries += sections("README.md", "readme")
entries += sections("FRICTION.md", "friction")

def tool_lines(gen_path):
    gen = open(gen_path).read()
    tools = json.loads(gen[gen.index('"""') + 3 : gen.rindex('"""')])
    lines = []
    for t in tools:
        f = t["function"]
        props = f.get("parameters", {}).get("properties", {})
        req = set(f.get("parameters", {}).get("required", []))
        args = ", ".join(f"{k}{'' if k in req else '?'}: {v.get('type','')}" + (f" ({v['description']})" if v.get('description') else "") for k, v in props.items())
        lines.append(f"- `{f['name'].replace('__', '::')}`({args}): {f['description']}")
    return "\n".join(lines)

hands = tool_lines("hands/tools_gen.hl")
admin_hands = tool_lines("core/admin_tools_gen.hl")
entries.append(("hands", "the hands the main thread is offered", hands))
entries.append(("admin-hands", "the hands the admin thread holds", admin_hands))

src = open("core/settings.hl").read()
block = src[src.index("type Settings {") : src.index("\n}\n", src.index("type Settings {"))]
fields, doc = [], []
for line in block.splitlines()[1:]:
    s = line.strip()
    if s.startswith("///"):
        doc.append(s[3:].strip())
    elif re.match(r"[a-z_]+:", s):
        name, rest = s.split(":", 1)
        default = rest.split("=", 1)[1].split(";")[0].strip() if "=" in rest else "(table)"
        fields.append(f"- `{name}` (default {default}): {' '.join(doc)}".rstrip(": "))
        doc = []
settings = "\n".join(fields)
entries.append(("settings", "the settings, with their defaults", settings))

main = open("tui/main.hl").read()
laws = main[main.index("    claims {") : main.index("    }\n", main.index("    claims {")) + 6]
laws = "\n".join(l[4:] if l.startswith("    ") else l for l in laws.splitlines())
entries.append(("laws", "the laws, as the compiler holds them", "```\n" + laws + "\n```"))

def const_block(name):
    m = re.search(r'const ' + name + r': String = """\n(.*?)\n\s*""";', main, re.S)
    return "\n".join(l.strip() for l in m.group(1).splitlines()) if m else ""
entries.append(("commands", "the commands: / for this session, : for wand", "/ commands, for the session you are in:\n" + const_block("SESSION_COMMANDS") + "\n\n: commands, for wand and the other sessions:\n" + const_block("WAND_COMMANDS")))
entries.append(("keys", "the keys in a session, and in the list", const_block("SESSION_KEYS") + "\n\nIn the list:\n" + const_block("LIST_KEYS")))

# the modules are the tracked ones, so a stray local file never drifts the knowledge base
try:
    tracked = subprocess.check_output(["git", "ls-files", "*.hl", "*/*.hl"], text=True).split()
except Exception:
    tracked = sorted(glob.glob("*/*.hl") + glob.glob("*.hl"))
for path in sorted(tracked):
    if path.endswith("_gen.hl") or path.endswith("voice.hl") or "/tests/" in path or "/primer/" in path or path.startswith("e2e/"):
        continue
    text = open(path).read()
    head = []
    for line in text.splitlines():
        if line.startswith("//"):
            head.append(line[2:].strip())
        elif line.strip() == "" and not head:
            continue
        else:
            break
    names = re.findall(r"^(?:fn|locus|type|api|topic|const)\s+([A-Za-z_][A-Za-z0-9_]*)", text, re.M)
    exports = ", ".join(dict.fromkeys(names))
    body = ("\n".join(head).strip() + "\n\n" if head else "") + "Declares: " + exports
    entries.append(("module/" + path, "module " + path, body))

kb = [{"topic": t, "title": ti, "text": tx} for t, ti, tx in entries]
body = json.dumps(kb, indent=1, ensure_ascii=False)
assert '"""' not in body, "a triple quote in the knowledge base would end the block string"
with open("core/kb_gen.hl", "w") as f:
    f.write("// Generated by core/design.sh from the tree. Do not edit; run the script.\n\n")
    f.write("/// The knowledge base the admin thread queries: one entry per topic,\n/// `{topic, title, text}`, as JSON.\n")
    f.write('const KB_JSON: String = """\n' + body + '\n""";\n')

design = f"""{readme}

## The hands the main thread is offered

{hands}

## The settings, with their defaults

{settings}

## The laws, as the compiler holds them

```
{laws}
```

## The knowledge base

Everything above and more is at your hands as a knowledge base: `Admin::kb_topics` lists its topics,
`Admin::kb` reads one, `Admin::kb_search` finds the topics that mention a word. Read it before answering
a question about how the harness works, and cite the topic.
"""
assert '"""' not in design
with open("core/design_gen.hl", "w") as f:
    f.write("// Generated by core/design.sh from README.md, hands/tools_gen.hl, core/settings.hl\n// and the claims in tui/main.hl. Do not edit; run the script.\n\n")
    f.write("/// What the admin thread knows about the harness: its own design, from the tree.\n")
    f.write('const DESIGN: String = """\n' + design + '\n""";\n')
print(f"wrote core/design_gen.hl ({os.path.getsize('core/design_gen.hl')} bytes) and core/kb_gen.hl ({os.path.getsize('core/kb_gen.hl')} bytes, {len(kb)} topics)")
PY
