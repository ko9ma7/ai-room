import sys, html
from pathlib import Path
from urllib.parse import urlsplit
url=sys.argv[1].rstrip('/')+'/'
if urlsplit(url).scheme!='https': raise SystemExit('Expected HTTPS Pages URL')
p=Path('dist/index.html');s=p.read_text();safe=html.escape(url,quote=True)
s=s.replace('content="./assets/og.png"',f'content="{safe}assets/og.png"').replace('</head>',f'<link rel="canonical" href="{safe}"><meta property="og:url" content="{safe}"></head>');p.write_text(s)

p=Path("dist/404.html");s=p.read_text();s=s.replace('href="./assets/style.css"', f'href="{safe}assets/style.css"').replace('href="./"', f'href="{safe}"');p.write_text(s)
