#!/bin/bash
# コミットの前の、作業中の文書の点検（dev/public_release_review.md の3-2節）。
# check_before_push.sh はコミット済みの内容を見るので、まだコミットしていない文書（新しい文書と、既存のページの直し）は、これで点検する。
# 読み取りだけで、ファイルを変えない。--external を付けたときだけ、外部のURLにHEADの要求を送る（405が返ったものだけ、GETで確かめ直す）。
# 使い方: bash dev/check_new_doc.sh [--external] <Markdownのファイル>...
# 各見出しの下に何も表示されなければ問題ない（外部のURLは、200以外の行を調べる）。
set -u
cd "$(git rev-parse --show-toplevel)" || exit 1

EXTERNAL=0
if [ "${1:-}" = "--external" ]; then EXTERNAL=1; shift; fi
if [ $# -eq 0 ]; then echo "使い方: bash dev/check_new_doc.sh [--external] <Markdownのファイル>..."; exit 2; fi
for f in "$@"; do [ -f "$f" ] || { echo "ファイルが無い: $f"; exit 2; }; done

EXCL='users\.noreply\.github\.com|noreply@anthropic\.com|@example\.(com|org)|git@github\.com'
MAIL='[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
PATHS='/home/[a-z][a-z0-9_-]*|[A-Za-z]:\\+Users\\+|/mnt/c/Users/|/tmp/claude'

echo "== メールアドレス・ユーザー名入りのパス"
grep -nHE "$MAIL" "$@" | grep -vE "$EXCL" | cut -c1-200
grep -nHE "$PATHS" "$@" | cut -c1-200

echo "== 40文字以上続く英文（公式の文書の逐語の抜粋でないかを読む。リンクのURLは除く）"
sed -E 's/\]\([^)]*\)/]()/g' "$@" | grep -oE '[A-Za-z][A-Za-z ,.!-]{40,}' | sort -u

echo "== 文書間のリンク切れ・見出しの無いアンカー"
python3 -I - "$@" <<'PY'
import pathlib, re, sys

def anchors(md):
    """GitHubの見出しのアンカーを作る（英字は小文字、記号を除き、空白を - にする）。"""
    out = set()
    for line in md.read_text(encoding='utf-8').splitlines():
        m = re.match(r'#+\s+(.*)', line)
        if m:
            a = re.sub(r'[^\w\- ]', '', m.group(1).strip().lower()).replace(' ', '-')
            out.add(a)
    return out

bad = 0
for name in sys.argv[1:]:
    md = pathlib.Path(name)
    for n, line in enumerate(md.read_text(encoding='utf-8').splitlines(), 1):
        for target in re.findall(r'\]\(([^)\s]+)\)', line):
            if re.match(r'[a-z]+:', target):
                continue
            path, _, frag = target.partition('#')
            dest = (md.parent / path).resolve() if path else md.resolve()
            if not dest.exists():
                bad += 1
                print(f'{md}:{n}: 無い: {target}')
            elif frag and dest.suffix == '.md' and frag not in anchors(dest):
                bad += 1
                print(f'{md}:{n}: 見出しが無い: {target}')
print(f'リンク切れ: {bad}件')
PY

echo "== 用語集の英字の並び（「用語集」の見出しの下に「アルファベット順」と書いた表で、英字・数字で始まる行が、大文字と小文字を区別しない順か）"
python3 -I - "$@" <<'PY'
import pathlib, re, sys

for name in sys.argv[1:]:
    lines = pathlib.Path(name).read_text(encoding='utf-8').splitlines()
    inside, alpha, terms = False, False, []
    for n, line in enumerate(lines, 1):
        if line.startswith('#'):
            inside, alpha = '用語集' in line, False
            continue
        if inside and not line.startswith('|') and 'アルファベット順' in line:
            alpha = True  # 出てきた順で並べる用語集もあるので、並べ方を書いた用語集だけを見る
        m = re.match(r'\|\s*([^|]+?)\s*\|', line) if inside and alpha else None
        if m and re.match(r'[A-Za-z0-9]', m.group(1)):
            terms.append((n, m.group(1)))
    for (n0, a), (n1, b) in zip(terms, terms[1:]):
        if a.lower() > b.lower():
            print(f'{name}:{n1}: 順が逆: 「{a}」の次に「{b}」')
PY

echo "== 想定の表示があるのに、dev/pending_checks.md にファイル名が無いページ（ページ単位。載っているページに足した想定の表示の漏れは拾えない）"
for f in "$@"; do
    grep -q '期待する結果の出どころ' "$f" || continue  # 手順書だけを見る（学習計画等を除く）
    grep -qE '想定したもの|想定した表示|から想定|（想定' "$f" || continue
    grep -qF "$(basename "$f")" dev/pending_checks.md || echo "$f"
done

echo "== ROS 2の標準の型のうち、公式の定義（jazzyのブランチ）へのリンクがページに無いもの"
python3 -I - "$@" <<'PY'
import pathlib, re, sys

STD = r'(?:std_msgs|sensor_msgs|geometry_msgs|nav_msgs|builtin_interfaces|visualization_msgs|std_srvs)/(?:msg|srv)/[A-Z]\w*'
for name in sys.argv[1:]:
    text = pathlib.Path(name).read_text(encoding='utf-8')
    linked = set(re.findall(r'/blob/jazzy/(%s)\.(?:msg|srv)' % STD, text))
    for t in sorted(set(re.findall(STD, text)) - linked):
        print(f'{name}: {t}')
PY

echo "== 同じページの中の、実在しない節への参照（0節のある手順書だけ。ほかの文書の節を指す文を誤って拾うことがあるので、1件ずつ読む）"
python3 -I - "$@" <<'PY'
import pathlib, re, sys

OTHER = r'フェーズ|間章|発展編|環境構築|Tips|学習計画|README|手順書|文書|技術メモ|\]'
for name in sys.argv[1:]:
    text = pathlib.Path(name).read_text(encoding='utf-8')
    heads = set(re.findall(r'^#{2,4} (\d+(?:-\d+)*)\.', text, re.M))
    if '0' not in heads:
        continue
    for n, line in enumerate(text.splitlines(), 1):
        if line.startswith('#'):
            continue
        # リンクの行き先を除き、文ごとに見る。同じ文の前の方にほかの文書の名前があれば、その文書の節とみなす。
        for s in re.split(r'。', re.sub(r'\]\([^)]*\)', ']', line)):
            other = re.search(OTHER, s)
            for m in re.finditer(r'(?<![\d-])(\d+(?:-\d+)*)節', s):
                if m.group(1) not in heads and not (other and other.start() < m.start()):
                    print(f'{name}:{n}: {m.group(0)}: {s.strip()[:60]}')
PY

echo "== 外部のURL（--external のときは状態コードも。GitHubの blob は raw.githubusercontent.com の同じパスで確かめる）"
URLS=$(grep -ohP 'https?://[^ )>|`）、。]+' "$@" | sort -u)
for u in $URLS; do
    if [ "$EXTERNAL" -eq 0 ]; then echo "$u"; continue; fi
    r=$(echo "$u" | sed -E 's#^https://github\.com/([^/]+)/([^/]+)/blob/#https://raw.githubusercontent.com/\1/\2/#')
    c=$(curl -s -o /dev/null -w '%{http_code}' -I -L --max-time 20 "$r")
    [ "$c" = 405 ] && c=$(curl -s -o /dev/null -w '%{http_code}' -L --max-time 40 "$r")
    echo "$c $u"
done
