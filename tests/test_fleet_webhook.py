import copy
import io
import json
import os
import unittest
from unittest.mock import patch
from urllib.error import HTTPError, URLError

from discord_notify import deliver, embed_payload, masked, webhook_url
from supabase_client import ApiError, Supabase
from test_api import FakeSupabase, call

URL = 'https://discord.com/api/webhooks/123456789012345678/' + 'x' * 68
DATA = {'account': {'username': 'Vape_Account'}, 'configuredRaces': ['Human', 'Ghoul'], 'races': {'Human': {'verified': True}, 'Ghoul': {'verified': False}}, 'stats': {'beli': 100, 'fragments': 250}, 'targetBeli': 500000, 'targetFragments': 5000}


class DeliveryClient:
    def __init__(self, status='claimed'):
        self.status, self.finish, self.claims = status, [], []

    def webhook_claim(self, token, user_id, race, lease):
        self.claims.append((token, user_id, race, lease))
        return {'status': self.status, 'snapshot': copy.deepcopy(DATA)}

    def webhook_finish(self, *args):
        self.finish.append(args)
        return True


class Response:
    status = 200
    def __enter__(self): return self
    def __exit__(self, *args): pass


class FleetApiFake(FakeSupabase):
    def workspace(self, jwt):
        return {'owner': self.user(jwt)['id'], 'groups': []}

    def edit_workspace(self, jwt, data):
        return {'ok': True, 'owner': self.user(jwt)['id']}


class FleetTests(unittest.TestCase):
    def test_group_route_requires_cookie_and_csrf(self):
        self.assertEqual(call('groups', client_class=FleetApiFake)['status'], 401)
        self.assertEqual(call('groups', cookie='vh_access=jwt-a', client_class=FleetApiFake)['body']['owner'], 'owner-a')
        self.assertEqual(call('groups', 'POST', {'action': 'save'}, cookie='vh_access=jwt-a', origin='https://evil.test', client_class=FleetApiFake)['status'], 403)
        self.assertEqual(call('groups', 'POST', {'action': 'save'}, cookie='vh_access=jwt-b', client_class=FleetApiFake)['body']['owner'], 'owner-b')

    def test_workspace_mutation_validates_ids_types_and_bounds(self):
        client = Supabase()
        calls = []
        client.request = lambda path, body=None, jwt=None: calls.append((path, body, jwt)) or {}
        for data in ({'action': 'assign', 'userIds': [True]}, {'action': 'assign', 'userIds': []}, {'action': 'save', 'name': 'a', 'color': 'red'}, {'action': 'save', 'id': 'invalid', 'name': 'a', 'color': '#ffffff'}, {'action': 'edit', 'userId': 1, 'note': 'x'*301, 'favorite': True}, {'action': 'notifications', 'enabled': 'true'}):
            with self.assertRaises(ApiError): client.edit_workspace('jwt-a', data)
        self.assertEqual(calls, [])
        client.edit_workspace('jwt-a', {'action': 'assign', 'userIds': [123, 123], 'groupId': None})
        self.assertEqual(calls[0][1], {'p_ids': [123], 'p_group_id': None})
        self.assertEqual(calls[0][2], 'jwt-a')

    def test_mask_and_mentions(self):
        self.assertEqual(masked('Vape_Account'), 'Va***nt')
        self.assertEqual(masked('abc'), 'a***')
        payload = embed_payload(DATA, 'Human')
        self.assertEqual(payload['allowed_mentions'], {'parse': [], 'users': [], 'roles': [], 'replied_user': False})
        self.assertNotIn('Vape_Account', json.dumps(payload))
        self.assertEqual(payload['embeds'][0]['title'], 'Successful Upgraded V3')
        fields = {f['name']: f['value'] for f in payload['embeds'][0]['fields']}
        self.assertEqual(fields['List V3 Need Upgraded'], '**1 / 2 races**')
        self.assertEqual(fields['Beli left'], '499,900')
        self.assertEqual(fields['Fragments left'], '4,750')
        self.assertTrue(payload['embeds'][0]['thumbnail']['url'].endswith('/human.png'))

    def test_secret_not_exposed_and_only_fixed_discord_destination(self):
        for bad in ('http://discord.com/api/webhooks/123/a', 'https://evil.test/', URL+'?other=true', URL.replace('discord.com','discord.com.evil.test')):
            with patch.dict(os.environ, {'DISCORD_WEBHOOK_URL': bad}):
                with self.assertRaises(ApiError) as error: webhook_url()
                self.assertNotIn(bad, error.exception.message)
        client = DeliveryClient()
        with patch.dict(os.environ, {'DISCORD_WEBHOOK_URL': URL}):
            with self.assertRaises(ApiError): deliver(client, 'token', {'userId': 777, 'race': 'Human', 'content': '@everyone @here'})
            with self.assertRaises(ApiError): deliver(client, 'token', {'userId': True, 'race': 'Human'})
        self.assertFalse(client.claims)

    def test_success_dedup_and_timeout_are_safe(self):
        with patch.dict(os.environ, {'DISCORD_WEBHOOK_URL': URL}), patch('discord_notify.build_opener') as opener:
            client = DeliveryClient()
            opener.return_value.open.return_value = Response()
            result = deliver(client, 'token', {'userId': 777, 'race': 'Human'})
            self.assertEqual(result['status'], 'sent')
            self.assertTrue(client.finish[0][-2])
            request = opener.return_value.open.call_args.args[0]
            self.assertEqual(json.loads(request.data)['allowed_mentions']['parse'], [])
            opener.reset_mock()
            self.assertEqual(deliver(DeliveryClient('sent'), 'token', {'userId': 777, 'race': 'Human'})['status'], 'sent')
            opener.assert_not_called()
            opener.return_value.open.side_effect = URLError('private error')
            client = DeliveryClient()
            result = deliver(client, 'token', {'userId': 777, 'race': 'Human'})
            self.assertEqual(result['status'], 'pending')
            self.assertNotIn('private', json.dumps(result))
            self.assertFalse(client.finish[0][-2])

    def test_rate_limit_obeys_discord_retry_after(self):
        with patch.dict(os.environ, {'DISCORD_WEBHOOK_URL': URL}), patch('discord_notify.build_opener') as opener:
            opener.return_value.open.side_effect = HTTPError(URL, 429, 'limited', {}, io.BytesIO(b'{"retry_after": 19.5}'))
            result = deliver(DeliveryClient(), 'token', {'userId': 777, 'race': 'Human'})
            self.assertEqual(result['retryAfter'], 20)

    def test_webhook_route_requires_bearer_and_never_accepts_get(self):
        self.assertEqual(call('webhook')['status'], 405)
        self.assertEqual(call('webhook','POST',{'userId':777,'race':'Human'})['status'],401)


if __name__ == '__main__': unittest.main()
