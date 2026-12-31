import unittest
from supabase_client import ApiError, Supabase
from test_api import FakeSupabase, call
from vape_core import normalize

class ArchiveFake(FakeSupabase):
    def account_visibility(self,jwt,data):return {'ok':True,'owner':self.user(jwt)['id']}

class AccountStatusTests(unittest.TestCase):
    def test_archive_cookie_and_csrf(self):
        body={'userIds':[7],'hidden':True}
        self.assertEqual(call('accounts','POST',body,client_class=ArchiveFake)['status'],401)
        self.assertEqual(call('accounts','POST',body,cookie='vh_access=jwt-a',origin='https://evil.test',client_class=ArchiveFake)['status'],403)
        self.assertEqual(call('accounts','POST',body,cookie='vh_access=jwt-b',client_class=ArchiveFake)['body']['owner'],'owner-b')

    def test_archive_validation(self):
        c=Supabase();requests=[]
        c.request=lambda path,body,jwt=None:requests.append((path,body,jwt)) or 1
        for body in ({'userIds':[],'hidden':True},{'userIds':[True],'hidden':True},{'userIds':[7],'hidden':'true'},{'userIds':[7],'hidden':True,'owner':'x'}):
            with self.assertRaises(ApiError):c.account_visibility('jwt-a',body)
        self.assertEqual(requests,[])
        self.assertTrue(c.account_visibility('jwt-a',{'userIds':[7,7],'hidden':False})['ok'])
        self.assertEqual(requests[0][1],{'p_ids':[7],'p_hidden':False})
        self.assertEqual(requests[0][2],'jwt-a')

    def test_runtime_strict_and_does_not_prove_v3(self):
        base={'account':{'userId':7,'username':'Test'},'session':{'runId':'run','sequence':1}}
        result=normalize({**base,'runtime':{'heartbeatSeconds':3,'webhook':{'status':'pending','pending':2,'httpStatus':503,'error':'x'*1000,'secret':'mustdrop'},'extra':'mustdrop'}})
        self.assertEqual(result['runtime']['webhook']['pending'],2)
        self.assertEqual(len(result['runtime']['webhook']['error']),240)
        self.assertNotIn('secret',result['runtime']['webhook'])
        self.assertNotIn('extra',result['runtime'])
        self.assertFalse(result['races']['Cyborg']['verified'])
        for runtime in ([1],{'ghoul':[1]},{'hop':{'age':float('nan')}},{'webhook':{'pending':-1}}):
            with self.assertRaises(ValueError):normalize({**base,'runtime':runtime})
