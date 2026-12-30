import copy
import io
import json
import sys
import unittest
from email.message import Message
from http.cookies import SimpleCookie
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[1]))
from http_api import ApiHandler
from supabase_client import ApiError, Supabase


class FakeSupabase:
    users={'jwt-a':{'id':'owner-a','email':'a@example.test','email_confirmed_at':'2026-01-01'},'jwt-b':{'id':'owner-b','email':'b@example.test','email_confirmed_at':'2026-01-01'}}
    tokens={}
    writes=[]
    auto_confirm=True
    signup_calls=0

    def user(self,jwt):
        if jwt not in self.users:raise ApiError(401,'Invalid session')
        return self.users[jwt]

    def request(self,path,body=None,jwt=None,method=None):
        if path=='/auth/v1/settings':return {'mailer_autoconfirm':self.auto_confirm}
        if path.startswith('/auth/v1/token?grant_type=password'):
            user='a' if body['email']=='a@example.test' else 'b'
            if body['password']!='test-password-123':raise ApiError(400,'Email hoặc mật khẩu không đúng.')
            return {'access_token':'jwt-'+user,'refresh_token':'refresh-'+user,'expires_in':3600}
        if path.startswith('/auth/v1/token?grant_type=refresh_token'):
            user=body['refresh_token'].split('-')[-1]
            if user not in ('a','b'):raise ApiError(401,'Invalid refresh')
            return {'access_token':'jwt-'+user,'refresh_token':'refresh-'+user,'expires_in':3600}
        if path.startswith('/auth/v1/signup'):
            type(self).signup_calls+=1
            return {'access_token':'jwt-a','refresh_token':'refresh-a','expires_in':3600}
        if path.startswith('/auth/v1/recover') or path.startswith('/auth/v1/logout'):
            return {}
        if path=='/auth/v1/user' and method=='PUT':
            self.user(jwt);return {}
        raise AssertionError(path)

    def accounts(self,jwt):
        user=self.user(jwt)
        return {'accounts':[{'owner':user['id']}],'serverTime':100}

    def token_status(self,jwt):
        owner=self.user(jwt)['id'];return {'exists':owner in self.tokens}

    def rotate_token(self,jwt):
        owner=self.user(jwt)['id'];token='vh_'+owner+'-random';self.tokens[owner]=token;return {'token':token}

    def revoke_token(self,jwt):
        self.tokens.pop(self.user(jwt)['id'],None);return {'ok':True}

    def ingest(self,token,payload):
        owner=next((owner for owner,value in self.tokens.items() if value==token),None)
        if not owner:raise ApiError(401,'Invalid token')
        self.writes.append((owner,payload));return {'ok':True,'accepted':True}


def call(endpoint,method='GET',body=None,cookie='',origin='https://vape.example',csrf=True,bearer='',client_class=FakeSupabase):
    handler=ApiHandler.__new__(ApiHandler);handler.endpoint=endpoint
    raw=json.dumps(body).encode() if body is not None else b''
    headers=Message()
    for key,value in {'Host':'vape.example','Origin':origin,'Content-Type':'application/json','Content-Length':str(len(raw)),'Cookie':cookie,'Authorization':'Bearer '+bearer}.items():headers[key]=value
    if csrf:headers['X-VapeHub-Request']='1'
    handler.headers=headers;handler.rfile=io.BytesIO(raw);handler.wfile=io.BytesIO()
    sent={};handler.send_response=lambda status:sent.update(status=status)
    handler.send_header=lambda key,value:sent.setdefault(key,[]).append(value)
    handler.end_headers=lambda:None
    with patch('http_api.Supabase',client_class):handler.run(method)
    sent['body']=json.loads(handler.wfile.getvalue())
    return sent


