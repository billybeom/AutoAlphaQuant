#!/usr/bin/env python3
"""ci_same_tree.py(main 의 긴 검사를 건너뛸지 판정) 자가 시험 — 설계 13 §8 R480 · 미결 701.

무엇을 하나: 작은 가짜 git 저장소와 가짜 GitHub 서버(이 PC 안)를 만들고 판정 스크립트를 그대로 부른다.
  «건너뜀»은 똑같은 트리가 우리 저장소의 PR 에서 끝까지 통과했을 때 하나뿐이고, 나머지는 모두 «다 돌림»이어야 한다.
  ci.yml 이 남기는 이름과 스크립트가 찾는 이름이 어긋나지 않는지도 본다(어긋나면 조용히 늘 다 돈다).
어떻게 부르나: python3 tool/ci_same_tree_selftest.py   (성공 = exit 0 · 저장소 파일은 건드리지 않는다)
"""
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

HERE = Path(__file__).resolve().parent
TOOL = HERE / "ci_same_tree.py"
CI_YML = (HERE.parent / ".github/workflows/ci.yml").read_text(encoding="utf-8")
REPO = "me/app"
OTHER_TREE = "0123456789abcdef0123456789abcdef01234567"
sys.stdout.reconfigure(encoding="utf-8")

bad = 0


def check(name, passed, detail=""):
    global bad
    print(("✓ " if passed else "✗ ") + name + ("" if passed or not detail else f" — {detail}"))
    bad += not passed


# ── ci.yml 과 이어진 자리 ────────────────────────────────────────────────────
build = CI_YML[CI_YML.index("\n  build:"):]
JOB = re.search(r"^    name: (.+)$", build, re.M).group(1)
STEPS = re.findall(r"^      - (?:name|uses): (.+)$", build, re.M)
RECORD = STEPS[-1].strip('"')
check("ci.yml: 긴 검사의 맨 끝 단계가 트리를 남긴다", "steps.tree.outputs.value" in RECORD, RECORD)
check("ci.yml: 시험 단계가 그 앞에 있다", "melos run test\n" in build[:build.index(STEPS[-1])])
# 🔴 `== 'false'` 로 바꾸면 판정이 죽었을 때 긴 검사가 안 돈다 — «true 가 아니면 돈다»여야 한다.
check("ci.yml: 판정이 «true» 가 아니면 긴 검사가 돈다",
      "    if: ${{ !cancelled() && needs.same-tree.outputs.skip != 'true' }}\n" in build)


def record_name(tree, pr=543):
    name = re.sub(r"\$\{\{ *steps\.tree\.outputs\.value *\}\}", tree, RECORD)
    return re.sub(r"\$\{\{ *github\.event\.pull_request\.number *\}\}", str(pr), name)


# ── 가짜 저장소 ──────────────────────────────────────────────────────────────
work = Path(tempfile.mkdtemp())
repo = work / "repo"
repo.mkdir()


def git(*args):
    done = subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "core.autocrlf=false",
                           "-c", "commit.gpgsign=false", *args], cwd=repo, capture_output=True, encoding="utf-8", check=True)
    return done.stdout.strip()


def commit(path, text):
    """커밋 하나 = (커밋, 트리, 그 커밋을 꺼내 둔 폴더)."""
    (repo / path).parent.mkdir(parents=True, exist_ok=True)
    (repo / path).write_text(text, encoding="utf-8")
    git("add", "-A")
    git("commit", "-qm", path)
    sha, tree = git("rev-parse", "HEAD", "HEAD^{tree}").split()
    git("worktree", "add", "-q", "--detach", str(work / sha), sha)
    return sha, tree, work / sha


# ── 가짜 GitHub — 경우마다 주소 앞에 번호를 붙여 따로 답한다 ─────────────────
CASES = []


