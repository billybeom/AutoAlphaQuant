#!/usr/bin/env python3
"""preview_screens.py — 화면을 폰에서 보이는 모양 그대로(공용 테마 · Pretendard) 밝은 · 어두운 두 벌로 그린다.

왜 있나: 위젯 골든은 기본 테마 · 시험 글꼴로 찍는 «배치 계약»이라 실제 색과 글자가 보이지 않는다.
  새 화면이나 바꾼 화면은 커밋하기 전에 이것으로 그려서 눈으로 본다(규칙 = docs/UI_STYLE.md).

쓰는 법(저장소 루트 · bootstrap 과 build:gen 이 끝난 상태):
  python tool/preview_screens.py ui_safety                    그 묶음의 골든 상태 전부
  python tool/preview_screens.py ui_safety:resume,rule_change 고른 골든 시험만(`<이름>_golden_test.dart`)
  python tool/preview_screens.py --text 1.3,2.0 --width 360 ui_safety  큰 글자 · 좁은 폰(글자 배율은 여럿 · 폭 기본 360)
결과: build/preview/<묶음>/<상태>_{light,dark}.png · Pillow 가 있으면 두 모드를 나란히 붙인 sheet_*.png 도.
  큰 글자는 build/preview/<묶음>/x<배율>_w<폭>/ 에 스크롤을 다 편 그림으로 남고, 눈으로 놓치기 쉬운 것을 «점검» 줄로 알린다:
  넘침(줄무늬) · 잘린 글(«…» 이나 칸 밖) · 좁은 글(몇 글자씩 세로로 선 글) · 닿지 않는 단추(화면 밖인데 스크롤이 없거나 다른 것에 덮임).

하는 일: 그 묶음의 test/golden 을 test/zz_preview 로 잠깐 복사해 테마 · 글꼴만 바꿔 그리고, 끝나면 지운다.
🔴 저장소의 골든 사진은 건드리지 않는다 · 같은 묶음의 시험이 도는 동안에는 부르지 않는다.
"""
import re
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / 'build' / 'preview'
SCALE = 2.0
# 큰 글자로 볼 때 본문 높이 — 좁은 폰(780)에서 상태 줄 · 모의 띠 · 앱바 · 시스템 단추 줄을 뺀 몫.
BODY = 600

FONTS = '''
bool _previewFontsLoaded = false;
Future<void> _previewFonts(WidgetTester tester) async {
  if (_previewFontsLoaded) return;
  await tester.runAsync(() async {
    ByteData read(String p) => ByteData.sublistView(File(p).readAsBytesSync());
    final FontLoader text = FontLoader('packages/ui_shell/Pretendard');
    for (final String w in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
      text.addFont(Future<ByteData>.value(read('${Directory.current.path}/../ui_shell/fonts/Pretendard-$w.otf')));
    }
    await text.load();
    final FontLoader icons = FontLoader('MaterialIcons')
      ..addFont(Future<ByteData>.value(read('%s/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')));
    await icons.load();
  });
  _previewFontsLoaded = true;
}
'''

