#!/usr/bin/env python3
"""preview_screens.py — 화면을 폰에서 보이는 모양 그대로(공용 테마 · Pretendard) 밝은 · 어두운 두 벌로 그린다.

왜 있나: 위젯 골든은 기본 테마 · 시험 글꼴로 찍는 «배치 계약»이라 실제 색과 글자가 보이지 않는다.
  새 화면이나 바꾼 화면은 커밋하기 전에 이것으로 그려서 눈으로 본다(규칙 = docs/UI_STYLE.md).

쓰는 법(저장소 루트 · bootstrap 과 build:gen 이 끝난 상태):
  python tool/preview_screens.py ui_safety                    그 묶음의 골든 상태 전부
  python tool/preview_screens.py ui_safety:resume,rule_change 고른 골든 시험만(`<이름>_golden_test.dart`)
결과: build/preview/<묶음>/<상태>_{light,dark}.png · Pillow 가 있으면 두 모드를 나란히 붙인 sheet_*.png 도.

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


def swap(text, old, new, where):
    """꼭 한 곳을 바꾼다 — 못 찾으면 멈춘다(기본 테마로 그려 놓고 «봤다»고 하지 않게)."""
    if old not in text:
        sys.exit(f'❌ {where} 에서 «{old[:60]}» 를 찾지 못했다 — golden_support.dart 가 바뀌었으면 이 도구도 함께 고친다.')
    return text.replace(old, new, 1)


def prepare(pkg, dst, flutter_root):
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
             f'await _previewFonts(tester);\n  tester.view.physicalSize = logicalSize * {SCALE};', name)
    s = swap(s, 'tester.view.devicePixelRatio = 1.0;', f'tester.view.devicePixelRatio = {SCALE};', name)
    # 누름 물결 · 펼침이 끝난 모양을 찍는다.
    s, n = re.subn(r'(Future<void> expectGolden\(String name, Brightness brightness\)) => expectLater\((.*?)\n\);',
                   r'\1 async {\n  await TestWidgetsFlutterBinding.instance.pump(const Duration(seconds: 1));\n'
                   r'  await expectLater(\2\n);\n}', s, count=1, flags=re.S)
    if n != 1:
        sys.exit(f'❌ {name} 의 expectGolden 꼴이 달라졌다 — 이 도구도 함께 고친다.')
    support.write_text(s + FONTS % flutter_root, encoding='utf-8')
    for f in dst.glob('*_golden_test.dart'):
        t = f.read_text(encoding='utf-8')
        if 'ThemeData.light()' in t:
            t = t.replace('ThemeData.light()', 'AaqTheme.light()').replace('ThemeData.dark()', 'AaqTheme.dark()')
            t = t.replace("import 'golden_support.dart';", f"import 'golden_support.dart';\n{theme}", 1)
        # 위치 전제는 시험 글꼴로 잰 값이라 실제 글꼴에서는 보지 않는다.
        t = t.replace('lessThan(', 'lessThan(9999 + ').replace('lessThanOrEqualTo(', 'lessThanOrEqualTo(9999 + ')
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


def main():
    if len(sys.argv) < 2 or sys.argv[1] in ('-h', '--help'):
        sys.exit(__doc__)
    flutter = shutil.which('flutter')
    if flutter is None:
        sys.exit('❌ flutter 를 찾지 못했다 — PATH 를 확인한다.')
    flutter_root = Path(flutter).resolve().parent.parent.as_posix()
    failed = False
    for spec in sys.argv[1:]:
        pkg, _, names = spec.partition(':')
        home = ROOT / 'packages' / pkg
        if not (home / 'test' / 'golden' / 'golden_support.dart').exists():
            sys.exit(f'❌ packages/{pkg}/test/golden/golden_support.dart 가 없다.')
        dst = home / 'test' / 'zz_preview'
        if dst.exists():
            shutil.rmtree(dst)
        out = OUT / pkg
        out.mkdir(parents=True, exist_ok=True)
        try:
            prepare(pkg, dst, flutter_root)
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
        failed = failed or rc != 0 or not shots
        print(f'{"✅" if rc == 0 and shots else "❌"} {pkg} — 그림 {len(shots)}장 · 묶음 {sheets(out)}장 → {out}'
              + ('' if rc == 0 else f' · 까닭 = {out / "log.txt"}'))
    sys.exit(1 if failed else 0)


if __name__ == '__main__':
    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(encoding='utf-8')
    main()
