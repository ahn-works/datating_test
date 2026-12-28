import http.client
import importlib.util
import pathlib
import sys
import types
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import trend_top10 as t

for name in ('google', 'google.oauth2', 'google.auth', 'google.auth.transport', 'google.auth.transport.requests'):
    sys.modules.setdefault(name, types.ModuleType(name))
sys.modules['google.oauth2'].service_account = types.SimpleNamespace()
sys.modules['google.auth.transport.requests'].Request = object
_spec = importlib.util.spec_from_file_location(
    'crawl', pathlib.Path(__file__).parent / 'crawl_naver_regional_places.py')
crawl = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(crawl)

RSS = '''<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"><channel>
<item><title>병무청</title></item>
<item><title> 보드 게임 </title></item>
<item><title>병무청</title></item>
<item><title></title></item>
</channel></rss>'''.encode('utf-8')


def meetup(*names):
    return [{'groupName': n, 'keywords': [n]} for n in names]


def fake_fetch(volumes, calls=None):
    """DataLab 흉내: 요청 안 최댓값을 100 으로 맞춘 하루치 7개."""
    def fetch(groups):
        if calls is not None:
            calls.append([g['groupName'] for g in groups])
        top = max(volumes.get(g['keywords'][0], 0) for g in groups) or 1
        return [{'title': g['groupName'],
                 'data': [{'ratio': volumes.get(g['keywords'][0], 0) * 100 / top}] * 7
                 if volumes.get(g['keywords'][0], 0) else []}
                for g in groups]
    return fetch


class TrendTop10Test(unittest.TestCase):
    def test_reads_titles_from_feed(self):
        self.assertEqual(t.parse_rss(RSS), ['병무청', '보드 게임', '병무청'])

    def test_merges_duplicates(self):
        groups = [{'groupName': '전시', 'keywords': ['전시회', '미술 전시']},
                  {'groupName': '보드게임', 'keywords': ['보드게임']}]
        merged = t.merge_candidates(groups, ['병무청', '보드 게임', '전시회', '병무청', '서울 병무청', ' '])
        self.assertEqual([(c['groupName'], c['source']) for c in merged],
                         [('전시', 'meetup'), ('보드게임', 'meetup'), ('병무청', 'google')])

    def test_words_that_only_share_letters_are_kept(self):
        words = ['러닝맨', '머신러닝', '공연장 화재', '등산객 실종', '콘서트홀 붕괴', '공연 화재']
        groups = [{'groupName': '러닝', 'keywords': ['러닝']}, {'groupName': '공연', 'keywords': ['공연', '콘서트']},
                  {'groupName': '등산', 'keywords': ['등산']}]
        merged = t.merge_candidates(groups, words)
        self.assertEqual([c['groupName'] for c in merged if c['source'] == 'google'], words)

    def test_only_on_topic_google_words_are_used(self):
        words = ['한국장학재단', '이선균', '권영선', '공연장 화재', '보드게임 신작', '아이유 콘서트',
                 '삼성 갤럭시', '신생아', '영화 개봉', '디저트 맛집 추천', '청년 지원금 신청']
        self.assertEqual(t.on_topic(words),
                         ['한국장학재단', '보드게임 신작', '아이유 콘서트', '영화 개봉',
                          '디저트 맛집 추천', '청년 지원금 신청'])

    def test_incident_words_are_dropped_even_when_on_topic(self):
        self.assertEqual(t.on_topic(['콘서트장 사고', '영화배우 사망', '전시 논란', '전시 개막']), ['전시 개막'])

    def test_loose_matches_and_news_are_dropped(self):
        words = ['카페인', '카페24', '여행자 보험', '지원금 사기', '청년 실업률', '대통령 청년 간담회',
                 '개봉박두', '영화배우 결혼', '영화배우 김수현', '마라톤 우승 김OO']
        self.assertEqual(t.on_topic(words), [])

    def test_real_topics_still_pass(self):
        words = ['콘서트 재판매', '장학금 신청', '청년 지원금', '디저트 카페 추천', '영화 개봉일', '서울 여행 코스', '카페 투어']
        self.assertEqual(t.on_topic(words), words)

    def test_meetup_topics_cover_the_app(self):
        names = [g['groupName'] for g in t.MEETUP_GROUPS]
        for needed in ('보드게임', '콘서트', '영화', '디저트', '장학금'):
            self.assertIn(needed, names)
        self.assertGreaterEqual(len(names), 10)
        self.assertTrue(all(1 <= len(g['keywords']) <= 5 for g in t.MEETUP_GROUPS))

    def test_ranks_across_requests_with_the_anchor_and_keeps_ten(self):
        names = ['w%02d' % i for i in range(13)]
        volumes = {n: i + 1 for i, n in enumerate(names)}
        volumes['맛집'] = 500
        calls = []
        items = t.rank(t.merge_candidates(meetup(*names), []), fake_fetch(volumes, calls))
        self.assertEqual([i['keyword'] for i in items], names[::-1][:10])
        self.assertEqual([i['rank'] for i in items], list(range(1, 11)))
        self.assertEqual(items[0]['ratio'], 100.0)
        self.assertAlmostEqual(items[1]['ratio'], 92.3, places=1)
        self.assertTrue(all(len(c) <= 5 and c[0] == t.ANCHOR['groupName'] for c in calls))

    def test_words_without_searches_are_left_out(self):
        items = t.rank(t.merge_candidates(meetup('a1', 'b2'), []), fake_fetch({'맛집': 9, 'a1': 3}))
        self.assertEqual([i['keyword'] for i in items], ['a1'])

    def test_a_failed_request_only_drops_its_own_words(self):
        good = fake_fetch({'맛집': 9, 'w0': 1, 'w5': 2})

        def fetch(groups):
            if any(g['groupName'] == 'w0' for g in groups):
                raise ValueError('bad request')
            return good(groups)

        logs = []
        items = t.rank(t.merge_candidates(meetup(*['w%d' % i for i in range(6)]), []), fetch, logs.append)
        self.assertEqual([i['keyword'] for i in items], ['w5'])
        self.assertTrue(logs)