# 큰 글자 점검 — 폰 높이로 줄여 넘침 · 닿지 않는 단추를 보고, 스크롤을 다 편 높이로 늘려 잘린 글을 본 뒤 찍는다.
ZOOM = '''
const double _zoomText = %(text)s;
const double _zoomWidth = %(width)s;

void previewTake(Object? error) {
  if (error != null) debugPrint('점검|-|넘침|${'$error'.split('\\n').first}');
}

Future<void> _zoomShot(String name) async {
  final TestWidgetsFlutterBinding b = TestWidgetsFlutterBinding.instance;
  final TestFlutterView view = b.platformDispatcher.views.first;
  final Set<String> seen = <String>{};
  void note(String kind, String what) {
    final String line = '점검|$name|$kind|${what.replaceAll('\\n', ' ')}';
    if (seen.add(line)) debugPrint(line);
  }

  Future<void> tall(double h) async {
    view.physicalSize = Size(_zoomWidth, h) * view.devicePixelRatio;
    await b.pump();
    await b.pump(const Duration(milliseconds: 400));
    for (Object? e = b.takeException(); e != null; e = b.takeException()) {
      note('넘침', '$e'.split('\\n').first);
    }
  }

  void visit(Element e, {required bool phone}) {
    final RenderObject? r = e.renderObject;
    if (e.widget is RichText && r is RenderParagraph && r.hasSize) {
      final String text = r.text.toPlainText();
      if (r.didExceedMaxLines || r.textSize.width > r.size.width + 0.5 || r.textSize.height > r.size.height + 0.5) {
        note('잘린 글', text);
      }
      if (r.size.width > 0 && r.size.width < 100 && r.getMaxIntrinsicWidth(double.infinity) > r.size.width * 5) {
        note('좁은 글', text);
      }
    }
    final Widget w = e.widget;
    final bool press = switch (w) {
      ButtonStyleButton() => w.enabled,
      InkResponse() => w.onTap != null,
      EditableText() => true,
      _ => false,
    };
    if (phone && press && r is RenderBox && r.hasSize && Scrollable.maybeOf(e, axis: Axis.vertical) == null) {
      final Rect at = r.localToGlobal(Offset.zero) & r.size;
      final Rect screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
      final HitTestResult hit = HitTestResult();
      b.hitTestInView(hit, at.center, view.viewId);
      final bool reached = hit.path.any((HitTestEntry<HitTestTarget> h) {
        RenderObject? o = h.target is RenderObject ? h.target as RenderObject : null;
        while (o != null && o != r) {
          o = o.parent;
        }
        return o == r;
      });
      if (at.top < -0.5 || at.bottom > screen.bottom + 0.5 || at.right > screen.right + 0.5 || !reached) {
        note('닿지 않는 단추', '${w.runtimeType} ${w.key ?? ''} $at');
      }
    }
    e.debugVisitOnstageChildren((Element c) => visit(c, phone: phone));
  }

  final Element root = find.byKey(goldenBoundaryKey).evaluate().single;
  double h = %(body)s;
  await tall(h);
  visit(root, phone: true);
  for (int i = 0; i < 8; i++) {
    double more = 0;
    for (final Element e in find.byType(Scrollable).evaluate()) {
      final ScrollPosition p = ((e as StatefulElement).state as ScrollableState).position;
      if (p.axis == Axis.vertical && p.hasContentDimensions && p.maxScrollExtent > more) more = p.maxScrollExtent;
    }
    if (more < 1) break;
    h += more;
    await tall(h);
  }
  visit(root, phone: false);
}
'''


def swap(text, old, new, where):
    """꼭 한 곳을 바꾼다 — 못 찾으면 멈춘다(기본 테마로 그려 놓고 «봤다»고 하지 않게)."""
    if old not in text:
        sys.exit(f'❌ {where} 에서 «{old[:60]}» 를 찾지 못했다 — golden_support.dart 가 바뀌었으면 이 도구도 함께 고친다.')
    return text.replace(old, new, 1)


