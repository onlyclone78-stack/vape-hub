import copy
import hashlib
import json
import os
import secrets
import time
import re
import uuid
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode, urlsplit
from urllib.request import Request, urlopen

from vape_core import normalize

DEFAULT_URL = 'https://emivajinhhqrwgifwzmu.supabase.co'
DEFAULT_KEY = 'sb_publishable_rXn91YlS7RWI4WyvK4D_zQ_UJYVQ5Y9'


class ApiError(Exception):
    def __init__(self, status, message):
        self.status, self.message = status, message
        super().__init__(message)


def settings():
    base = os.environ.get('SUPABASE_URL', DEFAULT_URL).strip().rstrip('/')
    key = os.environ.get('SUPABASE_PUBLISHABLE_KEY', DEFAULT_KEY).strip()
    parsed = urlsplit(base)
    if parsed.scheme != 'https' or not parsed.hostname or parsed.path or parsed.query or parsed.fragment or parsed.username:
        raise ApiError(503, 'SUPABASE_URL không đúng định dạng.')
    if not key.startswith('sb_publishable_'):
        raise ApiError(503, 'Dùng SUPABASE_PUBLISHABLE_KEY của project.')
    return base, key


class Supabase:
    def __init__(self):
        self.base, self.key = settings()

    def request(self, path, body=None, jwt=None, method=None):
        headers = {'apikey':self.key, 'Content-Type':'application/json', 'User-Agent':'VapeHub/2.0'}
        if jwt:
            headers['Authorization'] = 'Bearer ' + jwt
        data = json.dumps(body, ensure_ascii=False, allow_nan=False).encode() if body is not None else None
        request = Request(self.base + path, data=data, headers=headers, method=method or ('POST' if data is not None else 'GET'))
        try:
            with urlopen(request, timeout=10) as response:
                raw = response.read()
                return json.loads(raw) if raw else {}
        except HTTPError as error:
            try:
                detail = json.loads(error.read(4096))
                code = str(detail.get('msg') or detail.get('message') or detail.get('error_description') or detail.get('error_code') or '')
            except (ValueError, UnicodeError):
                code = ''
            if 'INVALID_TOKEN' in code:
                raise ApiError(401, 'Token POST không hợp lệ hoặc đã thu hồi.') from None
            if 'RATE_LIMIT' in code or error.code == 429:
                raise ApiError(429, 'Đã đạt giới hạn yêu cầu. Vui lòng thử lại sau.') from None
            if 'ACCOUNT_LIMIT' in code:
                raise ApiError(409, 'Workspace đạt giới hạn 200 account Roblox.') from None
            if 'INVALID_SNAPSHOT' in code:
                raise ApiError(400, 'Dữ liệu account không hợp lệ.') from None
            for name,message in {'GROUP_DUPLICATE':'Tên group đã tồn tại.','GROUP_LIMIT':'Tối đa 50 group.','GROUP_NOT_FOUND':'Không tìm thấy group.','ACCOUNT_NOT_FOUND':'Không tìm thấy account trong workspace.','INVALID_GROUP':'Tên hoặc màu group không hợp lệ.','INVALID_ACCOUNTS':'Danh sách account không hợp lệ.','INVALID_ACCOUNT_META':'Ghi chú không hợp lệ.','UNVERIFIED_RACE':'Race chưa được xác nhận V3 trong lộ trình.','INVALID_EVENT':'Event V3 không hợp lệ.'}.items():
                if name in code:raise ApiError(409 if name=='GROUP_DUPLICATE' else 400,message) from None
            if error.code in (401, 403) or 'AUTH_REQUIRED' in code:
                raise ApiError(401, 'Phiên đăng nhập không hợp lệ.') from None
            if path.startswith('/auth/'):
                known = {'Invalid login credentials':'Email hoặc mật khẩu không đúng.',
                         'Email not confirmed':'Tài khoản này chưa được kích hoạt.',
                         'User already registered':'Không thể tạo tài khoản với thông tin này.',
                         'Signups not allowed for this instance':'Project chưa bật đăng ký.',
                         'Unable to validate email address: invalid format':'Email không hợp lệ.'}
                message = next((message for text, message in known.items() if text in code), 'Không thể xử lý yêu cầu đăng nhập. Kiểm tra cấu hình email và thử lại.')
                raise ApiError(400, message) from None
            if error.code == 404:
                function_name=path.split('?',1)[0].rsplit('/',1)[-1]
                missing={
                    'vape_config_list':'Web Control chưa sẵn sàng: cần migration 005_remote_kaitun.sql.',
                    'vape_config_save':'Web Control chưa sẵn sàng: cần migration 005_remote_kaitun.sql.',
                    'vape_archive_list':'Xóa và khôi phục account cần migration 006_account_archive.sql.',
                    'vape_account_visibility':'Xóa và khôi phục account cần migration 006_account_archive.sql.',
                    'vape_acquisition_claim':'Webhook lấy race cần migration 004_race_acquisitions.sql.',
                    'vape_acquisition_finish':'Webhook lấy race cần migration 004_race_acquisitions.sql.',
                }
                message=missing.get(function_name,'Database chưa đủ bảng hoặc hàm cần thiết. Kiểm tra schema và migration tương ứng.')
                raise ApiError(503,message) from None
            raise ApiError(503, 'Database chưa sẵn sàng. Kiểm tra schema V2 và Data API.') from None
        except (URLError, TimeoutError, OSError, ValueError):
            raise ApiError(503, 'Không kết nối được Supabase. Vui lòng thử lại.') from None

    def user(self, jwt):
        user = self.request('/auth/v1/user', jwt=jwt)
        if not user.get('id') or not user.get('email_confirmed_at'):
            raise ApiError(401, 'Cần đăng nhập bằng tài khoản đã được kích hoạt.')
        return user

    def accounts(self, jwt):
        accounts, offset, now = [], 0, time.time()*1000
        while True:
            rows = self.request('/rest/v1/vape_accounts_v2?' + urlencode({'select':'snapshot', 'order':'id.asc', 'limit':100, 'offset':offset}), jwt=jwt)
            for row in rows:
                stored = row['snapshot']
                try:
                    item = normalize(stored)
                    item['updatedAt'] = float(stored['updatedAt'])
                    item['events'] = [{'time':float(e['time']), 'kind':str(e['kind'])[:30], 'message':str(e['message'])[:240]} for e in stored.get('events',[])[:12]]
                    item['history'] = [{'time':float(h['time']), 'beli':h.get('beli'), 'fragments':h.get('fragments'), 'completed':h.get('completed')} for h in stored.get('history',[])[-30:]]
                except (ValueError, TypeError, KeyError):
                    raise ApiError(503, 'Có snapshot không hợp lệ trong workspace.') from None
                item['online'] = now-item['updatedAt'] < 60000 and item['state'] != 'stopped'
                accounts.append(item)
            if len(rows) < 100:
                break
            offset += len(rows)
        accounts.sort(key=lambda a:a['updatedAt'], reverse=True)
        workspace=self.workspace(jwt)
        metadata={item['userId']:item for item in workspace.pop('metadata',[])}
        for item in accounts:
            item['meta']=metadata.get(item['account']['userId'],{'groupId':None,'favorite':False,'note':''})
        archive_ready=True
        try:
            archived=self.request('/rest/v1/rpc/vape_archive_list',{},jwt=jwt).get('accounts',[])
        except ApiError as error:
            if error.status!=503:raise
            archive_ready=False;archived=[]
        hidden={row['userId']:row.get('archivedAt') for row in archived}
        archived_accounts=[{'userId':a['account']['userId'],'username':a['account']['username'],'archivedAt':hidden[a['account']['userId']]} for a in accounts if a['account']['userId'] in hidden]
        return {'accounts':[a for a in accounts if a['account']['userId'] not in hidden], 'archivedAccounts':archived_accounts,'archiveReady':archive_ready,'serverTime':now, **workspace}

    def account_visibility(self,jwt,data):
        ids,hidden=data.get('userIds'),data.get('hidden')
        if set(data)-{'userIds','hidden'} or not isinstance(ids,list) or not 1<=len(ids)<=200 or any(isinstance(i,bool) or not isinstance(i,int) or not 0<i<=10**13 for i in ids) or not isinstance(hidden,bool):raise ApiError(400,'Danh sách account hoặc trạng thái xóa không hợp lệ.')
        result=self.request('/rest/v1/rpc/vape_account_visibility',{'p_ids':list(dict.fromkeys(ids)),'p_hidden':hidden},jwt=jwt)
        return {'ok':True,'updated':result}

    def workspace(self,jwt):
        result=self.request('/rest/v1/rpc/vape_workspace',{},jwt=jwt)
        result['webhookConfigured']=bool(os.environ.get('DISCORD_WEBHOOK_URL','').strip())
        return result

    def edit_workspace(self,jwt,data):
        action=data.get('action')
        def identifier(value,nullable=False):
            if nullable and value is None:return None
            try:return str(uuid.UUID(str(value)))
            except (ValueError,TypeError,AttributeError):raise ApiError(400,'Group ID không hợp lệ.') from None
        def account_id(value):
            if isinstance(value,bool) or not isinstance(value,int) or not 0<value<=10**13:raise ApiError(400,'Account ID không hợp lệ.')
            return value
        if action=='save':
            name,color=data.get('name'),data.get('color')
            if not isinstance(name,str) or not 1<=len(name.strip())<=40 or not isinstance(color,str) or not re.fullmatch(r'#[0-9a-fA-F]{6}',color):raise ApiError(400,'Tên hoặc màu group không hợp lệ.')
            self.request('/rest/v1/rpc/vape_group_save',{'p_id':identifier(data.get('id'),True),'p_name':name.strip(),'p_color':color},jwt=jwt)
        elif action=='delete':
            self.request('/rest/v1/rpc/vape_group_delete',{'p_id':identifier(data.get('id'))},jwt=jwt)
        elif action=='assign':
            ids=data.get('userIds')
            if not isinstance(ids,list) or not 1<=len(ids)<=200:raise ApiError(400,'Chọn từ 1 đến 200 account.')
            self.request('/rest/v1/rpc/vape_accounts_assign',{'p_ids':list(dict.fromkeys(account_id(value) for value in ids)),'p_group_id':identifier(data.get('groupId'),True)},jwt=jwt)
        elif action=='edit':
            note,favorite=data.get('note'),data.get('favorite')
            if not isinstance(note,str) or len(note)>300 or not isinstance(favorite,bool):raise ApiError(400,'Ghi chú không hợp lệ.')
            self.request('/rest/v1/rpc/vape_account_edit',{'p_id':account_id(data.get('userId')),'p_note':note,'p_favorite':favorite},jwt=jwt)
        elif action=='notifications':
            if not isinstance(data.get('enabled'),bool):raise ApiError(400,'Cấu hình thông báo không hợp lệ.')
            self.request('/rest/v1/rpc/vape_notifications_set',{'p_enabled':data['enabled']},jwt=jwt)
        else:raise ApiError(400,'Action không hợp lệ.')
        return {'ok':True}

    def token_hash(self,token):
        if not isinstance(token,str) or not token.startswith('vh_') or not 40<=len(token)<=80:raise ApiError(401,'Token POST không hợp lệ.')
        return hashlib.sha256(token.encode()).hexdigest()

    def webhook_claim(self,token,account_id,name,lease):
        return self.request('/rest/v1/rpc/vape_webhook_claim',{'p_hash':self.token_hash(token),'p_id':account_id,'p_race':name,'p_lease':lease})

    def webhook_finish(self,token,account_id,name,lease,sent,retry):
        return self.request('/rest/v1/rpc/vape_webhook_finish',{'p_hash':self.token_hash(token),'p_id':account_id,'p_race':name,'p_lease':lease,'p_sent':sent,'p_retry':retry})

    def acquisition_claim(self,token,account_id,name,lease):
        return self.request('/rest/v1/rpc/vape_acquisition_claim',{'p_hash':self.token_hash(token),'p_id':account_id,'p_race':name,'p_lease':lease})

    def acquisition_finish(self,token,account_id,name,lease,sent,retry):
        return self.request('/rest/v1/rpc/vape_acquisition_finish',{'p_hash':self.token_hash(token),'p_id':account_id,'p_race':name,'p_lease':lease,'p_sent':sent,'p_retry':retry})

    def race_configs(self,jwt):
        return self.request('/rest/v1/rpc/vape_config_list',{},jwt=jwt)

    def save_race_config(self,jwt,data):
        from vape_core import RACES
        ids,names,paused,inherit=data.get('userIds'),data.get('races'),data.get('paused'),data.get('inherit',False)
        if set(data)-{'userIds','races','paused','inherit'}:raise ApiError(400,'Cấu hình chứa trường không hỗ trợ.')
        if not isinstance(ids,list) or not 1<=len(ids)<=200 or any(isinstance(i,bool) or not isinstance(i,int) or not 0<=i<=10**13 for i in ids):raise ApiError(400,'Chọn từ 1 đến 200 account hợp lệ.')
        if not isinstance(names,list) or len(names)>7 or any(not isinstance(n,str) or n not in RACES for n in names) or len(set(names))!=len(names):raise ApiError(400,'Danh sách race không hợp lệ.')
        if not isinstance(paused,bool) or not isinstance(inherit,bool):raise ApiError(400,'Trạng thái cấu hình không hợp lệ.')
        if inherit and 0 in ids:raise ApiError(400,'Không thể xóa cấu hình mặc định bằng thao tác này.')
        result=self.request('/rest/v1/rpc/vape_config_save',{'p_ids':list(dict.fromkeys(ids)),'p_races':names,'p_paused':paused,'p_inherit':inherit},jwt=jwt)
        return {'ok':True,**result}

    def token_status(self, jwt):
        return self.request('/rest/v1/rpc/vape_token_status', {}, jwt=jwt)

    def rotate_token(self, jwt):
        token = 'vh_' + secrets.token_urlsafe(32)
        digest = hashlib.sha256(token.encode()).hexdigest()
        self.request('/rest/v1/rpc/vape_token_rotate', {'p_hash':digest, 'p_prefix':token[:10]}, jwt=jwt)
        return {'token':token, 'message':'Token chỉ hiện một lần. Token cũ đã bị thay thế.'}

    def revoke_token(self, jwt):
        self.request('/rest/v1/rpc/vape_token_revoke', {}, jwt=jwt)
        return {'ok':True}

    def ingest(self, token, payload):
        if not token.startswith('vh_') or not 40 <= len(token) <= 80:
            raise ApiError(401, 'Token POST không hợp lệ.')
        data = normalize(payload)
        result = self.request('/rest/v1/rpc/vape_ingest', {'p_hash':hashlib.sha256(token.encode()).hexdigest(), 'p_snapshot':data})
        return {'ok':True, **result}

