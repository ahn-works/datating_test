#!/usr/bin/env python3
"""Refresh verified Naver places for actual member regions and DataLab comparisons.

Run only in GitHub Actions with dedicated Firestore service-account credentials.
No guessed venues, coordinates, popularity, or realtime-search ranking is written.
"""
import datetime as dt
import hashlib
import html
import json
import os
import re
import urllib.error
import urllib.parse
import urllib.request

from google.oauth2 import service_account
from google.auth.transport.requests import Request

import trend_top10

SCOPE = 'https://www.googleapis.com/auth/datastore'
SOURCE_PLACES = 'Naver Local Search'
SOURCE_TRENDS = 'Naver DataLab Search Trends'
TOPICS = ['카페', '맛집', '공원', '코인노래방']
TREND_GROUPS = [
    {'groupName': '러닝', 'keywords': ['러닝', '러닝화']},
    {'groupName': '원데이클래스', 'keywords': ['원데이클래스', '도자기 클래스']},
    {'groupName': '전시', 'keywords': ['전시회', '미술 전시']},
    {'groupName': '보드게임', 'keywords': ['보드게임', '보드게임 카페']},
    {'groupName': '디저트', 'keywords': ['디저트 카페', '베이커리']},
]


def region_key(region):
    return hashlib.sha256(region.strip().encode('utf-8')).hexdigest()[:24]


def coordinate(raw, lower, upper):
    try:
        value = float(raw)
        if value > upper:
            value /= 10000000
        return value if lower < value < upper else None
    except (ValueError, TypeError):
        return None


def request_json(url, headers, body=None, method=None):
    data = None if body is None else json.dumps(body, ensure_ascii=False).encode('utf-8')
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    with urllib.request.urlopen(req, timeout=20) as response:
        return json.load(response)


def firestore_headers(credentials):
    credentials.refresh(Request())
    return {'Authorization': 'Bearer ' + credentials.token, 'Content-Type': 'application/json'}


def firestore_value(value):
    if isinstance(value, bool):
        return {'booleanValue': value}
    if isinstance(value, int):
        return {'integerValue': str(value)}
    if isinstance(value, float):
        return {'doubleValue': value}
    if isinstance(value, str):
        return {'stringValue': value}
    if isinstance(value, list):
        return {'arrayValue': {'values': [firestore_value(item) for item in value]}}
    if isinstance(value, dict):
        return {'mapValue': {'fields': {key: firestore_value(item) for key, item in value.items()}}}
    raise TypeError('Unsupported Firestore value')


def user_regions(base_url, headers):
    regions = set()
    page_token = ''
    while True:
        params = {'pageSize': '100', 'mask.fieldPaths': 'location'}
        if page_token:
            params['pageToken'] = page_token
        response = request_json(base_url + '/users?' + urllib.parse.urlencode(params), headers)
        for document in response.get('documents', []):
            location = document.get('fields', {}).get('location', {}).get('stringValue', '').strip()
            if location and location != '동네 미설정' and len(location) <= 80:
                regions.add(location)
        page_token = response.get('nextPageToken', '')
        if not page_token:
            return sorted(regions)


def local_places(region, client_id, client_secret):
    headers = {'X-NCP-APIGW-API-KEY-ID': client_id, 'X-NCP-APIGW-API-KEY': client_secret}
    tokens = region.split()
    # Require the municipality and neighborhood when available; avoid same-name villages elsewhere.
    required = tokens[-2:] if len(tokens) >= 2 else tokens
    found = {}
    for topic in TOPICS:
        query = urllib.parse.urlencode({'query': region + ' ' + topic, 'display': 5, 'sort': 'random'})
        result = request_json('https://naverapihub.apigw.ntruss.com/search/v1/local?' + query, headers)
        for item in result.get('items', []):
            address = item.get('roadAddress') or item.get('address') or ''
            if not all(token in address for token in required):
                continue
            lat = coordinate(item.get('mapy'), 30, 45)
            lng = coordinate(item.get('mapx'), 120, 135)
            name = re.sub(r'<[^>]+>', '', html.unescape(item.get('title', ''))).strip()
            if not name or lat is None or lng is None:
                continue
            ident = hashlib.sha256((name + '|' + address).encode('utf-8')).hexdigest()[:16]
            found[ident] = {'id': 'naver_' + ident, 'name': name, 'address': item.get('address', ''),
                            'roadAddress': item.get('roadAddress', ''), 'category': item.get('category', ''),
                            'lat': lat, 'lng': lng, 'region': region, 'source': SOURCE_PLACES}
    return list(found.values())