class UpdateTop10Test(unittest.TestCase):
    """순위 단계가 어떻게 실패해도 장소·옛 트렌드 저장까지 멈추면 안 된다."""

    def setUp(self):
        self.written = []
        self.ratio = 50
        self.feed_error = None
        self.write_error = None
        crawl.feed_words = self.feed
        crawl.request_json = lambda url, headers, body=None, method=None: {'results': [
            {'title': g['groupName'], 'data': [{'ratio': self.ratio}]} for g in body['keywordGroups']]}
        crawl.write_doc = self.write

    def feed(self):
        if self.feed_error:
            raise self.feed_error
        return ['병무청']

    def write(self, base, path, data, headers):
        if self.write_error:
            raise self.write_error
        self.written.append(path)

    def run_update(self, dry_run=False):
        crawl.update_top10('base', {}, 'id', 'secret', dry_run, 'now')

    def test_writes_the_new_document(self):
        self.run_update()
        self.assertEqual(self.written, ['app_config/trend_top10'])

    def test_source_names_google_only_when_a_google_word_is_used(self):
        self.saved = []
        crawl.write_doc = lambda base, path, data, headers: self.saved.append(data)
        self.run_update()
        self.assertNotIn('Google', self.saved[0]['source'])
        crawl.feed_words = lambda: ['보드게임 신작']
        crawl.request_json = lambda url, headers, body=None, method=None: {'results': [
            {'title': g['groupName'],
             'data': [{'ratio': 90 if g['groupName'] == '보드게임 신작' else 50}]}
            for g in body['keywordGroups']]}
        self.run_update()
        self.assertIn('Google', self.saved[1]['source'])

    def test_dry_run_writes_nothing(self):
        self.run_update(dry_run=True)
        self.assertEqual(self.written, [])

    def test_without_the_google_feed_nothing_is_written(self):
        self.feed_error = OSError('503')
        self.run_update()
        self.assertEqual(self.written, [])

    def test_no_failure_escapes(self):
        for feed_error, write_error, ratio in (
                (http.client.IncompleteRead(b''), None, 50),
                (None, OSError('403'), 50),
                (None, None, None),
                (None, None, 'x')):
            self.feed_error, self.write_error, self.ratio = feed_error, write_error, ratio
            self.run_update()


if __name__ == '__main__':
    unittest.main()
