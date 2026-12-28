import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).parent))
import trend_top10 as t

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

    def test_one_letter_words_do_not_swallow_others(self):
        merged = t.merge_candidates(meetup('러닝'), ['닝', '러닝크루'])
        self.assertEqual([c['groupName'] for c in merged], ['러닝', '닝'])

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


if __name__ == '__main__':
    unittest.main()