def data_lab(client_id, client_secret):
    today = dt.date.today()
    start = today - dt.timedelta(days=21)
    headers = {'X-NCP-APIGW-API-KEY-ID': client_id, 'X-NCP-APIGW-API-KEY': client_secret,
               'Content-Type': 'application/json'}
    result = request_json('https://naverapihub.apigw.ntruss.com/search-trend/v1/search', headers, {
        'startDate': start.isoformat(), 'endDate': today.isoformat(), 'timeUnit': 'week',
        'keywordGroups': TREND_GROUPS, 'device': 'mo', 'ages': ['3', '4', '5', '6', '7', '8'],
    }, method='POST')
    items = []
    for row in result.get('results', []):
        series = row.get('data') or []
        if not series:
            continue
        latest = float(series[-1].get('ratio', 0))
        previous = float(series[-2].get('ratio', 0)) if len(series) > 1 else None
        items.append({'keyword': row.get('title', ''), 'category': '선정 키워드 비교',
                      'ratio': round(latest, 1), 'previousRatio': round(previous, 1) if previous is not None else 0,
                      'change': '관심도 ' + str(round(latest))})
    items.sort(key=lambda item: item['ratio'], reverse=True)
    for index, item in enumerate(items):
        item['rank'] = index + 1
    return items


def feed_words():
    request = urllib.request.Request(trend_top10.RSS_URL, headers={'User-Agent': 'Mozilla/5.0'})
    with urllib.request.urlopen(request, timeout=20) as response:
        return trend_top10.parse_rss(response.read())


def top10(client_id, client_secret):
    """구글 급상승어 + 모임 낱말을 19~49세 검색량 순으로."""
    feed = feed_words()
    words = trend_top10.on_topic(feed)
    print('Google trending feed: ' + str(len(feed)) + ' words, on topic: ' + str(len(words)))
    if not feed:
        # 급상승어 없이 만든 순위를 '구글 급상승어' 이름으로 저장하지 않는다.
        return []
    end = (dt.datetime.now(dt.timezone.utc) + dt.timedelta(hours=9)).date() - dt.timedelta(days=1)
    headers = {'X-NCP-APIGW-API-KEY-ID': client_id, 'X-NCP-APIGW-API-KEY': client_secret,
               'Content-Type': 'application/json'}

    def fetch(groups):
        return request_json('https://naverapihub.apigw.ntruss.com/search-trend/v1/search', headers, {
            'startDate': (end - dt.timedelta(days=trend_top10.DAYS - 1)).isoformat(),
            'endDate': end.isoformat(), 'timeUnit': 'date', 'keywordGroups': groups,
            'device': 'mo', 'ages': ['3', '4', '5', '6', '7', '8'],
        }, method='POST').get('results', [])

    candidates = trend_top10.merge_candidates(trend_top10.MEETUP_GROUPS, words)
    items = trend_top10.rank(candidates, fetch)
    print('TOP10 candidates: ' + str(len(candidates)) + ' (google ' + str(len(words)) + '), ranked: ' + str(len(items)))
    for item in items:
        print('  ' + str(item['rank']) + '. ' + item['keyword'] + ' ' + str(item['ratio']) + ' ' + item['source'])
    return items


def update_top10(base, headers, client_id, client_secret, dry_run, now):
    """어떤 실패도 밖으로 내보내지 않는다. 장소 저장이 같은 실행에서 이어져야 한다."""
    try:
        ranking = top10(client_id, client_secret)
        if dry_run:
            print('Dry run: nothing was written.')
        elif len(ranking) >= 3:
            # 새 문서에만 쓴다. 옛 '선정 키워드 비교'(naver_trends)는 그대로 둔다.
            source = SOURCE_TRENDS
            if any(item['source'] == 'google' for item in ranking):
                source += ' + Google Trends RSS (주제 필터)'
            write_doc(base, 'app_config/trend_top10',
                      {'source': source,
                       'scope': '19~49세 모바일, 최근 7일 상대 검색량',
                       'items': ranking, 'updatedAt': now}, headers)
    except Exception as error:  # 순위는 부가 기능이라 여기서 멈춘다.
        print('TOP10 skipped: ' + type(error).__name__ + ' ' + str(getattr(error, 'code', '')))


