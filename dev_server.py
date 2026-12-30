import argparse
import importlib
import json
import os
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import urlsplit

ROOT=Path(__file__).resolve().parent


class LocalHandler(SimpleHTTPRequestHandler):
    def __init__(self,*args,**kwargs):
        super().__init__(*args,directory=str(ROOT/'dist'),**kwargs)

    def log_message(self,*args):pass

    def route_api(self):
        path=urlsplit(self.path).path
        if not path.startswith('/api/'):return False
        name=path.removeprefix('/api/')
        if name not in ('auth','token','accounts','health','telemetry','groups','webhook'):
            self.send_error(404);return True
        from http_api import ApiHandler
        original=self.__class__
        try:
            self.__class__=ApiHandler;self.endpoint=name
            self.run(self.command)
        finally:self.__class__=original
        return True

    def do_GET(self):
        if not self.route_api():super().do_GET()

    def do_POST(self):
        if not self.route_api():self.send_error(405)


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('--host',default='127.0.0.1');parser.add_argument('--port',type=int,default=3000)
    parser.add_argument('--strictPort',action='store_true')
    args=parser.parse_args()
    os.environ['VAPE_LOCAL_DEV']='1'
    server=ThreadingHTTPServer((args.host,args.port),LocalHandler)
    print('Vape Hub local UI ready',flush=True)
    server.serve_forever()
