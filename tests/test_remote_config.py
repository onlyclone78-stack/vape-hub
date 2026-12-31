import unittest
from supabase_client import ApiError, Supabase
from test_api import FakeSupabase, call
from vape_core import normalize


class ConfigFake(FakeSupabase):
    def race_configs(self,jwt):
        return {'configs':[],'owner':self.user(jwt)['id']}

    def save_race_config(self,jwt,data):
        return {'ok':True,'owner':self.user(jwt)['id']}


class ConfigTests(unittest.TestCase):
    def test_config_uses_session_and_csrf(self):
        self.assertEqual(call('config',client_class=ConfigFake)['status'],401)
        self.assertEqual(call('config',cookie='vh_access=jwt-a',client_class=ConfigFake)['body']['owner'],'owner-a')
        self.assertEqual(call('config',cookie='vh_access=jwt-b',client_class=ConfigFake)['body']['owner'],'owner-b')
        self.assertEqual(call('config','POST',{'userIds':[1]},cookie='vh_access=jwt-a',origin='https://evil.test',client_class=ConfigFake)['status'],403)

    def test_reject_arbitrary_code_invalid_races_and_scope(self):
        client=Supabase()
        calls=[]
        client.request=lambda path,body,jwt=None:calls.append((path,body,jwt)) or {}
        base={'userIds':[1],'races':['Human','Ghoul'],'paused':False}
        for data in ({**base,'code':'print(1)'},{**base,'races':['loadstring']},{**base,'races':['Human','Human']},{**base,'userIds':[True]},{**base,'userIds':[]},{**base,'userIds':[1]*201},{**base,'paused':'false'},{**base,'inherit':True,'userIds':[0]}):
            with self.assertRaises(ApiError):client.save_race_config('jwt-a',data)
        self.assertEqual(calls,[])
        client.save_race_config('jwt-a',base)
        self.assertEqual(calls[0][1],{'p_ids':[1],'p_races':['Human','Ghoul'],'p_paused':False,'p_inherit':False})
        self.assertEqual(calls[0][2],'jwt-a')

    def test_ack_never_changes_verified_races(self):
        payload={'account':{'userId':1,'username':'Test'},'session':{'runId':'x','sequence':1},'control':{'supported':True,'revision':100,'source':'account','paused':True}}
        result=normalize(payload)
        self.assertEqual(result['control'],payload['control'])
        self.assertFalse(result['races']['Human']['verified'])
        payload['control']['revision']=1.5
        with self.assertRaises(ValueError):normalize(payload)


if __name__=='__main__':unittest.main()
