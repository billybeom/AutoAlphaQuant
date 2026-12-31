#!/usr/bin/env python3
"""main 에 들어온 코드가 PR 의 자동 검사에서 이미 통과한 것과 트리 값까지 같은지 판정한다.

설계 13 §8 R480 · 미결 701 — 같을 때만 main 의 긴 검사(«분석 · 테스트 (melos)»)를 건너뛴다.
부르는 곳 = `.github/workflows/ci.yml` 의 same-tree 잡. 자가 시험 = `tool/ci_same_tree_selftest.py`.

어떻게 아나: PR 의 긴 검사는 끝까지 통과하면 맨 끝 단계 이름에 «통과한 트리 <값> · PR <번호>»를 남긴다.
  여기서는 최근에 통과한 PR 실행들의 그 이름을 읽어 지금 `HEAD^{tree}` 와 견준다(읽기 권한만 쓴다).
🔴 의심스러우면 다 돌린다 — 못 찾음 · 오류 · 포크 · 손으로 돌린 실행은 모두 skip=false 다. 어떤 오류에도 exit 0 이다.
"""
import json
import os
import re
import subprocess
import sys
import urllib.request

WORKFLOW = "ci.yml"
JOB = "분석 · 테스트 (melos)"
# 2026-12 의 병합 103번에서 맞는 실행은 늘 최근 3개 안에 있었다.
CANDIDATES = 10
# 검사 방법이나 이 판정이 바뀐 병합은 PR 이 남긴 말을 믿지 않는다. main 의 Flutter 캐시도 이때 새로 생긴다.
HOW_WE_CHECK = (".github", "tool/ci_same_tree.py")


def git(*args):
    return subprocess.run(["git", *args], check=True, capture_output=True, encoding="utf-8").stdout.strip()


def api(path):
    request = urllib.request.Request(
        f"{os.environ['GITHUB_API_URL']}/repos/{os.environ['GITHUB_REPOSITORY']}/actions/{path}",
        headers={"Authorization": f"Bearer {os.environ['GITHUB_TOKEN']}", "Accept": "application/vnd.github+json"})
    with urllib.request.urlopen(request, timeout=20) as answer:
        return json.load(answer)


def find_passed(tree):
    """이 트리를 통과시킨 PR 실행의 (PR 번호, 주소). 없으면 None."""
    record = re.compile(rf"통과한 트리 {tree} · PR (\d+)")
    runs = api(f"workflows/{WORKFLOW}/runs?event=pull_request&status=success&per_page={CANDIDATES}")["workflow_runs"]
    for run in runs:
        # 🔴 포크 PR 은 자기 ci.yml 로 돌아서 이 이름을 꾸며 낼 수 있다 — 머리가 우리 저장소인 실행만 믿는다.
        ours = (run["head_repository"] or {}).get("full_name") == os.environ["GITHUB_REPOSITORY"]
        if not (ours and run["event"] == "pull_request" and run["conclusion"] == "success"
                and run["path"] == f".github/workflows/{WORKFLOW}"):
            continue
        for job in api(f"runs/{run['id']}/jobs")["jobs"]:
            if job["name"] != JOB or job["conclusion"] != "success":
                continue
            for step in job["steps"]:
                found = record.fullmatch(step["name"])
                if found and step["conclusion"] == "success":
                    return found.group(1), run["html_url"]
    return None


def decide():
    """(건너뛰나, 까닭)."""
    event = os.environ["GITHUB_EVENT_NAME"]
    if event != "push":
        return False, f"병합이 아니라 `{event}` 로 시작했다."
    if git("rev-parse", "HEAD^1") != os.environ["BEFORE_SHA"]:
        return False, "한 번에 들어온 것이 병합 하나가 아니다."
    tree = git("rev-parse", "HEAD^{tree}")
    passed = find_passed(tree)
    if passed is None:
        return False, f"트리 `{tree}` 를 통과시킨 PR 실행을 최근 {CANDIDATES}개에서 찾지 못했다."
    proof = f"트리 `{tree}` 는 PR {passed[0]} 의 [자동 검사]({passed[1]})에서 이미 끝까지 통과했다."
    changed = git("diff", "--name-only", "HEAD^1", "HEAD", "--", *HOW_WE_CHECK).split("\n")
    if changed != [""]:
        return False, f"이 병합이 검사 방법을 바꿨다({', '.join(changed)}). 참고: {proof}"
    return True, proof


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    try:
        skip, why = decide()
    except Exception as error:  # 무엇이 잘못돼도 긴 검사를 돌리면 안전하다
        skip, why = False, f"확인하지 못했다({type(error).__name__}: {error})."
    text = f"**긴 검사를 {'건너뛴다' if skip else '다 돌린다'}** — {why}"
    print(text)
    with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
        summary.write(text + "\n")
    with open(os.environ["GITHUB_OUTPUT"], "a", encoding="utf-8") as output:
        output.write(f"skip={'true' if skip else 'false'}\n")


if __name__ == "__main__":
    main()
