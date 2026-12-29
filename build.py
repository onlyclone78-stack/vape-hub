import base64
import json
import re
from pathlib import Path

ROOT=Path(__file__).resolve().parent


def data_url(path,mime):
    return 'data:'+mime+';base64,'+base64.b64encode(path.read_bytes()).decode()


def build():
    assets=ROOT/'dist/assets'
    names=('Human','Mink','Fishman','Skypiea','Ghoul','Cyborg','Draco')
    images={name:data_url(assets/(name.lower()+'.png'),'image/png') for name in names}
    html=(ROOT/'app.template.html').read_text()
    html=html.replace('__LOGO__',data_url(assets/'vape-hub-logo.webp','image/webp'))
    html=html.replace('__RACE_ASSETS__',json.dumps(images,separators=(',',':')))
    css=re.search(r'<style>([\s\S]*?)</style>',html).group(1)
    js=re.search(r'<script>([\s\S]*?)</script>',html).group(1)
    html=re.sub(r'<style>[\s\S]*?</style>','<link rel="stylesheet" href="/assets/style.css">',html,count=1)
    html=re.sub(r'<script>[\s\S]*?</script>','<script src="/assets/app.js" defer></script>',html,count=1)
    (assets/'style.css').write_text(css,encoding='utf-8')
    (assets/'app.js').write_text(js,encoding='utf-8')
    (ROOT/'dist/index.html').write_text(html,encoding='utf-8')


if __name__=='__main__':
    build();print('Built private workspace UI')