class Api(BaseHTTPRequestHandler):
    def do_GET(self):
        url = urlsplit(self.path)
        number, path = re.fullmatch(r"/(\d+)(/.*)", url.path).groups()
        case = CASES[int(number)]
        kind = "jobs" if path.endswith("/jobs") else "runs"
        status, body = 200, None
        if kind in case["fail"]:
            status, body = case["fail"][kind]
        elif self.headers.get("Authorization") != "Bearer t0ken":
            status, body = 401, "{}"
        elif path == f"/repos/{REPO}/actions/workflows/ci.yml/runs":
            query = parse_qs(url.query)
            wanted = query.get("event") == ["pull_request"] and query.get("status") == ["success"]
            # 거르기를 부탁했는지만 보고, 답은 거르지 않고 준다 — 받은 것을 스크립트가 다시 확인해야 한다.
            body = json.dumps({"workflow_runs": case["runs"] if wanted else []})
        elif m := re.fullmatch(rf"/repos/{REPO}/actions/runs/(\d+)/jobs", path):
            body = json.dumps({"jobs": case["jobs"][int(m.group(1))]})
        else:
            status, body = 404, "{}"
        self.send_response(status)
        self.end_headers()
        self.wfile.write(body.encode("utf-8"))

    def log_message(self, *args):
        pass


server = ThreadingHTTPServer(("127.0.0.1", 0), Api)
threading.Thread(target=server.serve_forever, daemon=True).start()
URL = f"http://127.0.0.1:{server.server_port}"


def run(run_id=7, **changes):
    return {"id": run_id, "event": "pull_request", "status": "completed", "conclusion": "success",
            "path": ".github/workflows/ci.yml", "head_repository": {"full_name": REPO},
            "html_url": f"https://github.com/{REPO}/actions/runs/{run_id}", **changes}


def job(step, name=JOB, conclusion="success", step_conclusion="success"):
    return [{"name": name, "conclusion": conclusion,
             "steps": [{"name": "테스트", "conclusion": "success"}, {"name": step, "conclusion": step_conclusion}]}]


def case(name, skip, *words, cwd, before, runs=None, jobs=None, fail=None, event="push", api=None):
    """경우 하나를 적어 둔다 — skip = 건너뛰어야 하나, words = 요약에 있어야 할 글."""
    CASES.append({"name": name, "skip": skip, "words": words, "cwd": cwd, "before": before, "jobs": jobs or {},
                  "runs": [run()] if runs is None else runs, "fail": fail or {}, "event": event,
                  "api": api or f"{URL}/{len(CASES)}"})


def judge(number):
    """판정 스크립트를 그대로 부르고 (맞았나, 본 것)을 돌려준다."""
    c = CASES[number]
    out, summary = work / f"{number}.out", work / f"{number}.md"
    env = {**os.environ, "GITHUB_API_URL": c["api"], "GITHUB_REPOSITORY": REPO, "GITHUB_TOKEN": "t0ken",
           "GITHUB_EVENT_NAME": c["event"], "BEFORE_SHA": c["before"], "GITHUB_OUTPUT": str(out),
           "GITHUB_STEP_SUMMARY": str(summary), "NO_PROXY": "127.0.0.1"}
    done = subprocess.run([sys.executable, str(TOOL)], cwd=c["cwd"], env=env, capture_output=True)
    if done.returncode != 0:
        return False, f"exit {done.returncode} {done.stderr.decode('utf-8', 'replace')[-300:]}"
    said, text = out.read_text(encoding="utf-8"), summary.read_text(encoding="utf-8")
    return said == f"skip={str(c['skip']).lower()}\n" and all(w in text for w in c["words"]), f"{said!r} {text}"


