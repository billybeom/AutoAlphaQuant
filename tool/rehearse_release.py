#!/usr/bin/env python3
"""폰에 새 판을 깔기 전 예행연습 — 명령 하나로(설계 13 §8 R443 · R482).

하는 일: 폰에 깔린 판의 코드로 폰과 같은 차례의 장부를 만들고, 새 판이 그 장부를 이어받아 승인 → 전환 → 확정 → 첫 주문 →
3월 주문까지 가는지 본다. 이어서 이름 붙은 갈래 · 무작위 고장 · 한 해 모의를 돌리고 한 장으로 요약한다.

    python tool/rehearse_release.py --out C:/Work/jan-out

자주 쓰는 것
    --old REF            폰에 깔린 판(기본 = 판 688 `2e4f2263`)
    --new REF            깔 판(기본 = origin/main)
    --merge REF          아직 병합되지 않은 가지를 로컬에서만 합친다(여러 번)
    --only old,road      그 단계만(아래 «단계»)
    --lanes 2            나란히 돌릴 수(작업 폴더도 그만큼 만든다)
    --resume             도중에 멈췄을 때 — 같은 커밋에서 이미 통과한 묶음은 건너뛴다
    --clean              끝나고 이 도구가 만든 작업 폴더를 지운다(기본 = 남긴다)

단계: setup → old → road(🔴 문 — 설정 지문이나 장부의 사실이 다르면 여기서 멈춘다) → cases · seeds · faults · year · suites

🔴 시험은 가짜 증권사 · 가짜 키로만 돈다. 바깥으로 나가는 것은 `git fetch` 와 의존 받기뿐이다.
🔴 같은 작업 폴더에서 시험 둘을 함께 돌리지 않는다(Windows 가 `sqlite3.dll` 을 잡는다) — 그래서 줄마다 폴더가 하나다.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import queue
import shutil
import subprocess
import sys
import threading
import time
from pathlib import Path

APP = "apps/app_operator_android"
JAN = f"{APP}/test/engine/january_candidate_test.dart"
HELPER = f"{APP}/test/app/handover_screen.dart"
LOCK_FILE = f"{APP}/pubspec.lock"
CONTRACTS = "packages/domain_contracts"
SUITES = ("packages/core_engine", "packages/data_sync", "packages/trading_runtime")
FAULTS = "test/engine/live_random_faults_test.dart"
YEAR = "test/engine/sim_full_year_test.dart"
CASES = 89  # 이름 붙은 갈래의 수 — 줄면 조용히 덜 돈 것이다
GATES = ("01-16 켠 뒤", "01-22 12:59", "01-22 13:01")  # 두 판을 견주는 때
TEXT_ONLY = ("승인 화면", "체험", "체험 다섯", "운영 홈")  # 화면 글 — 고칠 때마다 바뀐다. 다르면 보여 주고, 막지는 않는다
YEARS = ("평온한 한 해", "9월에 시작한 한 해", "크게 떨어졌다 돌아온 해", "종가가 며칠씩 비는 해", "나스닥이 크게 오르고")
STUB = """// 예행연습 대역 — 이 판에는 확정 앞 화면 도우미가 없다. 옛 장부 만들기는 확정까지 가지 않는다.
import 'package:app_operator_android/app/operator_handover.dart';
import 'package:app_operator_android/app/operator_runtime.dart';

Future<void> openHandoverScreen(OperatorRuntime rt, OperatorHandover handover) =>
    throw UnsupportedError('옛 판에서는 확정하지 않는다');
