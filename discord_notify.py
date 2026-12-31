import json
import math
import os
import re
import uuid
from datetime import datetime, timezone
from urllib.error import HTTPError, URLError
from urllib.request import HTTPRedirectHandler, Request, build_opener

from supabase_client import ApiError
from vape_core import RACES, race

SITE = 'https://vape-hub-kaitunrace.vercel.app'
LABELS = {'Mink': 'Rabbit', 'Fishman': 'Shark', 'Skypiea': 'Angel'}
COLORS = {'Human': 14781315, 'Mink': 9944292, 'Fishman': 7849948, 'Skypiea': 14666382, 'Ghoul': 11772123, 'Cyborg': 9091000, 'Draco': 14261370}


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        return None


def webhook_url():
    value = os.environ.get('DISCORD_WEBHOOK_URL', '').strip()
    if not re.fullmatch(r'https://discord\.com/api/webhooks/[0-9]{17,22}/[A-Za-z0-9_-]{40,150}', value):
        raise ApiError(503, 'Thông báo Discord chưa được cấu hình trên server.')
    return value + '?wait=true'


def masked(value):
    value = re.sub(r'[^A-Za-z0-9_]', '', str(value))[:32]
    return value[:2] + '***' + value[-2:] if len(value) > 4 else value[:1] + '***'


def amount(value):
    return f'{int(value):,}' if isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value) else '—'


def remaining(data, key, target):
    value = data.get('stats', {}).get(key)
    goal = data.get(target, 0)
    if value is None:
        return '—'
    return amount(max(0, goal - value))


def embed_payload(data, completed_race, event='v3'):
    configured = [name for name in data.get('configuredRaces', []) if name in RACES]
    verified = data.get('races', {})
    done = sum(verified.get(name, {}).get('verified') is True for name in configured)
    checklist = '\n'.join(('✅ ' if verified.get(name, {}).get('verified') is True else '▫️ ') + LABELS.get(name, name) for name in configured)
    label = LABELS.get(completed_race, completed_race)
    stats = data.get('stats', {})
    return {
        'username': 'Vape Hub',
        'avatar_url': SITE + '/assets/vape-hub-logo.webp',
        'allowed_mentions': {'parse': [], 'users': [], 'roles': [], 'replied_user': False},
        'tts': False,
        'embeds': [{
            'title': f'Successful Get {completed_race} Race' if event == 'race_acquired' else 'Successful Upgraded V3',
            'description': f'**{label}** · Race acquired' if event == 'race_acquired' else f'**{label} V3** · Upgrade completed',
            'color': COLORS[completed_race],
            'thumbnail': {'url': SITE + '/assets/' + completed_race.lower() + '.png'},
            'fields': [
                {'name': 'Account', 'value': '`' + masked(data.get('account', {}).get('username', '')) + '`', 'inline': True},
                {'name': 'List V3 Need Upgraded', 'value': f'**{done} / {len(configured)} races**', 'inline': True},
                {'name': 'Race route', 'value': checklist or '—', 'inline': False},
                {'name': 'Beli', 'value': amount(stats.get('beli')), 'inline': True},
                {'name': 'Fragments', 'value': amount(stats.get('fragments')), 'inline': True},
                {'name': 'Beli left', 'value': remaining(data, 'beli', 'targetBeli'), 'inline': True},
                {'name': 'Fragments left', 'value': remaining(data, 'fragments', 'targetFragments'), 'inline': True},
            ],
            'footer': {'text': 'Vape Hub · Get Race' if event == 'race_acquired' else 'Vape Hub · Race V3'},
            'timestamp': datetime.now(timezone.utc).isoformat(),
        }],
    }


def deliver(client, token, body):
    account_id, name = body.get('userId'), race(body.get('race'))
    event = body.get('event', 'v3')
    if event not in ('v3', 'race_acquired') or event == 'race_acquired' and name not in ('Cyborg', 'Ghoul'):
        raise ApiError(400, 'Event race không hợp lệ.')
    if isinstance(account_id, bool) or not isinstance(account_id, int) or not 0 < account_id <= 10**13 or not name:
        raise ApiError(400, 'Event V3 không hợp lệ.')
    if set(body) - {'userId', 'race', 'event'}:
        raise ApiError(400, 'Event chỉ nhận userId, race và event.')
    target = webhook_url()
    lease = str(uuid.uuid4())
    claim_fn = client.acquisition_claim if event == 'race_acquired' else client.webhook_claim
    finish_fn = client.acquisition_finish if event == 'race_acquired' else client.webhook_finish
    claim = claim_fn(token, account_id, name, lease)
    if claim.get('status') != 'claimed':
        return {'ok': True, **claim}
    payload = embed_payload(claim['snapshot'], name, event)
    sent, retry = False, 30
    try:
        request = Request(target, data=json.dumps(payload, ensure_ascii=False).encode(), headers={'Content-Type': 'application/json', 'User-Agent': 'VapeHub/3.0'}, method='POST')
        with build_opener(NoRedirect()).open(request, timeout=8) as response:
            sent = response.status in (200, 204)
    except HTTPError as error:
        if error.code == 429:
            try:
                retry = max(5, min(3600, math.ceil(float(json.loads(error.read(4096)).get('retry_after', 30)))))
            except (ValueError, TypeError, OverflowError):
                retry = 60
    except (URLError, OSError, TimeoutError):
        retry = 60
    finish_fn(token, account_id, name, lease, sent, retry)
    if not sent:
        return {'ok': True, 'status': 'pending', 'retryAfter': retry}
    return {'ok': True, 'status': 'sent'}

