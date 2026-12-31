import copy
import json
import os
import unittest
from unittest.mock import patch

from discord_notify import deliver, embed_payload
from supabase_client import ApiError, Supabase
from vape_core import normalize
from test_fleet_webhook import DATA, DeliveryClient, Response, URL


class AcquisitionClient(DeliveryClient):
    def acquisition_claim(self, *args):
        self.claims.append(('get', *args))
        return {'status': self.status, 'snapshot': copy.deepcopy(DATA)}

    def acquisition_finish(self, *args):
        self.finish.append(('get', *args))
        return True


class AcquisitionTests(unittest.TestCase):
    def test_get_title_mask_progress_image_and_mentions(self):
        for name in ('Cyborg', 'Ghoul'):
            payload = embed_payload(DATA, name, 'race_acquired')
            self.assertEqual(payload['embeds'][0]['title'], f'Successful Get {name} Race')
            self.assertTrue(payload['embeds'][0]['thumbnail']['url'].endswith('/'+name.lower()+'.png'))
            self.assertEqual(payload['allowed_mentions']['parse'], [])
            self.assertNotIn('Vape_Account', json.dumps(payload))
            self.assertNotIn('V3**', payload['embeds'][0]['description'])

    def test_get_has_separate_durable_claim_and_lease(self):
        with patch.dict(os.environ, {'DISCORD_WEBHOOK_URL': URL}), patch('discord_notify.build_opener') as opener:
            opener.return_value.open.return_value = Response()
            client = AcquisitionClient()
            self.assertEqual(deliver(client, 'token', {'userId':777,'race':'Cyborg','event':'race_acquired'})['status'], 'sent')
            self.assertEqual(client.claims[0][0], 'get')
            self.assertEqual(client.finish[0][0], 'get')
            self.assertEqual(client.claims[0][4], client.finish[0][4])
            self.assertEqual(json.loads(opener.return_value.open.call_args.args[0].data)['embeds'][0]['title'], 'Successful Get Cyborg Race')
            opener.reset_mock()
            self.assertEqual(deliver(AcquisitionClient('sent'), 'token', {'userId':777,'race':'Cyborg','event':'race_acquired'})['status'], 'sent')
            opener.assert_not_called()

    def test_get_rejects_other_races_and_arbitrary_text(self):
        for event in ({'race':'Human','event':'race_acquired'}, {'race':'Cyborg','event':'unknown'}, {'race':'Ghoul','event':'race_acquired','content':'@everyone'}):
            with self.assertRaises(ApiError):
                deliver(AcquisitionClient(), 'token', {'userId':777, **event})

    def test_rpc_uses_only_token_hash_and_separate_get_functions(self):
        client = Supabase()
        calls = []
        client.request = lambda path, body: calls.append((path, body)) or {}
        token = 'vh_'+'x'*43
        client.acquisition_claim(token, 777, 'Cyborg', 'lease')
        client.acquisition_finish(token, 777, 'Cyborg', 'lease', True, 30)
        self.assertTrue(calls[0][0].endswith('/vape_acquisition_claim'))
        self.assertTrue(calls[1][0].endswith('/vape_acquisition_finish'))
        self.assertNotIn(token, json.dumps(calls))

    def test_acquisition_proof_is_strictly_boolean(self):
        data = {'account':{'userId':777,'username':'Test'},'session':{'runId':'test','sequence':1},'acquiredRaces':{'Cyborg':True,'Ghoul':'true','Human':True}}
        result = normalize(data)
        self.assertEqual(result['acquiredRaces'], {'Cyborg':True,'Ghoul':False})
        self.assertFalse(result['races']['Cyborg']['verified'])
        data['acquiredRaces'] = 'bad'
        with self.assertRaises(ValueError): normalize(data)


if __name__ == '__main__':
    unittest.main()
