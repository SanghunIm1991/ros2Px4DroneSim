"""文書の文を、ちょうど1か所にあることを確かめてから置き換える。

使い方: python3 -I dev/replace_once.py <置き換えの組のファイル>

組のファイルの書き方（行の先頭の印で区切る。元の文・新しい文は複数行でよく、最後の改行は含まない）:

    @@ docs/example.md
    <<<
    元の文
    >>>
    新しい文
    ===

`@@` の行で対象のファイルを決め、そのあとの組はそのファイルに当てる（別のファイルに移るときは、また `@@` を書く）。
新しい文を空にすると、元の文を消す（行ごと消すときは、元の文に次の行の頭までを含める）。すべての組を先に確かめ、1件でも「ちょうど1か所」でなければ、
どのファイルも書かずに止まる（終了コード1）。組は上から順に当てるので、前の組で変えた文を、後の組の元の文にしてよい。
"""
import pathlib
import sys


def parse(text):
    """組のファイルを (対象のファイル, 元の文, 新しい文) の並びにする。"""
    pairs, target, mode, old, new = [], None, None, [], []
    for n, line in enumerate(text.splitlines(), 1):
        if line.startswith('@@ ') and mode is None:
            target = line[3:].strip()
        elif line == '<<<' and mode is None:
            if target is None:
                sys.exit(f'{n}行目: `@@ ファイル` の行より前に組がある')
            mode, old, new = 'old', [], []
        elif line == '>>>' and mode == 'old':
            mode = 'new'
        elif line == '===' and mode == 'new':
            pairs.append((target, '\n'.join(old), '\n'.join(new)))
            mode = None
        elif mode == 'old':
            old.append(line)
        elif mode == 'new':
            new.append(line)
        elif line.strip():
            sys.exit(f'{n}行目: 組の外に文がある: {line[:40]}')
    if mode is not None:
        sys.exit('最後の組が `===` で閉じていない')
    return pairs


def main():
    if len(sys.argv) != 2 or sys.argv[1] in ('-h', '--help'):
        sys.exit(__doc__)
    pairs = parse(pathlib.Path(sys.argv[1]).read_text(encoding='utf-8'))
    texts, bad = {}, 0
    for i, (target, old, new) in enumerate(pairs, 1):
        if target not in texts:
            texts[target] = pathlib.Path(target).read_text(encoding='utf-8')
        count = texts[target].count(old) if old else 0
        if count != 1:
            bad += 1
            print(f'NG 組{i} {target}: 元の文が {count} か所: {old[:40]!r}')
            continue
        texts[target] = texts[target].replace(old, new)
    if bad:
        print(f'{bad}件が合わないので、どのファイルも書かなかった')
        sys.exit(1)
    for target, text in texts.items():
        pathlib.Path(target).write_text(text, encoding='utf-8')
    print(f'OK {len(pairs)}組を {len(texts)}ファイルに当てた')


if __name__ == '__main__':
    main()
