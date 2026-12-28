"""발견 탭 '2040 요즘 관심사' TOP 10 (#195).

후보 = 구글 '급상승 검색어' 공개 피드(RSS) + 모임 낱말. 겹치는 말은 합치고,
네이버 검색어트렌드의 19~49세 검색량으로 다시 순위를 매긴다.
네이버는 한 번에 5묶음만, 값도 그 요청 안에서의 상대값이라
모든 요청에 같은 기준 낱말을 넣어 서로 비교한다.
"""
import re
import xml.etree.ElementTree as ET

RSS_URL = 'https://trends.google.com/trending/rss?geo=KR'
ANCHOR = {'groupName': '__기준', 'keywords': ['맛집']}
DAYS = 7
TOP = 10

MEETUP_GROUPS = [
    {'groupName': '러닝', 'keywords': ['러닝', '러닝크루']},
    {'groupName': '맛집 탐방', 'keywords': ['맛집 탐방', '맛집 투어']},
    {'groupName': '전시', 'keywords': ['전시회', '미술 전시']},
    {'groupName': '보드게임', 'keywords': ['보드게임', '보드게임 카페']},
    {'groupName': '독서 모임', 'keywords': ['독서 모임', '북클럽']},
    {'groupName': '원데이클래스', 'keywords': ['원데이클래스', '도자기 클래스']},
    {'groupName': '디저트', 'keywords': ['디저트 카페', '베이커리']},
    {'groupName': '등산', 'keywords': ['등산', '등산 코스']},
    {'groupName': '카페 투어', 'keywords': ['카페 투어', '감성 카페']},
    {'groupName': '공연', 'keywords': ['공연', '콘서트']},
]


def parse_rss(xml_bytes):
    root = ET.fromstring(xml_bytes)
    titles = ((item.findtext('title') or '').strip() for item in root.iter('item'))
    return [title for title in titles if title]


def _normalize(word):
    return re.sub(r'[\W_]+', '', word).lower()


def _words(text):
    return frozenset(filter(None, (_normalize(part) for part in text.split())))


def merge_candidates(meetup_groups, google_words):
    merged = [dict(group, source='meetup') for group in meetup_groups]
    # 글자가 겹치는 것만으로는 합치지 않는다('러닝'과 '러닝맨'은 다른 말).
    seen = {_normalize(word) for group in meetup_groups
            for word in [group['groupName']] + group['keywords']}
    trending = []
    for word in google_words:
        word = word.strip()
        key, parts = _normalize(word), _words(word)
        # 급상승어끼리는 낱말이 통째로 들어 있으면 같은 말로 본다('병무청' / '서울 병무청').
        if not key or key in seen or any(parts <= other or other <= parts for other in trending):
            continue
        seen.add(key)
        trending.append(parts)
        merged.append({'groupName': word, 'keywords': [word], 'source': 'google'})
    return merged


def _mean(row):
    # 검색이 없는 날은 응답에서 빠지므로 항상 전체 날짜 수로 나눈다.
    return sum(float(point.get('ratio') or 0) for point in row.get('data') or []) / DAYS


def rank(candidates, fetch, log=print):
    """fetch(묶음 목록) -> 네이버 응답의 results. 실패한 요청의 낱말만 빠진다."""
    scored = []
    for start in range(0, len(candidates), 4):
        chunk = candidates[start:start + 4]
        groups = [ANCHOR] + [{'groupName': c['groupName'], 'keywords': c['keywords']} for c in chunk]
        try:
            means = {row.get('title'): _mean(row) for row in fetch(groups)}
        except (OSError, ValueError) as error:
            log('TOP10 chunk skipped: ' + type(error).__name__ + ' ' + str(getattr(error, 'code', '')))
            continue
        anchor = means.get(ANCHOR['groupName'], 0)
        if anchor <= 0:
            log('TOP10 chunk skipped: no anchor data')
            continue
        for candidate in chunk:
            score = means.get(candidate['groupName'], 0) / anchor
            if score > 0:
                scored.append((score, candidate))
    scored.sort(key=lambda pair: pair[0], reverse=True)
    if not scored:
        return []
    best = scored[0][0]
    return [{'rank': index + 1, 'keyword': candidate['groupName'],
             'ratio': round(score / best * 100, 1), 'source': candidate['source']}
            for index, (score, candidate) in enumerate(scored[:TOP])]
