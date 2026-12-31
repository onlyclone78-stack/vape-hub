import json
import os
import re
import time
from http.cookies import SimpleCookie
from http.server import BaseHTTPRequestHandler
from urllib.parse import parse_qs, quote, urlsplit

from supabase_client import ApiError, Supabase, settings


class ApiHandler(BaseHTTPRequestHandler):
    endpoint = ''

    def log_message(self, *args):
        pass

    def reply(self, status, data):
        raw = json.dumps(data, ensure_ascii=False, allow_nan=False).encode()
        self.send_response(status)
        self.send_header('Content-Type','application/json; charset=utf-8')
        self.send_header('Content-Length',str(len(raw)))
        self.send_header('Cache-Control','no-store')
        self.send_header('X-Content-Type-Options','nosniff')
        self.send_header('Referrer-Policy','no-referrer')
        for cookie in getattr(self,'cookies_out',[]):
            self.send_header('Set-Cookie',cookie)
        self.end_headers()
        self.wfile.write(raw)

    def cookie(self, name):
        try:
            jar=SimpleCookie();jar.load(self.headers.get('Cookie',''))
            return jar[name].value if name in jar else ''
        except Exception:
            return ''

    def set_session(self, data):
        access, refresh = data.get('access_token'), data.get('refresh_token')
        if not access or not refresh:
            raise ApiError(401,'Không nhận được phiên đăng nhập hợp lệ.')
        age=max(60,min(int(data.get('expires_in') or 3600),86400))
        self.cookies_out=[self.make_cookie('vh_access',access,age),self.make_cookie('vh_refresh',refresh,604800)]
        return access

    def make_cookie(self,name,value,age):
        jar=SimpleCookie();jar[name]=value
        jar[name]['path']='/';jar[name]['httponly']=True;jar[name]['samesite']='Lax';jar[name]['max-age']=age
        if os.environ.get('VAPE_LOCAL_DEV') != '1':
            jar[name]['secure']=True
        return jar[name].OutputString()

    def clear_session(self):
        self.cookies_out=[self.make_cookie('vh_access','',0),self.make_cookie('vh_refresh','',0)]

    def identity(self, client):
        access=self.cookie('vh_access')
        if access:
            try:
                return access,client.user(access)
            except ApiError as error:
                if error.status != 401:raise
        refresh=self.cookie('vh_refresh')
        if refresh:
            try:
                data=client.request('/auth/v1/token?grant_type=refresh_token',{'refresh_token':refresh})
                access=self.set_session(data)
                return access,client.user(access)
            except ApiError as error:
                if error.status == 503:raise
        self.clear_session()
        raise ApiError(401,'Vui lòng đăng nhập để mở workspace.')

    def origin(self):
        host=self.headers.get('Host','')
        if not host or '/' in host or '\\' in host:
            raise ApiError(403,'Origin không hợp lệ.')
        protocol='http' if os.environ.get('VAPE_LOCAL_DEV')=='1' else 'https'
        return protocol+'://'+host

    def csrf(self):
        if self.headers.get('X-VapeHub-Request') != '1' or self.headers.get('Origin','').rstrip('/') != self.origin():
            raise ApiError(403,'Yêu cầu phải xuất phát từ dashboard cùng domain.')
        if 'application/json' not in self.headers.get('Content-Type','').lower():
            raise ApiError(415,'Dùng Content-Type application/json.')

    def body(self, maximum=16384):
        try:length=int(self.headers.get('Content-Length','0'))
        except ValueError:raise ApiError(400,'Content-Length không hợp lệ.')
        if not 1<=length<=maximum:raise ApiError(413,'Payload vượt giới hạn.')
        try:
            data=json.loads(self.rfile.read(length))
            if not isinstance(data,dict):raise ValueError()
            return data
        except (ValueError,TypeError,UnicodeError,RecursionError):
            raise ApiError(400,'JSON không hợp lệ.') from None

    def dispatch(self, method):
        client=Supabase()
        if self.endpoint=='health':
            return self.reply(200,{'service':'vape-hub','version':3,'auth':'supabase','storage':'supabase','configured':True})
        if self.endpoint=='telemetry':
            if method!='POST':raise ApiError(405,'Dùng POST cho telemetry.')
            auth=self.headers.get('Authorization','')
            if not auth.startswith('Bearer '):raise ApiError(401,'Thiếu token POST riêng của người dùng.')
            data=self.body(65536)
            try:result=client.ingest(auth[7:],data)
            except ValueError as error:
                allowed={'Invalid runtime','Invalid numeric stat','Invalid stats','Invalid race entry','Invalid race level','Invalid control acknowledgment','Invalid config revision','Invalid acquiredRaces','configuredRaces must be an array','Missing sequence','Missing runId','Invalid runtime section: cyborg','Invalid runtime section: ghoul','Invalid runtime section: hop','Invalid runtime section: webhook'}
                detail=str(error) if str(error) in allowed else 'Kiểm tra định dạng dữ liệu account'
                raise ApiError(400,'Snapshot không hợp lệ: '+detail+'.') from None
            except (TypeError,OverflowError):raise ApiError(400,'Snapshot không hợp lệ.') from None
            return self.reply(200,result)
        if self.endpoint=='webhook':
            if method!='POST':raise ApiError(405,'Dùng POST cho webhook.')
            auth=self.headers.get('Authorization','')
            if not auth.startswith('Bearer vh_') or not 40<=len(auth[7:])<=80:raise ApiError(401,'Token POST không hợp lệ.')
            from discord_notify import deliver
            return self.reply(200,deliver(client,auth[7:],self.body(1024)))
        if self.endpoint=='auth':
            if method=='GET':
                _,user=self.identity(client)
                return self.reply(200,{'user':{'id':user['id'],'email':user.get('email','')}})
            if method!='POST':raise ApiError(405,'Method không hỗ trợ.')
            self.csrf();data=self.body();action=data.get('action')
            if action in ('login','signup','forgot'):
                email=str(data.get('email') or '').strip()
                password=str(data.get('password') or '')
                if not re.fullmatch(r'[^\s@]+@[^\s@]+\.[^\s@]+',email) or len(email)>254:raise ApiError(400,'Email không hợp lệ.')
                if action!='forgot' and (not password or len(password)>256):raise ApiError(400,'Mật khẩu không hợp lệ.')
                if action=='signup' and len(password)<12:raise ApiError(400,'Mật khẩu đăng ký cần ít nhất 12 ký tự.')
                if action=='forgot':
                    client.request('/auth/v1/recover?redirect_to='+quote(self.origin(),safe=''),{'email':email})
                    return self.reply(200,{'message':'Nếu email hợp lệ, hướng dẫn khôi phục sẽ được gửi tới hộp thư.'})
                if action=='signup':
                    auth_settings=client.request('/auth/v1/settings')
                    if auth_settings.get('mailer_autoconfirm') is not True:
                        raise ApiError(503,'Đăng ký chưa sẵn sàng. Vui lòng thử lại sau.')
                    result=client.request('/auth/v1/signup?redirect_to='+quote(self.origin(),safe=''),{'email':email,'password':password})
                    if not result.get('access_token') or not result.get('refresh_token'):
                        raise ApiError(503,'Chưa tạo được phiên đăng nhập. Vui lòng thử lại.')
                else:
                    result=client.request('/auth/v1/token?grant_type=password',{'email':email,'password':password})
                access=self.set_session(result);user=client.user(access)
                return self.reply(200,{'user':{'id':user['id'],'email':user.get('email','')}})
            if action=='logout':
                access=self.cookie('vh_access')
                if access:
                    try:client.request('/auth/v1/logout?scope=local',{},jwt=access)
                    except ApiError:pass
                self.clear_session();return self.reply(200,{'ok':True})
            if action=='callback':
                access=str(data.get('access_token') or '');refresh=str(data.get('refresh_token') or '')
                if not access or len(access)>10000 or not refresh or len(refresh)>4096:raise ApiError(400,'Callback không hợp lệ.')
                user=client.user(access)
                renewed=client.request('/auth/v1/token?grant_type=refresh_token',{'refresh_token':refresh})
                verified=client.user(renewed.get('access_token',''))
                if verified['id']!=user['id']:raise ApiError(401,'Phiên xác nhận không trùng khớp.')
                self.set_session(renewed)
                return self.reply(200,{'user':{'id':verified['id'],'email':verified.get('email','')}})
            if action=='password':
                access,_=self.identity(client);password=str(data.get('password') or '')
                if not 12<=len(password)<=256:raise ApiError(400,'Mật khẩu mới cần ít nhất 12 ký tự.')
                client.request('/auth/v1/user',{'password':password},jwt=access,method='PUT')
                return self.reply(200,{'ok':True})
            raise ApiError(400,'Action không hợp lệ.')
        if self.endpoint=='accounts':
            if method not in ('GET','POST'):raise ApiError(405,'Dùng GET hoặc POST cho accounts.')
            if method=='POST':self.csrf()
            access,_=self.identity(client)
            if method=='POST':return self.reply(200,client.account_visibility(access,self.body()))
            return self.reply(200,client.accounts(access))
        if self.endpoint=='groups':
            if method not in ('GET','POST'):raise ApiError(405,'Method không hỗ trợ.')
            if method=='POST':self.csrf()
            access,_=self.identity(client)
            if method=='GET':return self.reply(200,client.workspace(access))
            return self.reply(200,client.edit_workspace(access,self.body()))
        if self.endpoint=='config':
            if method not in ('GET','POST'):raise ApiError(405,'Dùng GET hoặc POST cho cấu hình.')
            if method=='POST':self.csrf()
            access,_=self.identity(client)
            if method=='GET':return self.reply(200,client.race_configs(access))
            return self.reply(200,client.save_race_config(access,self.body()))
        if self.endpoint=='token':
            if method=='POST':self.csrf()
            access,_=self.identity(client)
            if method=='GET':return self.reply(200,client.token_status(access))
            data=self.body();action=data.get('action')
            if action=='rotate':return self.reply(200,client.rotate_token(access))
            if action=='revoke':return self.reply(200,client.revoke_token(access))
            raise ApiError(400,'Action token không hợp lệ.')
        raise ApiError(404,'Không có endpoint này.')

    def run(self, method):
        try:self.dispatch(method)
        except ApiError as error:self.reply(error.status,{'error':error.message})

    def do_GET(self):self.run('GET')
    def do_POST(self):self.run('POST')
    def do_OPTIONS(self):self.reply(405,{'error':'API dashboard dùng cùng domain; không mở CORS.'})