def prepare(pkg, dst, flutter_root, text=None, width=None):
    src = ROOT / 'packages' / pkg / 'test' / 'golden'
    shutil.copytree(src, dst, ignore=shutil.ignore_patterns('*.png', 'failures', '*_probe_test.dart'))
    shutil.copy(ROOT / 'packages/ui_shell/lib/src/theme/aaq_theme.dart', dst / 'aaq_theme.dart')
    theme = "import 'package:ui_shell/src/theme/aaq_theme.dart';" if pkg == 'ui_shell' else "import 'aaq_theme.dart';"
    support = dst / 'golden_support.dart'
    s = support.read_text(encoding='utf-8')
    name = f'{pkg}/test/golden/golden_support.dart'
    test_import = "import 'package:flutter_test/flutter_test.dart';"
    s = swap(s, test_import, f"{test_import}\nimport 'package:flutter/services.dart';\n{theme}", name)
    s = swap(s, 'theme: ThemeData(useMaterial3: true, brightness: brightness),',
             'theme: brightness == Brightness.light ? AaqTheme.light() : AaqTheme.dark(),', name)
    s = swap(s, 'tester.view.physicalSize = logicalSize;',
             f'await _previewFonts(tester);\n  tester.view.physicalSize = logicalSize * {SCALE};' if text is None else
             'await _previewFonts(tester);\n  tester.platformDispatcher.textScaleFactorTestValue = _zoomText;\n'
             '  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);\n'
             # 누를 것이 다 서 있게 넉넉한 높이로 띄우고, 찍기 바로 앞에서 폰 높이로 줄여 본다.
             f'  tester.view.physicalSize = Size(_zoomWidth, logicalSize.height * 3) * {SCALE};', name)
    s = swap(s, 'tester.view.devicePixelRatio = 1.0;', f'tester.view.devicePixelRatio = {SCALE};', name)
    # 누름 물결 · 펼침이 끝난 모양을 찍는다.
    s, n = re.subn(r'(Future<void> expectGolden\(String name, Brightness brightness\)) => expectLater\((.*?)\n\);',
                   r'\1 async {\n  await TestWidgetsFlutterBinding.instance.pump(const Duration(seconds: 1));\n'
                   + ('' if text is None else r'  await _zoomShot("${name}_${brightnessSuffix(brightness)}");' + '\n') +
                   r'  await expectLater(\2\n);\n}', s, count=1, flags=re.S)
    if n != 1:
        sys.exit(f'❌ {name} 의 expectGolden 꼴이 달라졌다 — 이 도구도 함께 고친다.')
    s += FONTS % flutter_root
    if text is not None:
        s = s.replace(test_import, f"import 'package:flutter/gestures.dart' show HitTestEntry, HitTestTarget;\nimport 'package:flutter/rendering.dart';\n{test_import}", 1)
        s += ZOOM % {'text': text, 'width': width, 'body': float(BODY)}
    support.write_text(s, encoding='utf-8')
    for f in dst.glob('*_golden_test.dart'):
        t = f.read_text(encoding='utf-8')
        if 'ThemeData.light()' in t:
            t = t.replace('ThemeData.light()', 'AaqTheme.light()').replace('ThemeData.dark()', 'AaqTheme.dark()')
            t = t.replace("import 'golden_support.dart';", f"import 'golden_support.dart';\n{theme}", 1)
        # 위치 전제는 시험 글꼴로 잰 값이라 실제 글꼴에서는 보지 않는다.
        t = t.replace('lessThan(', 'lessThan(9999 + ').replace('lessThanOrEqualTo(', 'lessThanOrEqualTo(9999 + ')
        if text is not None:  # 넘침은 시험을 세우지 않고 점검 줄로 모은다.
            t = re.sub(r'expect\(\s*(\w+\.takeException\(\)),\s*isNull,?\s*\)', r'previewTake(\1)', t)
            t = re.sub(r'\.dy,\s*kGoldenPhoneSize\.height,', '.dy, anything,', t)  # 높이를 늘려 띄우므로 바닥 전제는 보지 않는다.
        f.write_text(t, encoding='utf-8')


