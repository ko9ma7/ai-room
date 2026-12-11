"""Authenticated, minimal HTTP bridge for a local CCCC daemon. No generic IPC endpoint."""
import argparse, hmac, json, os, re, secrets
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from pathlib import Path
from urllib.parse import urlsplit, parse_qs
import mimetypes
ROOT=Path(__file__).resolve().parent
ID=re.compile(r'^[A-Za-z0-9_.:-]{1,160}$')
PUBLIC={'index.html','404.html','site.webmanifest','robots.txt'}
def dispatch(client, route, query, body=None):
    if route=='health':
        client.call('groups', {})
        return {'connected':True}
    if route=='groups':
        return {'groups':[{k:g.get(k) for k in ('group_id','title','running','state')} for g in client.call('groups', {}).get('groups',[])]}
    group=(body or {}).get('group_id') if body is not None else query.get('group',[''])[0]
    if not isinstance(group,str) or not ID.fullmatch(group): raise ValueError('Invalid group ID')
    if route=='actors':
        return {'actors':[{k:a.get(k) for k in ('id','title','runtime','running','role')} for a in client.call('actor_list',{'group_id':group}).get('actors',[])]}
    if route=='history':
        data=client.call('ledger_search',{'group_id':group,'kind':'chat','limit':200})
        return {'events':[{**{k:e.get(k) for k in ('id','kind','by','ts')},'data':{k:e.get('data',{}).get(k) for k in ('text','to')}} for e in data.get('events',[])], 'has_more':data.get('has_more',False)}
    if route=='send':
        text=body.get('text'); to=body.get('to'); mode=body.get('mode'); cid=body.get('client_id')
        if not isinstance(text,str) or not text.strip() or len(text)>12000: raise ValueError('Invalid message')
        if not isinstance(to,list) or len(to)!=1 or not isinstance(to[0],str) or not (to[0] in ('@all','@foreman') or ID.fullmatch(to[0])): raise ValueError('Invalid recipient')
        if mode not in ('send','request_reply') or (mode=='request_reply' and to[0].startswith('@')): raise ValueError('Invalid mode')
        if not isinstance(cid,str) or not ID.fullmatch(cid): raise ValueError('Invalid client ID')
        result=client.call('send',{'group_id':group,'text':text,'to':to,'by':'user','message_mode':mode,'client_id':cid})
        return {'event_id':result.get('event',{}).get('id')}
    raise ValueError('Unknown route')
class Handler(BaseHTTPRequestHandler):
    def log_message(self, fmt, *args): pass  # Do not log chat content or token.
    def origin_ok(self):
        origin=self.headers.get('Origin')
        return not origin or origin in self.server.origins
    def headers_common(self):
        origin=self.headers.get('Origin')
        if origin and origin in self.server.origins: self.send_header('Access-Control-Allow-Origin',origin)
        self.send_header('Vary','Origin');self.send_header('Cache-Control','no-store');self.send_header('X-Content-Type-Options','nosniff');self.send_header('Referrer-Policy','no-referrer')
    def respond(self, status, data):
        raw=json.dumps(data,ensure_ascii=False).encode();self.send_response(status);self.headers_common();self.send_header('Content-Type','application/json; charset=utf-8');self.send_header('Content-Length',str(len(raw)));self.end_headers();self.wfile.write(raw)
    def do_OPTIONS(self):
        if not self.origin_ok(): return self.respond(403,{'ok':False,'error':'Origin not allowed'})
        self.send_response(204);self.headers_common();self.send_header('Access-Control-Allow-Methods','GET, POST, OPTIONS');self.send_header('Access-Control-Allow-Headers','Authorization, Content-Type');self.end_headers()
    def do_GET(self): self.handle_request(False)
    def do_POST(self): self.handle_request(True)
    def handle_request(self, write):
        u=urlsplit(self.path);path=u.path
        if not path.startswith('/api/') and not write:
            rel=path.lstrip('/') or 'index.html';file=(ROOT/rel).resolve()
            if (rel not in PUBLIC and not (rel.startswith('assets/') and file.is_relative_to(ROOT/'assets'))) or not file.is_file(): return self.respond(404,{'ok':False,'error':'Not found'})
            raw=file.read_bytes();self.send_response(200);self.headers_common();self.send_header('Content-Type',mimetypes.guess_type(file)[0] or 'application/octet-stream');self.send_header('Content-Length',str(len(raw)));self.end_headers();self.wfile.write(raw);return
        if not self.origin_ok(): return self.respond(403,{'ok':False,'error':'Origin not allowed'})
        auth=self.headers.get('Authorization','');expected='Bearer '+self.server.token
        if not hmac.compare_digest(auth.encode(),expected.encode()): return self.respond(401,{'ok':False,'error':'Invalid bridge token'})
        route=path.removeprefix('/api/')
        if (write and route!='send') or (not write and route not in ('health','groups','actors','history')): return self.respond(404,{'ok':False,'error':'Unknown endpoint'})
        try:
            body=None
            if write:
                size=int(self.headers.get('Content-Length','0'))
                if not 0<size<=65536: raise ValueError('Invalid request size')
                body=json.loads(self.rfile.read(size));
                if not isinstance(body,dict): raise ValueError('Invalid request body')
            result=dispatch(self.server.client_factory(),route,parse_qs(u.query),body)
            self.respond(200,{'ok':True,'data':result})
        except ValueError as e: self.respond(400,{'ok':False,'error':str(e)})
        except Exception as e: self.respond(502,{'ok':False,'error':f'CCCC request failed ({type(e).__name__}). Check daemon and SDK compatibility.'})

def main():
    from cccc_sdk import CCCCClient
    p=argparse.ArgumentParser();p.add_argument('--origin',action='append',default=[]);p.add_argument('--port',type=int,default=8787);args=p.parse_args()
    token=os.environ.get('AI_ROOM_TOKEN')
    if not token:
        f=ROOT/'.bridge-token'
        if not f.exists():
            fd=os.open(f,os.O_WRONLY|os.O_CREAT|os.O_EXCL,0o600)
            with os.fdopen(fd,'w') as out: out.write(secrets.token_urlsafe(32))
        token=f.read_text().strip()
    if len(token)<32: raise SystemExit('Token must be at least 32 characters')
    server=ThreadingHTTPServer(('127.0.0.1',args.port),Handler);server.token=token;server.origins=set(args.origin+[f'http://127.0.0.1:{args.port}',f'http://localhost:{args.port}']);server.client_factory=CCCCClient
    print(f'AI Room: http://127.0.0.1:{args.port}\nBridge token: {token}\nKeep this window private. Ctrl+C to stop.',flush=True)
    try: server.serve_forever()
    except KeyboardInterrupt: pass
    finally: server.server_close()
if __name__=='__main__':main()