def write_doc(base_url, path, data, headers):
    fields = {key: firestore_value(value) for key, value in data.items()}
    request_json(base_url + '/' + path, headers, {'fields': fields}, method='PATCH')


KEY_PAIRS = [
    ('naverApihubClientId', 'naverApihubClientSecret'),
    ('naverClientId', 'naverClientSecret'),
    ('naverMapClientId', 'naverMapClientSecret'),
]


def keys_from_firestore(base_url, headers):
    """서버(functions/app.js)가 쓰는 것과 같은 Firestore config/api_keys 에서 키를 읽는다.
    값은 메모리에만 두고 출력·로그에 남기지 않는다."""
    try:
        doc = request_json(base_url + '/config/api_keys', headers)
    except Exception:
        return '', ''
    fields = doc.get('fields', {})
    for id_name, secret_name in KEY_PAIRS:
        key_id = fields.get(id_name, {}).get('stringValue', '').strip()
        key_secret = fields.get(secret_name, {}).get('stringValue', '').strip()
        if key_id and key_secret:
            return key_id, key_secret
    return '', ''


def main():
    account_json = os.environ.get('FIREBASE_SERVICE_ACCOUNT_JSON', '')
    client_id = os.environ.get('NAVER_API_HUB_CLIENT_ID') or os.environ.get('NAVER_MAP_CLIENT_ID', '')
    client_secret = os.environ.get('NAVER_API_HUB_CLIENT_SECRET') or os.environ.get('NAVER_MAP_CLIENT_SECRET', '')
    if not account_json:
        raise SystemExit('FIREBASE_SERVICE_ACCOUNT_JSON is missing; no data was written.')
    account = json.loads(account_json)
    credentials = service_account.Credentials.from_service_account_info(account, scopes=[SCOPE])
    base = 'https://firestore.googleapis.com/v1/projects/' + account['project_id'] + '/databases/(default)/documents'
    headers = firestore_headers(credentials)
    if not client_id or not client_secret:
        client_id, client_secret = keys_from_firestore(base, headers)
    if not client_id or not client_secret:
        raise SystemExit('Naver API keys are missing (GitHub secrets and Firestore config/api_keys); no data was written.')
    dry_run = os.environ.get('OOMU_DRY_RUN') == '1'
    now = dt.datetime.now(dt.timezone.utc).isoformat()
    update_top10(base, headers, client_id, client_secret, dry_run, now)
    if dry_run:
        return
    regions = user_regions(base, headers)
    if not regions:
        raise SystemExit('No registered member regions found; no data was written.')
    completed = 0
    for region in regions:
        places = local_places(region, client_id, client_secret)
        if not places:
            continue
        write_doc(base, 'naver_region_places/' + region_key(region),
                  {'region': region, 'source': SOURCE_PLACES, 'places': places, 'updatedAt': now}, headers)
        completed += 1
    if not completed:
        raise SystemExit('Naver returned no verified places; existing data was kept.')
    print('Places written for ' + str(completed) + ' of ' + str(len(regions)) + ' regions')
    try:
        trends = data_lab(client_id, client_secret)
    except urllib.error.HTTPError as error:
        # 검색 트렌드는 별도 API HUB 상품이라 권한이 없을 수 있다. 장소 데이터는 이미 저장했으므로 실패로 만들지 않는다.
        print('DataLab trends skipped: HTTP ' + str(error.code))
        trends = []
    if trends:
        write_doc(base, 'app_config/naver_trends',
                  {'source': SOURCE_TRENDS, 'scope': '선정 키워드의 19~49세 모바일 상대 관심도',
                   'items': trends, 'updatedAt': now}, headers)
    print('Updated verified Naver places for ' + str(completed) + ' regions; DataLab groups: ' + str(len(trends)))


if __name__ == '__main__':
    main()