def sheets(folder):
    try:
        from PIL import Image
    except ImportError:
        return 0
    pairs = [(p, p.with_name(p.name[:-10] + '_dark.png')) for p in sorted(folder.glob('*_light.png'))]
    pairs = [(a, b) for a, b in pairs if b.exists()]
    for old in folder.glob('sheet_*.png'):
        old.unlink()
    made = 0
    for i in range(0, len(pairs), 4):
        cells = []
        for pair in pairs[i:i + 4]:
            for p in pair:
                im = Image.open(p).convert('RGB')
                cells.append(im.resize((300, max(1, im.height * 300 // im.width))))
        w = 10 + sum(c.width + 10 for c in cells)
        page = Image.new('RGB', (w, 20 + max(c.height for c in cells)), (120, 122, 130))
        x = 10
        for c in cells:
            page.paste(c, (x, 10))
            x += c.width + 10
        made += 1
        page.save(folder / f'sheet_{made:02d}.png')
    return made


def options(argv):
    """`--text 1.3,2.0` · `--width 360` 을 떼어 낸다 — 없으면 지금까지처럼 골든 상태 그대로 그린다."""
    texts, width, specs, rest = None, None, [], list(argv)
    while rest:
        a = rest.pop(0)
        if a in ('--text', '--width'):
            if not rest:
                sys.exit(f'❌ {a} 뒤에 값이 없다.')
            v = rest.pop(0)
            try:
                if a == '--text':
                    texts = [float(x) for x in v.split(',')]
                else:
                    width = float(v)
            except ValueError:
                sys.exit(f'❌ {a} 값 «{v}» 은 수가 아니다.')
        elif a.startswith('-'):
            sys.exit(f'❌ 모르는 선택지 {a}')
        else:
            specs.append(a)
    if width is not None and texts is None:
        texts = [1.0]
    return texts, 360.0 if width is None else width, specs


def findings(log):
    """기록에서 «점검» 줄만 — 밝음 · 어둠이 같으면 한 번."""
    seen = {}
    for line in log.read_text(encoding='utf-8', errors='replace').splitlines():
        if line.startswith('점검|'):
            _, name, kind, what = line.split('|', 3)
            seen.setdefault((re.sub(r'_(light|dark)$', '', name), kind, what), None)
    return list(seen)


def main():
    texts, width, specs = options(sys.argv[1:] if '-h' not in sys.argv and '--help' not in sys.argv else [])
    if not specs:
        sys.exit(__doc__)
    flutter = shutil.which('flutter')
    if flutter is None:
        sys.exit('❌ flutter 를 찾지 못했다 — PATH 를 확인한다.')
    flutter_root = Path(flutter).resolve().parent.parent.as_posix()
    failed = False
    for spec in specs:
        pkg, _, names = spec.partition(':')
        home = ROOT / 'packages' / pkg
        if not (home / 'test' / 'golden' / 'golden_support.dart').exists():
            sys.exit(f'❌ packages/{pkg}/test/golden/golden_support.dart 가 없다.')
        for text in texts or [None]:
            failed = draw(pkg, names, home, flutter, flutter_root, text, width) or failed
    sys.exit(1 if failed else 0)


def draw(pkg, names, home, flutter, flutter_root, text, width):
    dst = home / 'test' / 'zz_preview'
    if dst.exists():
        shutil.rmtree(dst)
    out = OUT / pkg if text is None else OUT / pkg / f'x{text:g}_w{width:g}'
    out.mkdir(parents=True, exist_ok=True)
    try:
        prepare(pkg, dst, flutter_root, text, width)
        files = ([f'test/zz_preview/{n}_golden_test.dart' for n in names.split(',')] if names
                 else sorted(f'test/zz_preview/{p.name}' for p in dst.glob('*_golden_test.dart')))
        with open(out / 'log.txt', 'w', encoding='utf-8') as log:
            rc = subprocess.call([flutter, 'test', '--no-pub', '-j', '2', '--update-goldens', *files],
                                 cwd=home, stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT)
        shots = list((dst / 'goldens').glob('*.png'))
        for png in shots:
            shutil.copy(png, out / png.name)
    finally:
        shutil.rmtree(dst, ignore_errors=True)
    size = '' if text is None else f' · 글자 {text:g}배 · 폭 {width:g}'
    print(f'{"✅" if rc == 0 and shots else "❌"} {pkg}{size} — 그림 {len(shots)}장 · 묶음 {sheets(out)}장 → {out}'
          + ('' if rc == 0 else f' · 까닭 = {out / "log.txt"}'))
    if text is not None:
        found = findings(out / 'log.txt')
        for name, kind, what in found:
            print(f'   ⚠️ {name} · {kind} · {what}')
        print(f'   점검 {len(found)}건')
    return rc != 0 or not shots


if __name__ == '__main__':
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding='utf-8')
    main()
