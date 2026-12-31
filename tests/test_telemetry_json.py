import copy
import io
import unittest
from urllib.error import HTTPError
from unittest.mock import patch
from supabase_client import ApiError, Supabase
from test_api import FakeSupabase, call
from vape_core import normalize

BASE={'account':{'userId':7,'username':'Test'},'session':{'runId':'run','sequence':1},'configuredRaces':['Human'],'races':{'Human':{'verified':False,'level':1}},'stats':{'beli':100},'state':'running','runtime':{'version':'3.3','heartbeatSeconds':3,'cyborg':{'state':'unknown','chests':0},'ghoul':{'attempts':0},'hop':[],'webhook':{'status':'idle','pending':0}}}
class JsonClient(FakeSupabase):
    def ingest(self,token,data):return {'ok':True,'snapshot':normalize(data)}

class TelemetryJsonTests(unittest.TestCase):
    def test_roblox_empty_hop_table_is_accepted(self):
        result=call('telemetry','POST',copy.deepcopy(BASE),bearer='Bearer vh_test',client_class=JsonClient)
        self.assertEqual(result['status'],200)
        self.assertEqual(result['body']['snapshot']['runtime']['ghoul']['attempts'],0)
        self.assertEqual(result['body']['snapshot']['runtime']['cyborg']['chests'],0)
        self.assertEqual(result['body']['snapshot']['runtime']['hop']['state'],'')
        self.assertFalse(result['body']['snapshot']['races']['Human']['verified'])

    def test_empty_objects_and_lists_normalize_equally(self):
        for section in ('cyborg','ghoul','hop','webhook'):
            a,b=copy.deepcopy(BASE),copy.deepcopy(BASE)
            a['runtime'][section]=[];b['runtime'][section]={}
            self.assertEqual(normalize(a),normalize(b))
        a,b=copy.deepcopy(BASE),copy.deepcopy(BASE)
        a['runtime']=[];b['runtime']={}
        self.assertEqual(normalize(a),normalize(b))

    def test_nonempty_array_remains_invalid_with_safe_error(self):
        data=copy.deepcopy(BASE);data['runtime']['hop']=['unexpected']
        result=call('telemetry','POST',data,bearer='Bearer vh_test',client_class=JsonClient)
        self.assertEqual(result['status'],400)
        self.assertIn('Invalid runtime section: hop',result['body']['error'])
        self.assertNotIn('unexpected',result['body']['error'])

    def test_missing_config_rpc_has_precise_migration_error(self):
        error=HTTPError('https://example.test',404,'missing',{},io.BytesIO(b'{"code":"PGRST202","message":"function missing"}'))
        with patch('supabase_client.urlopen',side_effect=error):
            with self.assertRaises(ApiError) as caught:Supabase().race_configs('jwt-test')
        self.assertEqual(caught.exception.status,503)
        self.assertIn('005_remote_kaitun.sql',caught.exception.message)
        self.assertNotIn('schema V2',caught.exception.message)