"""

LOCK = threading.Lock()


def say(line: str) -> None:
    with LOCK:
        print(f"{time.strftime('%H:%M:%S')} {line}", flush=True)


def run(cmd: list[str], cwd: Path, log: Path | None = None, env: dict[str, str] | None = None) -> int:
    exe = shutil.which(cmd[0])
    if exe is None:
        raise SystemExit(f"❌ {cmd[0]} 를 찾지 못했다")
    out = log.open("w", encoding="utf-8") if log else subprocess.DEVNULL
    try:
        return subprocess.run(
            [exe, *cmd[1:]],
            cwd=cwd,
            stdin=subprocess.DEVNULL,  # 🔴 없으면 Windows 에서 멈춰 설 수 있다
            stdout=out,
            stderr=subprocess.STDOUT,
            env={**os.environ, **(env or {})},
        ).returncode
    finally:
        if log:
            out.close()


def git(repo: Path, *args: str) -> str:
    return subprocess.run(
        ["git", *args], cwd=repo, check=True, capture_output=True, text=True, encoding="utf-8"
    ).stdout.strip()


# ── 준비 ──


def ensure_worktree(repo: Path, path: Path, ref: str, made: list[Path], keep: bool) -> bool:
    """[path] 를 [ref] 로 맞춘다. [keep] = 사람이 준 폴더라 옮기지 않는다. 커밋을 새로 맞췄으면 True."""
    if not path.exists():
        git(repo, "worktree", "add", "-q", "--detach", str(path), ref)
        made.append(path)
        return True
    if keep:
        return False
    # 🔴 지난번에 쓴 폴더를 그대로 두면 옛 커밋을 시험하고 «통과»라고 말한다 — 이번 커밋으로 옮긴다.
    for name in (JAN, HELPER):
        if git(path, "ls-files", "--others", "--", name):
            (path / name).unlink()
    if git(path, "status", "--porcelain"):
        raise SystemExit(f"❌ {path} 에 고친 것이 있다 — 치우고 다시 부른다")
    git(path, "checkout", "-q", "--detach", git(repo, "rev-parse", ref))
    return True


def prepare(path: Path, logs: Path, more: tuple[str, ...], lock: Path) -> str | None:
    """의존 받기 · 코드 생성 — 같은 커밋에서 이미 마쳤으면 건너뛴다."""
    stamp = path / ".dart_tool/rehearse_release"
    # 판 698 앞의 판에는 잠금 파일이 없다 — 그대로 받으면 날이 갈수록 다른 의존으로 지어진다. 새 판의 것을 빌린다.
    if not git(path, "ls-files", "--", LOCK_FILE):
        shutil.copyfile(lock, path / LOCK_FILE)
    ready = f"{git(path, 'rev-parse', 'HEAD')} {' '.join(more)}"
    if stamp.exists() and stamp.read_text(encoding="utf-8") == ready:
        return None
    n = path.name
    # melos 없이 — 경로 의존이라 묶음마다 `pub get` 이면 된다(전역 melos 판에 기대지 않는다).
    for pub in (CONTRACTS, APP, *more):
        log = logs / f"{n}-pub-{Path(pub).name}.log"
        if run(["flutter", "pub", "get"], path / pub, log):
            return f"의존 받기 실패 — {log}"
    if run(["dart", "run", "build_runner", "build"], path / CONTRACTS, logs / f"{n}-gen.log"):
        return f"코드 생성 실패 — {logs / f'{n}-gen.log'}"
    stamp.parent.mkdir(exist_ok=True)
    stamp.write_text(ready, encoding="utf-8")
    return None


# ── 시험 하나 ──


class Job:
    def __init__(self, name: str, test: str, env: dict[str, str], args: list[str] | None = None, want: int = 1,
                 lines: int | None = None, cwd: str = APP, dart: bool = False):
        self.name, self.test, self.env, self.args = name, test, env, args or []
        self.want = want  # 적어도 이만큼은 실제로 돌아야 한다 — «건너뜀»은 초록으로 보인다
        self.lines = lines  # 결과 글의 «통과» 줄 수
        self.cwd, self.dart = cwd, dart
        self.ok: bool | None = None
        self.seconds = 0
        self.note = ""

    def key(self, tree: Path, old: Path) -> str:
        """무엇을 돌렸나 — 판 둘 · 시험 파일 · 씨앗이 모두 같아야 «이미 통과»다."""
        body = hashlib.sha256((tree / JAN).read_bytes()).hexdigest()[:12]
        return " ".join([git(old, "rev-parse", "HEAD"), git(tree, "rev-parse", "HEAD"), body, *self.args, *map(str, self.env.items())])


def go(job: Job, tree: Path, out: Path, old: Path, resume: bool) -> None:
    logs = out / "log"
    passed_before = logs / f"{job.name}.passed"
    key = job.key(tree, old)
    if resume and passed_before.exists():
        was = json.loads(passed_before.read_text(encoding="utf-8"))
        if was["key"] == key:
            job.ok, job.seconds, job.note = True, was["seconds"], was["note"]
            say(f"↪ {job.name} — 이미 통과했다 · {job.note}")
            return
    passed_before.unlink(missing_ok=True)
    report = logs / f"{job.name}.json"
    text = out / f"{job.name}.txt"
    for stale in (report, text, out / f"{job.name}-자세히.txt"):
        stale.unlink(missing_ok=True)
    tool = ["dart", "test"] if job.dart else ["flutter", "test", "--no-pub"]
    env = {"AAQ_JAN_OUT": out.as_posix(), "AAQ_JAN_NAME": job.name, **job.env}
    if job.test == FAULTS:
        env["AAQ_FAULT_OUT"] = text.as_posix()
    started = time.time()
    code = run(
        [*tool, "--file-reporter", f"json:{report.as_posix()}", *([job.test] if job.test else []), *job.args],
        tree / job.cwd,
        logs / f"{job.name}.log",
        env,
    )
    job.seconds = round(time.time() - started)
    passed = failed = skipped = 0
    broken: list[str] = []
    names: dict[int, str] = {}
    if report.exists():
        for line in report.read_text(encoding="utf-8").splitlines():
            try:
                e = json.loads(line)
            except ValueError:
                continue
            if e.get("type") == "testStart":
                names[e["test"]["id"]] = e["test"]["name"]
            if e.get("type") == "testDone" and not e.get("hidden"):
                if e.get("skipped"):
                    skipped += 1
                elif e.get("result") == "success":
                    passed += 1
                else:
                    failed += 1
                    broken.append(names.get(e["testID"], "?"))
    parts = [f"통과 {passed} · 실패 {failed} · 건너뜀 {skipped}"]
    job.ok = code == 0 and failed == 0 and passed >= job.want
    if passed < job.want:
        parts.append(f"❌ {job.want}개는 돌아야 한다")
    if job.lines is not None:
        body = text.read_text(encoding="utf-8").splitlines() if text.exists() else []
        verdicts = [w for x in body if (w := verdict_of(x))]
        good, bad = verdicts.count("통과"), verdicts.count("실패")
        parts.append(f"일정 {good + bad}개 가운데 실패 {bad}")
        if good + bad != job.lines:
            parts.append(f"❌ {job.lines}개가 돌아야 한다")
        if good != job.lines:
            job.ok = False
    if broken:
        parts.append("실패한 시험: " + " / ".join(broken[:5]))
    job.note = " · ".join(parts)
    if job.ok:
        passed_before.write_text(json.dumps({"key": key, "seconds": job.seconds, "note": job.note}), encoding="utf-8")
    say(f"{'✅' if job.ok else '❌'} {job.name} {job.seconds // 60}분 {job.seconds % 60}초 — {job.note}")


def verdict_of(line: str) -> str | None:
    """결과 글 한 줄의 판정 — «통과 S0a …»(예행연습) · «실전 씨앗 7 통과 …»(무작위 고장)."""
    words = line.split(" ")
    if words[0] in ("통과", "실패"):
        return words[0]
    if words[0] in ("실전", "모의"):
        return next((w for w in words if w in ("통과", "실패")), None)
    return None


def seeds_of(text: str) -> list[int]:
    out: list[int] = []
    for part in text.split(","):
        if "-" in part:
            a, b = part.split("-")
            out += range(int(a), int(b) + 1)
        elif part.strip():
            out.append(int(part))
    return out


def chunks(text: str, size: int) -> list[str]:
    every = seeds_of(text)
    return [",".join(map(str, every[i : i + size])) for i in range(0, len(every), size)]


# ── 두 판 견주기 ──


def leaves(a: object, b: object, path: str = "") -> list[tuple[str, object, object]]:
    if isinstance(a, dict) and isinstance(b, dict):
        return [x for k in sorted({*a, *b}) for x in leaves(a.get(k), b.get(k), f"{path}/{k}")]
    if isinstance(a, list) and isinstance(b, list) and len(a) == len(b):
        return [x for i, (p, q) in enumerate(zip(a, b)) for x in leaves(p, q, f"{path}[{i}]")]
    return [] if a == b else [(path, a, b)]


def states(item: object) -> list[str]:
    """«체험 다섯» 줄(«월말 정기 리밸런싱 1회: PASSED · 까닭»)의 상태만 — 글은 바뀌어도 되지만 상태는 장부의 사실이다."""
    return [x.split(": ")[1].split(" · ")[0] for x in item if isinstance(x, str)] if isinstance(item, list) else []


def compare(out: Path) -> tuple[bool, list[str]]:
    old = json.loads((out / "old.json").read_text(encoding="utf-8"))
    new = json.loads((out / "new.json").read_text(encoding="utf-8"))
    lines: list[str] = []
    facts = texts = items = 0
    for when in GATES:
        for item in old[when]:
            items += 1
            diff = leaves(old[when][item], new[when].get(item))
            if not diff:
                continue
            is_text = item in TEXT_ONLY and states(old[when][item]) == states(new[when].get(item))
            texts, facts = texts + is_text, facts + (not is_text)
            lines.append(f"{'글' if is_text else '🔴 사실'} 다름 — {when} · {item}")
            for path, a, b in diff:
                lines.append(f"    {path}")
                lines.append(f"      옛 {json.dumps(a, ensure_ascii=False)}")
                lines.append(f"      새 {json.dumps(b, ensure_ascii=False)}")
    prints = [d[w]["설정 지문"] for d in (old, new) for w in GATES]
    same = len(set(prints)) == 1 and prints[0] is not None
    shape = new["표 모양 앞"] == new["표 모양 뒤"]
    handed = new["표 모양 앞"] != "-"  # 옛 장부가 없으면 시험은 새 판으로 장부를 새로 만든다 — 그것은 이어받기가 아니다
    asked = old["12:59 승인"] and new["12:59 승인"] and old["13:01 승인"] is None and new["13:01 승인"] is None
    head = [
        f"{'✅' if same else '🔴'} 설정 지문 {' · '.join(sorted({str(p) for p in prints}))}"
        + ("" if same else " — 다르다. 30일 냉각이 다시 시작된다. 폰에 깔지 않는다"),
        f"{'✅' if facts == 0 else '🔴'} 견준 항목 {items} · 장부의 사실이 다른 것 {facts} · 화면 글이 다른 것 {texts}",
        f"{'✅' if shape else '🟡' if handed else '🔴'} 표 모양 "
        + ("그대로(이주 0)" if shape else "바뀜(이주 있음)" if handed else "옛 장부가 없었다 — 이어받지 않았다"),
        f"{'✅' if asked else '🔴'} 승인 12:59 = {new['12:59 승인'] or '됨'} · 13:01 = {new['13:01 승인'] or '됨'}",
    ]
    return bool(same and facts == 0 and asked and handed), head + lines


# ── 차례 ──


def main() -> int:
    for s in (sys.stdout, sys.stderr):
        s.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--out", required=True, type=Path, help="결과 폴더(저장소 밖)")
    ap.add_argument("--repo", type=Path, default=Path(__file__).resolve().parent.parent)
    ap.add_argument("--work", type=Path, help="작업 폴더 이름의 앞부분(기본 = 결과 폴더 옆 <결과>-work)")
    ap.add_argument("--old", default="2e4f2263")
    ap.add_argument("--new", default="origin/main")
    ap.add_argument("--merge", action="append", default=[])
    ap.add_argument("--only", default="")
    ap.add_argument("--lanes", type=int, default=2)
    ap.add_argument("--jan-seeds", default="1-120")
    ap.add_argument("--live-seeds", default="1-60")
    ap.add_argument("--sim-seeds", default="1-20")
    ap.add_argument("--test-file", type=Path, help="예행연습 시험 파일(기본 = 깔 판에 든 것, 없으면 도구 옆의 것)")
    ap.add_argument("--trees", help="이미 만든 폴더를 쓴다 — 옛판,새판1,새판2(새판들은 같은 커밋)")
    ap.add_argument("--resume", action="store_true")
    ap.add_argument("--clean", action="store_true")
    a = ap.parse_args()

    out: Path = a.out.resolve()
    logs = out / "log"
    logs.mkdir(parents=True, exist_ok=True)
    work = (a.work or out.parent / f"{out.name}-work").resolve()
    only = {x for x in a.only.split(",") if x}

    def want(step: str) -> bool:
        return not only or step in only

    free = shutil.disk_usage(out).free / 2**30
    if free < 10:
        raise SystemExit(f"❌ 디스크 여유 {free:.0f}GB — 10GB 는 있어야 한다")
    began = time.time()

    # setup — 폴더 = 옛 판 하나 + 새 판 줄마다 하나.
    made: list[Path] = []
    old = work.with_name(f"{work.name}-old")
    lanes = [work.with_name(f"{work.name}-{i + 1}") for i in range(a.lanes)]
    if a.trees:
        old, *lanes = (Path(x).resolve() for x in a.trees.split(","))
    git(a.repo, "fetch", "-q", "origin")
    keep = bool(a.trees)
    ensure_worktree(a.repo, old, a.old, made, keep)
    if ensure_worktree(a.repo, lanes[0], a.new, made, keep):
        for ref in a.merge:
            git(lanes[0], "merge", "-q", "--no-ff", "-m", f"예행연습 — {ref} 합침(로컬 전용)", ref)
    head = git(lanes[0], "rev-parse", "HEAD")
    for lane in lanes[1:]:
        ensure_worktree(a.repo, lane, head, made, keep)
        if git(lane, "rev-parse", "HEAD") != head:
            raise SystemExit(f"❌ {lane} 가 {lanes[0]} 와 다른 커밋이다")
    label = f"{head[:8]} · 트리 {git(lanes[0], 'rev-parse', 'HEAD^{tree}')[:8]}"
    say(f"옛 판 {git(old, 'rev-parse', '--short=8', 'HEAD')} → 새 판 {label} · 여유 {free:.0f}GB")
    for tree in (old, *lanes):
        if problem := prepare(tree, logs, SUITES if want("suites") and tree != old else (), lanes[0] / LOCK_FILE):
            raise SystemExit(f"❌ {tree.name} {problem}")
    # 깔 판에 이 시험이 없으면(이 도구가 들어오기 전의 판) 도구 옆의 것을 쓴다.
    source = a.test_file or next((p for p in (lanes[0] / JAN, Path(__file__).resolve().parent.parent / JAN) if p.exists()), None)
    if source is None:
        raise SystemExit(f"❌ {JAN} 을 찾지 못했다 — --test-file 로 준다")
    body = source.read_bytes()
    for tree in (old, *lanes):
        if not (tree / JAN).exists() or (tree / JAN).read_bytes() != body:
            (tree / JAN).write_bytes(body)
    helper = old / HELPER
    if not helper.exists():
        helper.write_text(STUB, encoding="utf-8")
    say(f"준비 끝 {round((time.time() - began) / 60)}분")

    done: list[Job] = []
    jan = JAN.removeprefix(f"{APP}/")
    if want("old"):
        done.append(Job("old", jan, {"AAQ_JAN_ROLE": "old"}, want=2))
        go(done[-1], old, out, old, a.resume)
    if want("road") and all(j.ok for j in done):
        job = Job("road", jan, {"AAQ_JAN_ROLE": "road"}, want=2)
        done.append(job)
        go(job, lanes[0], out, old, a.resume)
        if job.ok:
            ok, lines = compare(out)
            (out / "compare.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")
            for line in lines[:4]:
                say(line)
            job.note += " · " + lines[1][2:]
            job.ok = bool(job.ok) and ok

    if all(j.ok for j in done):
        todo: list[Job] = []
        if want("suites"):
            todo.append(Job("suite-app", "", {}, want=1000))  # 가장 길다(한 시간 남짓) — 맨 뒤에 두면 다른 줄이 놀며 기다린다
        if want("year"):
            todo += [
                Job(f"year-{i + 1}", YEAR, {"AAQ_SIM_FULL_YEAR": "1"}, ["--plain-name", f"한 해 전체 {y}"])
                for i, y in enumerate(YEARS)
            ]
        if want("suites"):
            todo += [Job(f"suite-{p.split('/')[1]}", "", {}, want=100, cwd=p, dart=True) for p in SUITES]
        if want("cases"):
            todo.append(Job("cases", jan, {"AAQ_JAN_CASES": "all"}, lines=CASES))
        if want("faults"):
            for kind, var, seeds in (
                ("live", "AAQ_FAULT_SEEDS", a.live_seeds),
                ("sim", "AAQ_FAULT_SIM_SEEDS", a.sim_seeds),
            ):
                todo += [
                    Job(f"faults-{kind}-{i + 1}", FAULTS, {var: c}, ["--plain-name", "많은 씨앗"], lines=len(seeds_of(c)))
                    for i, c in enumerate(chunks(seeds, 30))
                ]
        if want("seeds"):
            todo += [
                Job(f"seeds-{i + 1}", jan, {"AAQ_JAN_SEEDS": c}, lines=len(seeds_of(c)))
                for i, c in enumerate(chunks(a.jan_seeds, 60))
            ]
        line: queue.Queue[Job] = queue.Queue()
        for job in todo:
            line.put(job)

        def worker(tree: Path) -> None:
            while True:
                try:
                    job = line.get_nowait()
                except queue.Empty:
                    return
                go(job, tree, out, old, a.resume)

        threads = [threading.Thread(target=worker, args=(lane,)) for lane in lanes]
        for t in threads:
            t.start()
        for t in threads:
            t.join()
        done += todo

    minutes = round((time.time() - began) / 60)
    bad = [j for j in done if not j.ok]
    summary = [
        f"# 예행연습 요약 — {time.strftime('%Y-%m-%d %H:%M')}",
        "",
        f"옛 판 `{a.old}` → 새 판 `{label}`" + (f" · 로컬에서 합친 가지 {', '.join(a.merge)}" if a.merge else ""),
        "",
        f"**{'✅ 실패 0' if not bad else f'❌ 실패 {len(bad)} — 폰에 깔기 전에 하나씩 가린다'}** · 걸린 시간 {minutes}분",
        "",
        "| 시험 | 결과 | 걸린 시간 | 개수 |",
        "|---|---|---|---|",
        *(f"| {j.name} | {'✅' if j.ok else '❌'} | {j.seconds // 60}분 {j.seconds % 60}초 | {j.note} |" for j in done),
        "",
    ]
    if (out / "compare.txt").exists():
        summary += ["## 폰 장부 이어받기", "", *(out / "compare.txt").read_text(encoding="utf-8").splitlines()[:4], ""]
    (out / "summary.md").write_text("\n".join(summary), encoding="utf-8")
    say(f"{'✅ 실패 0' if not bad else '❌ 실패 ' + ' · '.join(j.name for j in bad)} · {minutes}분 · {out / 'summary.md'}")
    if a.clean and not bad:
        for tree in made if keep else (old, *lanes):  # 사람이 준 폴더는 이번에 새로 만든 것만 지운다
            git(a.repo, "worktree", "remove", "--force", str(tree))
    return 1 if bad else 0


if __name__ == "__main__":
    raise SystemExit(main())
