#!/bin/bash
# pushの前の機械点検（dev/public_release_review.md の1-2・2-2・3-2節）。
# 追跡しているファイルは変えない。出力は、レビューに渡せるように .git/check_before_push/<HEADの短いハッシュ>[_external].txt にも保存する
# （同じコミットで実行し直すと上書きする。.git の中なのでコミットには入らない）。外部へは、--external を付けたときだけ、新しい外部のURLの状態を問い合わせる。
# リポジトリの最上位で実行する。使い方: bash dev/check_before_push.sh [--external]
# 各見出しの下に何も表示されなければ問題ない（見方は点検の文書の各節）。
set -u
cd "$(git rev-parse --show-toplevel)" || exit 1
EXTERNAL=0
if [ "${1:-}" = "--external" ]; then EXTERNAL=1; fi
OUTDIR="$(git rev-parse --git-dir)/check_before_push"
mkdir -p "$OUTDIR" || exit 1
OUT="$OUTDIR/$(git rev-parse --short HEAD)$([ "$EXTERNAL" = 1 ] && echo _external).txt"
exec > >(tee "$OUT") 2>&1
TEE_PID=$!
echo "== 実行: $(date '+%Y-%m-%d %H:%M:%S')、HEAD $(git rev-parse --short HEAD)、出力の保存先 $OUT"

EXCL='users\.noreply\.github\.com|noreply@anthropic\.com|@example\.(com|org)|git@github\.com'
MAIL='[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}'
CRED='api[_-]?key|secret|token|passw(or)?d|BEGIN [A-Z ]*PRIVATE KEY|ghp_[A-Za-z0-9]|github_pat_|sk-[A-Za-z0-9]{10}'
PATHS='/home/[a-z][a-z0-9_-]*|[A-Za-z]:\\+Users\\+|/mnt/c/Users/|/tmp/claude'
# 未pushのコミットの追加行（origin/main が無ければ全履歴）
if git rev-parse -q --verify origin/main >/dev/null; then RANGE='origin/main..HEAD'; else RANGE='HEAD'; fi
added() { git log "$RANGE" -p | grep -E '^\+' | grep -vE '^\+\+\+ '; }

echo "== 未pushのコミット（$RANGE）"
git log --oneline "$RANGE"

echo "== 1-2 名義（全履歴。noreply以外が出たら調べる）"
git log --all --format='%an <%ae> | %cn <%ce>' | sort | uniq -c

echo "== 1-2 メールアドレス（今の版・全履歴）"
git grep -nIE "$MAIL" | grep -vE "$EXCL"
git log --all -p | grep -oE "$MAIL" | grep -vE "$EXCL" | sort | uniq -c

echo "== 1-2 認証情報らしい語（未pushの追加行。説明文の一般的な語にも当たるので1件ずつ読む）"
added | grep -iE "$CRED" | cut -c1-200

echo "== 1-2 ユーザー名入りのパス・作業用フォルダのパス（未pushの追加行）"
added | grep -E "$PATHS" | cut -c1-200

echo "== 1-2 アカウント名（未pushの追加行。著作権者の表示とリポジトリのURLは問題ない）"
ACCOUNT=$(git config user.name)
[ -n "$ACCOUNT" ] && added | grep -iF "$ACCOUNT" | cut -c1-200

echo "== 1-2 PCの実測値らしい数（未pushの追加行。設定値・コードの周期・計算した値・製品の諸元にも当たるので1件ずつ読む）"
MEAS='[0-9][0-9.]*(〜[0-9.]+)? ?(秒|分|Hz|GB|MB)|数秒|秒ごと|RTF|[Rr]eal[ -]?[Tt]ime [Ff]actor'
added | grep -oE ".{0,20}($MEAS).{0,8}" | sort -u

echo "== 1-2 追跡してはいけないもの"
git ls-files | grep -E '^(notes|ws|ros2_ws|px4_ws|build|install|log|PX4-Autopilot|Micro-XRCE-DDS-Agent|\.vscode|\.idea)/|^\.claude/settings\.local\.json$|(^|/)(Thumbs\.db|Desktop\.ini|\.DS_Store)$|\.(env|pem|key|tar|vhdx|ulg)$|rosbag2_'

echo "== 2-2 Markdown・SVG・設定・ライセンス・確かめた画像・このスクリプト以外のファイル"
git ls-files | grep -vE '\.(md|svg)$|^\.git(attributes|ignore)$|^LICENSE(-APACHE-2\.0)?$|^docs/img/phase1_gazebo\.png$|^docs/img/phase4_(gazebo_walls|gazebo_no_vehicle|rviz2)\.png$|^docs/img/phase6_rviz2_[1-5]\.png$|^dev/check_before_push\.sh$'

echo "== 2-2 模型のファイル"
git ls-files | grep -iE '\.(sdf|world|dae|stl|obj|fbx|glb|gltf|urdf|xacro)$'

echo "== 2-2 SVGの外部の画像・リンク"
git grep -nE '<image|href="https?:' -- 'docs/img/*.svg'