class AuthTests(unittest.TestCase):
    def setUp(self):FakeSupabase.tokens={};FakeSupabase.writes=[];FakeSupabase.auto_confirm=True;FakeSupabase.signup_calls=0

    def test_login_uses_httponly_secure_cookie(self):
        result=call('auth','POST',{'action':'login','email':'a@example.test','password':'test-password-123'})
        self.assertEqual(result['status'],200)
        self.assertNotIn('access_token',result['body'])
        for cookie in result['Set-Cookie']:
            self.assertIn('HttpOnly',cookie);self.assertIn('Secure',cookie);self.assertIn('SameSite=Lax',cookie)
        self.assertEqual(result['Cache-Control'],['no-store'])

    def test_unauthenticated_accounts_and_tokens_blocked(self):
        self.assertEqual(call('accounts')['status'],401)
        self.assertEqual(call('token')['status'],401)
        self.assertEqual(call('token','POST',{'action':'rotate'})['status'],401)

    def test_csrf_blocked(self):
        body={'action':'login','email':'a@example.test','password':'test-password-123'}
        self.assertEqual(call('auth','POST',body,origin='https://evil.test')['status'],403)
        self.assertEqual(call('auth','POST',body,csrf=False)['status'],403)
        self.assertEqual(call('token','POST',{'action':'rotate'},cookie='vh_access=jwt-a',origin='https://evil.test')['status'],403)

    def test_account_identity_bound_to_cookie(self):
        a=call('accounts',cookie='vh_access=jwt-a')['body']
        b=call('accounts',cookie='vh_access=jwt-b')['body']
        self.assertEqual(a['accounts'][0]['owner'],'owner-a');self.assertEqual(b['accounts'][0]['owner'],'owner-b')

    def test_refreshes_expired_session(self):
        result=call('auth',cookie='vh_access=expired; vh_refresh=refresh-a')
        self.assertEqual(result['status'],200);self.assertEqual(result['body']['user']['id'],'owner-a')
        self.assertIn('Set-Cookie',result)

    def test_token_rotation_and_revocation_are_user_scoped(self):
        token_a=call('token','POST',{'action':'rotate'},cookie='vh_access=jwt-a')['body']['token']
        token_b=call('token','POST',{'action':'rotate'},cookie='vh_access=jwt-b')['body']['token']
        self.assertNotEqual(token_a,token_b)
        call('telemetry','POST',{'owner':'owner-b'},bearer=token_a)
        self.assertEqual(FakeSupabase.writes[-1][0],'owner-a')
        call('token','POST',{'action':'revoke'},cookie='vh_access=jwt-a')
        self.assertEqual(call('telemetry','POST',{},bearer=token_a)['status'],401)
        self.assertEqual(call('telemetry','POST',{},bearer=token_b)['status'],200)

    def test_signup_returns_session_and_enforces_password_policy(self):
        self.assertEqual(call('auth','POST',{'action':'signup','email':'a@example.test','password':'short'})['status'],400)
        result=call('auth','POST',{'action':'signup','email':'a@example.test','password':'test-password-123'})
        self.assertEqual(result['status'],200)
        self.assertEqual(result['body']['user']['id'],'owner-a')
        self.assertNotIn('confirmationRequired',result['body'])
        self.assertIn('Set-Cookie',result)

    def test_signup_does_not_create_pending_account_when_provider_requires_confirmation(self):
        FakeSupabase.auto_confirm=False
        result=call('auth','POST',{'action':'signup','email':'a@example.test','password':'test-password-123'})
        self.assertEqual(result['status'],503)
        self.assertEqual(FakeSupabase.signup_calls,0)
        self.assertNotIn('Set-Cookie',result)

    def test_callback_rejects_mismatched_identity(self):
        result=call('auth','POST',{'action':'callback','access_token':'jwt-a','refresh_token':'refresh-b'})
        self.assertEqual(result['status'],401)

    def test_logout_clears_cookies(self):
        result=call('auth','POST',{'action':'logout'},cookie='vh_access=jwt-a')
        self.assertEqual(result['status'],200)
        self.assertTrue(all('Max-Age=0' in c for c in result['Set-Cookie']))

    def test_legacy_shared_bearer_does_not_open_workspace(self):
        self.assertEqual(call('accounts',bearer='old-dashboard-token')['status'],401)

    def test_bad_credentials_and_payload(self):
        self.assertEqual(call('auth','POST',{'action':'login','email':'a@example.test','password':'bad'})['status'],400)
        self.assertEqual(call('auth','POST',{'action':'login','email':'bad','password':'x'})['status'],400)
        self.assertEqual(call('telemetry','POST',{'large':'x'*66000},bearer='vh_x')['status'],413)


class TokenTests(unittest.TestCase):
    def test_only_hash_is_sent_to_database(self):
        captured=[]
        client=Supabase();client.request=lambda path,body=None,jwt=None:captured.append((path,body,jwt)) or True
        a=client.rotate_token('user-a');b=client.rotate_token('user-b')
        self.assertNotEqual(a['token'],b['token']);self.assertTrue(a['token'].startswith('vh_'))
        self.assertGreaterEqual(len(a['token']),40)
        first=captured[0][1]
        self.assertEqual(len(first['p_hash']),64)
        self.assertNotIn(a['token'],str(first))
        self.assertEqual(captured[0][2],'user-a')


if __name__=='__main__':unittest.main()
