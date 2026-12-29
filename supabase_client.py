import copy
import hashlib
import json
import os
import secrets
import time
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
            if error.code in (401, 403) or 'AUTH_REQUIRED' in code:
                raise ApiError(401, 'Phiên đăng nhập không hợp lệ hoặc email chưa xác nhận.') from None
            if path.startswith('/auth/'):
                known = {'Invalid login credentials':'Email hoặc mật khẩu không đúng.',
                         'Email not confirmed':'Hãy xác nhận email trước khi đăng nhập.',
                         'User already registered':'Không thể tạo tài khoản với thông tin này.',
                         'Signups not allowed for this instance':'Project chưa bật đăng ký.',
                         'Unable to validate email address: invalid format':'Email không hợp lệ.'}
                message = next((message for text, message in known.items() if text in code), 'Không thể xử lý yêu cầu đăng nhập. Kiểm tra cấu hình email và thử lại.')
                raise ApiError(400, message) from None
            if error.code == 404:
                raise ApiError(503, 'Chưa có schema V2. Chạy toàn bộ database/schema.sql.') from None
            raise ApiError(503, 'Database chưa sẵn sàng. Kiểm tra schema V2 và Data API.') from None
        except (URLError, TimeoutError, OSError, ValueError):
            raise ApiError(503, 'Không kết nối được Supabase. Vui lòng thử lại.') from None

    def user(self, jwt):
        user = self.request('/auth/v1/user', jwt=jwt)
        if not user.get('id') or not user.get('email_confirmed_at'):
            raise ApiError(401, 'Cần đăng nhập và xác nhận email.')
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
        return {'accounts':accounts, 'serverTime':now}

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
