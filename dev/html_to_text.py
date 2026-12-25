"""取得したHTMLのファイルから、本文の文字だけを取り出して表示する（公式の文書を、要約でなく原文で確かめるため）。

使い方: python3 -I dev/html_to_text.py <HTMLのファイル>
外部への通信はしない。スクリプト・スタイル・ナビゲーション等は除く。表のセルは ` | ` で区切る。
JavaScriptで本文を作るページは、取り出せない。
"""
import html.parser
import pathlib
import re
import sys

SKIP = {'script', 'style', 'nav', 'footer', 'header', 'svg'}
BREAK = {'p', 'li', 'tr', 'h1', 'h2', 'h3', 'h4', 'div', 'br', 'pre'}


class Text(html.parser.HTMLParser):
    """除くタグの外にある文字を集める。"""

    def __init__(self):
        super().__init__()
        self.out, self.depth = [], 0

    def handle_starttag(self, tag, attrs):
        if tag in SKIP:
            self.depth += 1
        elif tag in BREAK:
            self.out.append('\n')
        elif tag in ('td', 'th'):
            self.out.append(' | ')

    def handle_endtag(self, tag):
        if tag in SKIP and self.depth:
            self.depth -= 1

    def handle_data(self, data):
        if not self.depth:
            self.out.append(data)


def main():
    if len(sys.argv) != 2 or sys.argv[1] in ('-h', '--help'):
        sys.exit(__doc__)
    parser = Text()
    parser.feed(pathlib.Path(sys.argv[1]).read_text(encoding='utf-8', errors='replace'))
    text = re.sub(r'[ \t\xa0]+', ' ', ''.join(parser.out))
    print(re.sub(r'\n\s*\n+', '\n', text).strip())


if __name__ == '__main__':
    main()