try:
    git("init", "-q", "-b", "main")
    a, _, _ = commit("a.txt", "1")
    b, tree, at_b = commit("a.txt", "2")
    c, tree_c, at_c = commit(".github/workflows/ci.yml", "x")
    d, tree_d, at_d = commit("tool/ci_same_tree.py", "x")
    e, tree_e, at_e = commit("a.txt", "3")
    shallow = work / "shallow"
    git("clone", "-q", "--depth", "1", repo.as_uri(), str(shallow))

    B = {"cwd": at_b, "before": a}  # 보통의 병합 하나
    same = {7: job(record_name(tree))}
    NOT_FOUND, FAILED = "찾지 못했다", "확인하지 못했다"

    case("같은 트리가 PR 에서 통과했다 = 건너뜀", True, "PR 543", "/actions/runs/7", **B, jobs=same)
    case("앞 후보가 다르면 다음 후보를 본다", True, "/actions/runs/7", **B, runs=[run(8), run(7)],
         jobs={8: job(record_name(OTHER_TREE)), **same})

    case("트리가 다르다", False, NOT_FOUND, **B, jobs={7: job(record_name(OTHER_TREE))})
    case("통과한 PR 실행이 하나도 없다", False, NOT_FOUND, **B, runs=[])
    case("트리를 남기지 않은 옛 실행", False, NOT_FOUND, **B, jobs={7: job("테스트")})
    case("이름 뒤에 딴 글자가 붙었다", False, NOT_FOUND, **B, jobs={7: job(record_name(tree) + " x")})
    case("긴 검사가 아닌 잡이 남긴 이름", False, NOT_FOUND, **B, jobs={7: job(record_name(tree), name="딴 잡")})

    case("실패한 실행", False, NOT_FOUND, **B, runs=[run(conclusion="failure")], jobs=same)
    case("취소된 실행", False, NOT_FOUND, **B, runs=[run(conclusion="cancelled")], jobs=same)
    case("아직 도는 실행", False, NOT_FOUND, **B, runs=[run(status="in_progress", conclusion=None)], jobs=same)
    case("긴 검사 잡이 실패했다", False, NOT_FOUND, **B, jobs={7: job(record_name(tree), conclusion="failure")})
    case("남기는 단계를 건너뛰었다", False, NOT_FOUND, **B, jobs={7: job(record_name(tree), step_conclusion="skipped")})

    case("포크 PR 이 같은 트리를 적었다", False, NOT_FOUND, **B, runs=[run(head_repository={"full_name": "evil/app"})], jobs=same)
    case("지워진 포크(머리 저장소 없음)", False, NOT_FOUND, **B, runs=[run(head_repository=None)], jobs=same)
    case("손으로 돌린 실행이 남긴 이름", False, NOT_FOUND, **B, runs=[run(event="workflow_dispatch")], jobs=same)
    case("딴 워크플로의 실행", False, NOT_FOUND, **B, runs=[run(path=".github/workflows/x.yml")], jobs=same)

    case("실행 목록 = 서버 오류", False, FAILED, **B, jobs=same, fail={"runs": (500, "{}")})
    case("실행 목록 = 권한 없음", False, FAILED, **B, jobs=same, fail={"runs": (403, "{}")})
    case("잡 목록 = 없음", False, FAILED, **B, jobs=same, fail={"jobs": (404, "{}")})
    case("답이 JSON 이 아니다", False, FAILED, **B, jobs=same, fail={"runs": (200, "<html>")})
    case("답의 꼴이 다르다", False, FAILED, **B, jobs=same, fail={"runs": (200, "[]")})
    case("서버에 닿지 않는다", False, FAILED, **B, jobs=same, api="http://127.0.0.1:9")

    case("손으로 돌린 main", False, "workflow_dispatch", **B, jobs=same, event="workflow_dispatch")
    # 마지막 커밋만 보면 멀쩡하지만 그 앞 커밋이 판정 스크립트를 바꿨다.
    case("커밋 둘이 한 번에 들어왔다", False, "병합 하나가 아니다", cwd=at_e, before=c, jobs={7: job(record_name(tree_e))})
    case("앞 커밋을 모른다", False, "병합 하나가 아니다", cwd=at_b, before="", jobs=same)
    case("앞 커밋을 받아 오지 않았다", False, FAILED, cwd=shallow, before=d, jobs={7: job(record_name(tree_e))})
    case("ci.yml 이 바뀐 병합은 트리가 같아도 다 돌린다", False, ".github/workflows/ci.yml", "PR 543", "/actions/runs/7",
         cwd=at_c, before=b, jobs={7: job(record_name(tree_c))})
    case("판정 스크립트가 바뀐 병합은 트리가 같아도 다 돌린다", False, "tool/ci_same_tree.py", "PR 543", "/actions/runs/7",
         cwd=at_d, before=c, jobs={7: job(record_name(tree_d))})

    with ThreadPoolExecutor(8) as pool:
        for one, (passed, seen) in zip(CASES, pool.map(judge, range(len(CASES)))):
            check(one["name"], passed, seen)
finally:
    server.shutdown()
    for path in work.rglob("*"):  # 윈도우: git 이 만든 파일은 읽기 전용이라 그대로는 지워지지 않는다
        os.chmod(path, 0o700)
    shutil.rmtree(work)

print("\n" + ("❌ 자가 시험 실패" if bad else "✅ 같은 트리 판정 자가 시험 통과"))
sys.exit(1 if bad else 0)