echo "== 2-2 40文字以上続く英文（未pushの追加行。公式の文書の逐語の抜粋でないかを読む）"
added | grep -oE '[A-Za-z][A-Za-z ,.!-]{40,}' | sort -u

echo "== 改行がLFでないファイル"
git ls-files --eol | grep -v 'i/lf' | grep -v 'i/-text'

echo "== 3-2 文書間のリンク切れ"
python3 -I - <<'PY'
import pathlib, re
bad = 0
for md in [pathlib.Path('README.md'), pathlib.Path('CLAUDE.md'), *sorted(pathlib.Path('docs').glob('*.md')), *sorted(pathlib.Path('dev').glob('*.md'))]:
    for n, line in enumerate(md.read_text(encoding='utf-8').splitlines(), 1):
        for target in re.findall(r'\]\(([^)\s]+)\)', line):
            if re.match(r'[a-z]+:', target):
                continue
            if not (md.parent / target.split('#')[0]).resolve().exists():
                bad += 1
                print(f'{md}:{n}: {target}')
print(f'リンク切れ: {bad}件')
PY

echo "== 3-2 新しい外部のURL（未pushの追加行。実在を確かめる。--external のときは状態コードも。GitHubの blob は raw.githubusercontent.com の同じパスで）"
for u in $(added | grep -oP 'https?://[^ )>|`）、。"]+' | sort -u); do
    if [ "$EXTERNAL" -eq 0 ]; then echo "$u"; continue; fi
    r=$(echo "$u" | sed -E 's#^https://github\.com/([^/]+)/([^/]+)/blob/#https://raw.githubusercontent.com/\1/\2/#')
    c=$(curl -s -o /dev/null -w '%{http_code}' -I -L --max-time 20 "$r")
    [ "$c" = 405 ] && c=$(curl -s -o /dev/null -w '%{http_code}' -L --max-time 40 "$r")  # HEADを断るサイトは、GETで確かめ直す
    echo "$c $u"
done

echo "== 3-4 読む順番と書き方（今の版。表示があれば直す。見方は点検の文書の3-2節）"
python3 -I - <<'PY'
import pathlib, re
readme = pathlib.Path('README.md')
order = set()
for line in readme.read_text(encoding='utf-8').splitlines():
    if line.startswith('|'):
        order.update(pathlib.Path(t).resolve() for t in re.findall(r'\]\((docs/[^)#\s]+\.md)', line))
docs = [readme, *sorted(pathlib.Path('docs').glob('*.md'))]
# 読む順番の章の冒頭の「- 前提:」の行が、表に無い文書を指していないか
for md in sorted(order):
    for n, line in enumerate(md.read_text(encoding='utf-8').splitlines()[:30], 1):
        if line.startswith('- 前提:'):
            for t in re.findall(r'\]\(([^)#\s]+\.md)', line):
                p = (md.parent / t).resolve()
                if p.parent == pathlib.Path('docs').resolve() and p not in order:
                    print(f'前提が表に無い: {md.relative_to(pathlib.Path.cwd())}:{n}: {t}')
# 0節のある読む順番の章に「**完了条件**」の行があるか（学習計画の3節と照らし合わせる元。2026-12-16）
for md in sorted(order):
    text = md.read_text(encoding='utf-8')
    m = re.search(r'^## 0\..*?(?=^## )', text, re.M | re.S)
    if m and not re.search(r'^\*\*完了条件\*\*', m.group(0), re.M):
        print(f'0節に完了条件の行が無い: {md.relative_to(pathlib.Path.cwd())}')
for md in docs:
    lines = md.read_text(encoding='utf-8').splitlines()
    fence = None
    for n, line in enumerate(lines, 1):
        m = re.match(r'\s*```(\w*)', line)
        if m:
            fence = None if fence is not None else m.group(1)
            continue
        # PX4のシェルのコマンドは text のブロックに書く（QA表 2026-10-31）
        if fence == 'bash' and line.lstrip().startswith('pxh>'):
            print(f'bashのブロックにpxh>: {md}:{n}')
        if fence is not None:
            continue
        # 読む順番にある章へのリンクに残った「（下書き）」
        for t in re.findall(r'\]\(([^)#\s]+\.md)\)（下書き）', line):
            if (md.parent / t).resolve() in order:
                print(f'掲載済みの章に（下書き）: {md}:{n}: {t}')
        # 表の中の位置で章を指す語（並びが変わると誤りになる。名前で書く）
        for w in re.findall(r'次の行の|前の行の|1つ上の(?:行|間章|章)|1つ下の(?:行|間章|章)|表の(?:上|下)の(?:行|間章|章)', line):
            print(f'位置で指す語「{w}」: {md}:{n}')
PY

echo "== 4節の記録に書く目視（点検の文書の1-3・2-3・3-3節。項目ごとに、見たことと根拠を記録に書く）"
awk '/^### [123]-3\. 目視点検/ {show=1; print; next} /^#/ {show=0} show && /^- / {print}' dev/public_release_review.md

# 保存の tee が書き終えるのを待つ
exec >&- 2>&-
wait "$TEE_PID"
