#!/usr/bin/env python3
"""Label and assign open GitHub issues from a rules table.

Usage: triage.py [--apply] [REPO]     (default is a dry run)

Assignment rules:
  dev    -> DEV_ASSIGNEE   (bugs, features, code, docs)
  devops -> OPS_ASSIGNEE   (infra, deployment, sysadmin)
  qa     -> nobody         (existing assignees are removed)
Existing assignees are replaced to match the rule.
"""
import json, subprocess, sys

REPO_DEFAULT = "Next-Layer-Technology/meritwave-web-rebuild"
DEV_ASSIGNEE = "meritwave-claude"
OPS_ASSIGNEE = "jagz842"

NEW_LABELS = {
    "qa": ("Testing and QA work", "fbca04"),
    "devops": ("Infrastructure, deployment and sysadmin", "5319e7"),
    "deployment": ("Release or deploy task", "0e8a16"),
    "i18n": ("Languages and translation", "1d76db"),
    "requirement": ("Requirement from the CEO or counsel", "c5def5"),
    "follow-up": ("Leftover items from a merged PR review", "bfdadc"),
    "decision": ("Needs a decision from someone", "d93f0b"),
    "meta": ("Tracking or status issue", "ededed"),
}

def nums(s): return [int(x) for x in s.split()]

QA = nums("252 251 234 233 208 153 152 151 150 149 148 147 146 145 144 143 100 99 98 97 92")
KEEP = {143: ["sohail6676"], 144: ["sohail6676"]}  # QA tester stays assigned
OPS = nums("273 128 127")
# label -> issue numbers (kind of work). Every issue also gets one rule above.
LABELS = {
    "bug": nums("265 247 261"),
    "enhancement": nums("282 280 274 272 271 268 266 264 262 260 259 258 255 253 250 249 248 241 229 224 213 211 177 165 141 123 122 118 116 115 114 95 49 33 281 278 277 276 126"),
    "documentation": nums("267 254 161 213 280 249 248"),
    "qa": QA,
    "devops": OPS,
    "deployment": nums("128 127"),
    "i18n": nums("281 278 277 276 274 273 268 260 255 211 177"),
    "requirement": nums("282 280 273 259 258 250 249 248 229 224 213 177 165 141 123 122 116 115 114"),
    "follow-up": nums("281 278 277 276 272 271 268 267 266 265 264 262 261 260 255 254 253 247 241 211 161 95"),
    "decision": nums("126"),
    "meta": nums("160"),
}

def gh(*a, check=True):
    return subprocess.run(["gh", *a], capture_output=True, text=True, check=check).stdout

def main():
    args = [a for a in sys.argv[1:] if a != "--apply"]
    apply = "--apply" in sys.argv
    repo = args[0] if args else REPO_DEFAULT
    issues = json.loads(gh("issue", "list", "-R", repo, "--state", "open", "--limit", "500",
                           "--json", "number,title,labels,assignees"))
    have = {l["name"] for l in json.loads(gh("label", "list", "-R", repo, "--limit", "200", "--json", "name"))}
    if apply:
        for n, (d, c) in NEW_LABELS.items():
            if n not in have:
                gh("label", "create", n, "-R", repo, "-d", d, "-c", c)
    for i in sorted(issues, key=lambda i: i["number"]):
        n = i["number"]
        labels = [l for l, ns in LABELS.items() if n in ns]
        if not labels:
            print(f"#{n}: NO RULE - skipped: {i['title']}"); continue
        if n in KEEP:
            want = KEEP[n]
        else:
            want = [] if n in QA else [OPS_ASSIGNEE if n in OPS else DEV_ASSIGNEE]
        cur = [a["login"] for a in i["assignees"]]
        add, rm = [a for a in want if a not in cur], [a for a in cur if a not in want]
        print(f"#{n} {labels} +{add} -{rm}  {i['title'][:60]}")
        if apply:
            cmd = ["issue", "edit", str(n), "-R", repo]
            for l in labels: cmd += ["--add-label", l]
            for a in add: cmd += ["--add-assignee", a]
            for a in rm: cmd += ["--remove-assignee", a]
            gh(*cmd)

main()
