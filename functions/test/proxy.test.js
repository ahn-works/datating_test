/**
 * OOMU Server Proxy & Key Isolation Automated Test Suite
 * Tests proxy validation, rate limiting, R2 file guards, and error states.
 */

const assert = require('assert');
const http = require('http');
const app = require('../app');

let server;
let baseUrl;

async function request(path, options = {}) {
  const url = `${baseUrl}${path}`;
  const response = await fetch(url, {
    method: options.method || 'GET',
    headers: {
      'Content-Type': 'application/json',
      ...(options.headers || {})
    },
    body: options.body ? JSON.stringify(options.body) : undefined
  });

  const status = response.status;
  let body;
  try {
    body = await response.json();
  } catch (_) {
    body = null;
  }
  return { status, body };
}

async function runTests() {
  console.log('--- Starting OOMU Server Proxy Test Suite ---');
  let passed = 0;
  let failed = 0;

  function test(name, fn) {
    return Promise.resolve()
      .then(fn)
      .then(() => {
        console.log(`[PASS] ${name}`);
        passed++;
      })
      .catch(err => {
        console.error(`[FAIL] ${name}:`, err.message);
        failed++;
      });
  }

  // 1. Health Check
  await test('GET /health returns 200 and status ok', async () => {
    const res = await request('/health');
    assert.strictEqual(res.status, 200);
    assert.strictEqual(res.body.status, 'ok');
    assert.strictEqual(res.body.service, 'oomu-server-proxy');
  });

  await test('Naver place search requires a signed-in account', async () => {
    const res = await request('/api/naver/places?q=%EC%B9%B4%ED%8E%98');
    assert.strictEqual(res.status, 401);
  });

  await test('Naver geocoding requires a signed-in account', async () => {
    const res = await request('/api/naver/geocode?address=%EC%8B%A0%EA%B8%B8%EB%8F%99');
    assert.strictEqual(res.status, 401);
  });

  await test('contact matching requires a signed-in account', async () => {
    const res = await request('/api/contacts/resolve-for-block', {
      method: 'POST', body: { phone: '01000000000' }
    });
    assert.strictEqual(res.status, 401);
  });

  // 2. Solapi SMS: Invalid Phone Number
  await test('POST /api/sms/send rejects invalid phone number format', async () => {
    const res = await request('/api/sms/send', {
      method: 'POST',
      body: { phone: '02-123-4567' }
    });
    assert.strictEqual(res.status, 400);
    assert.strictEqual(res.body.success, false);
    assert.ok(res.body.message.includes('010으로 시작하는'));
  });

  // 3. Solapi SMS: Server Credentials Missing
  await test('POST /api/sms/send returns 503 when server keys not set', async () => {
    delete process.env.SOLAPI_API_KEY;
    delete process.env.SOLAPI_API_SECRET;
    const res = await request('/api/sms/send', {
      method: 'POST',
      body: { phone: ['010', '0000', '0000'].join('-') }
    });
    assert.strictEqual(res.status, 503);
    assert.strictEqual(res.body.code, 'SMS_CREDENTIALS_MISSING');
  });

  // 4. Solapi SMS Verify: Missing Params
  await test('POST /api/sms/verify rejects empty phone or code', async () => {
    const res = await request('/api/sms/verify', {
      method: 'POST',
      body: { phone: '', code: '' }
    });
    assert.strictEqual(res.status, 400);
    assert.strictEqual(res.body.success, false);
  });

  // 5. Cloudflare R2: Missing Auth Header
  await test('POST /api/r2/sign-upload rejects unauthenticated request (no bearer)', async () => {
    const res = await request('/api/r2/sign-upload', {
      method: 'POST',
      body: { fileName: 'test.png', category: 'profiles' }
    });
    assert.strictEqual(res.status, 401);
    assert.strictEqual(res.body.success, false);
    assert.ok(res.body.message.includes('로그인이 필요합니다'));
  });

  // 6. Cloudflare R2: Invalid Auth Token
  await test('POST /api/r2/sign-upload rejects invalid auth token', async () => {
    const res = await request('/api/r2/sign-upload', {
      method: 'POST',
      headers: { Authorization: 'Bearer invalid_mock_token' },
      body: { fileName: 'test.png', category: 'profiles' }
    });
    assert.strictEqual(res.status, 401);
    assert.strictEqual(res.body.success, false);
    assert.ok(res.body.message.includes('유효하지 않은 인증 토큰'));
  });

  // 7. Naver OAuth: Missing Code or State
  await test('POST /api/auth/naver rejects missing code or state', async () => {
    const res = await request('/api/auth/naver', {
      method: 'POST',
      body: { code: '' }
    });
    assert.strictEqual(res.status, 400);
    assert.strictEqual(res.body.success, false);
  });

  // 8. Naver OAuth: Missing Server Secret
  await test('POST /api/auth/naver returns 503 when server secret not set', async () => {
    delete process.env.NAVER_CLIENT_SECRET;
    const res = await request('/api/auth/naver', {
      method: 'POST',
      body: { code: 'test_code', state: 'test_state' }
    });
    assert.strictEqual(res.status, 503);
    assert.strictEqual(res.body.code, 'NAVER_SECRET_MISSING');
  });

  // 8-2. Naver 앱 로그인 기기 묶기(#175)
  // RFC 7636 부록 B 의 예: 앱(Dart)도 같은 값으로 시험해서 두 쪽의 계산이 같음을 맞춘다.
  const NAVER_VERIFIER = 'dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk';
  const NAVER_CHALLENGE = 'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM';
  const NAVER_APP_STATE = `naverapp_0123456789abcdef.${NAVER_CHALLENGE}`;

  await test('naver app binding: verifier 의 해시가 state 의 challenge 와 같을 때만 통과', async () => {
    assert.deepStrictEqual(app.checkNaverAppBinding(NAVER_APP_STATE, NAVER_VERIFIER), { ok: true, bound: true });
    assert.deepStrictEqual(app.checkNaverAppBinding(NAVER_APP_STATE, 'x'.repeat(43)), { ok: false, reason: 'mismatch' });
    assert.deepStrictEqual(app.checkNaverAppBinding(NAVER_APP_STATE, ''), { ok: false, reason: 'no_verifier' });
    assert.deepStrictEqual(app.checkNaverAppBinding(NAVER_APP_STATE, 'short'), { ok: false, reason: 'no_verifier' });
    assert.deepStrictEqual(app.checkNaverAppBinding(NAVER_APP_STATE, undefined), { ok: false, reason: 'no_verifier' });
    // 비밀값이 한 글자만 달라도 통과하지 않는다
    const off = NAVER_VERIFIER.slice(0, -1) + (NAVER_VERIFIER.endsWith('k') ? 'j' : 'k');
    assert.strictEqual(app.checkNaverAppBinding(NAVER_APP_STATE, off).ok, false);
  });

  await test('naver app binding: 웹 로그인과 옛 앱 state 는 그대로 받고, 모양이 틀린 앱 state 는 거절', async () => {
    assert.deepStrictEqual(app.checkNaverAppBinding('naver_0123456789abcdef', ''), { ok: true, bound: false });
    assert.deepStrictEqual(app.checkNaverAppBinding('naverapp_0123456789abcdef', ''), { ok: true, bound: false });
    for (const bad of ['naverapp_', 'naverapp_a b', 'naverapp_0123456789abcdef.short', `naverapp_0123456789abcdef.${NAVER_CHALLENGE}x`, 'naverapp_0123456789abcdef..' + NAVER_CHALLENGE]) {
      assert.strictEqual(app.checkNaverAppBinding(bad, NAVER_VERIFIER).ok, false, bad);
    }
  });

  await test('naver app binding: state 칸을 (state, verifier) 로 나눈다', async () => {
    assert.deepStrictEqual(app.splitNaverExchangeState(`${NAVER_APP_STATE}~${NAVER_VERIFIER}`),
      { state: NAVER_APP_STATE, verifier: NAVER_VERIFIER });
    assert.deepStrictEqual(app.splitNaverExchangeState('naver_abc'), { state: 'naver_abc', verifier: '' });
    assert.deepStrictEqual(app.splitNaverExchangeState(undefined), { state: '', verifier: '' });
    assert.deepStrictEqual(app.splitNaverExchangeState(123), { state: '', verifier: '' });
  });

  await test('POST /api/auth/naver 앱 state 에 verifier 가 없거나 틀리면 400 NAVER_BINDING_FAILED (시크릿 확인보다 먼저)', async () => {
    delete process.env.NAVER_CLIENT_SECRET; // 시크릿이 없으면 503 이 나오므로, 400 이면 묶기 확인이 먼저 돌았다는 뜻
    for (const state of [NAVER_APP_STATE, `${NAVER_APP_STATE}~${'x'.repeat(43)}`, `${NAVER_APP_STATE}~`, 'naverapp_bad!']) {
      const res = await request('/api/auth/naver', { method: 'POST', body: { code: 'test_code', state } });
      assert.strictEqual(res.status, 400, state);
      assert.strictEqual(res.body.code, 'NAVER_BINDING_FAILED', state);
      assert.strictEqual(res.body.success, false);
    }
  });

  await test('POST /api/auth/naver 앱 state 와 맞는 verifier 를 보내면 묶기를 통과해 다음 단계(시크릿 확인)로 간다', async () => {
    delete process.env.NAVER_CLIENT_SECRET;
    const res = await request('/api/auth/naver', {
      method: 'POST',
      body: { code: 'test_code', state: `${NAVER_APP_STATE}~${NAVER_VERIFIER}` }
    });
    assert.strictEqual(res.status, 503);
    assert.strictEqual(res.body.code, 'NAVER_SECRET_MISSING');
  });

  await test('POST /api/auth/naver 웹 로그인 state 는 묶기 확인 없이 지나간다', async () => {
    delete process.env.NAVER_CLIENT_SECRET;
    for (const state of ['naver_0123456789abcdef', 'naverapp_0123456789abcdef']) {
      const res = await request('/api/auth/naver', { method: 'POST', body: { code: 'test_code', state } });
      assert.strictEqual(res.status, 503, state);
      assert.strictEqual(res.body.code, 'NAVER_SECRET_MISSING', state);
    }
  });

  // 9. Kakao OAuth: Missing Code
  await test('POST /api/auth/kakao never signs in from a bare kakaoId (#23)', async () => {
    const res = await request('/api/auth/kakao', {
      method: 'POST',
      body: { kakaoId: 'someone_else', nickname: '이웃' }
    });
    assert.strictEqual(res.status, 400);
    assert.strictEqual(res.body.customToken, undefined);
  });

  await test('POST /api/auth/kakao rejects missing code', async () => {
    const res = await request('/api/auth/kakao', {
      method: 'POST',
      body: {}
    });
    assert.strictEqual(res.status, 400);
    assert.strictEqual(res.body.success, false);
  });

  await test('카카오가 코드를 거절하면 카카오 오류 번호만 돌려준다(키는 돌려주지 않는다)', async () => {
    const realFetch = global.fetch;
    process.env.KAKAO_REST_API_KEY = 'test-rest-key';
    global.fetch = async (url, opts) => String(url).startsWith('https://kauth.kakao.com/')
      ? { ok: false, status: 401, json: async () => ({ error: 'invalid_client', error_code: 'KOE010' }) }
      : realFetch(url, opts);
    try {
      const res = await request('/api/auth/kakao', { method: 'POST', body: { code: 'fake' } });
      assert.strictEqual(res.status, 400);
      assert.strictEqual(res.body.kakaoError, 'KOE010');
      assert.strictEqual(JSON.stringify(res.body).includes('test-rest-key'), false);
    } finally {
      global.fetch = realFetch;
      delete process.env.KAKAO_REST_API_KEY;
    }
  });

  // 이슈 #17: 장소 검색은 NAVER API HUB 로 묻고, 키 후보를 순서대로 시도한다.
  await test('place search: API HUB 주소·헤더로 묻고, 앞 키가 거절돼도 다음 키로 성공한다', async () => {
    const seen = [];
    const fakeFetch = async (url, opts) => {
      seen.push({ url: String(url), id: opts.headers['X-NCP-APIGW-API-KEY-ID'] });
      if (opts.headers['X-NCP-APIGW-API-KEY-ID'] === 'bad') {
        return { ok: false, status: 401, json: async () => ({ error: { errorCode: '210', message: 'Permission Denied' } }) };
      }
      return { ok: true, status: 200, json: async () => ({ items: [{ title: '<b>스타벅스</b>', mapx: '1270692000', mapy: '375404000' }] }) };
    };
    const r = await app.searchNaverLocal('스타벅스', [
      { source: 'a', id: 'bad', secret: 's1' }, { source: 'b', id: 'good', secret: 's2' },
    ], fakeFetch);
    assert.ok(r.data && r.data.items.length === 1);
    assert.strictEqual(seen.length, 2);
    assert.ok(seen[0].url.startsWith('https://naverapihub.apigw.ntruss.com/search/v1/local?query='));
    assert.strictEqual(r.attempts.length, 1);
    assert.deepStrictEqual([r.attempts[0].source, r.attempts[0].status, r.attempts[0].code], ['a', 401, '210']);
    assert.ok(!JSON.stringify(r.attempts).includes('s1'), '키 값이 결과에 섞이면 안 된다');
  });

  await test('place search: 모든 키가 거절되면 원인 목록만 돌려주고(키 값 없음) 데이터는 null', async () => {
    const fakeFetch = async () => ({ ok: false, status: 401, json: async () => ({ errorCode: '024', errorMessage: 'x' }) });
    const r = await app.searchNaverLocal('카페', [{ source: 'a', id: 'i', secret: 'topsecret' }], fakeFetch);
    assert.strictEqual(r.data, null);
    assert.strictEqual(r.attempts[0].code, '024');
    assert.ok(!JSON.stringify(r).includes('topsecret'));
  });

  await test('place search: 좌표는 소수 도(度)와 x10^7 정수 둘 다 받는다', async () => {
    assert.ok(Math.abs(app.coordinate('37.5404', 30, 45) - 37.5404) < 1e-9);
    assert.ok(Math.abs(app.coordinate('375404000', 30, 45) - 37.5404) < 1e-9);
    assert.ok(Math.abs(app.coordinate('1270692000', 120, 135) - 127.0692) < 1e-9);
    assert.strictEqual(app.coordinate('abc', 30, 45), null);
  });

  // ── data.go.kr 프록시 ──
  await test('data.go.kr: 로그인 토큰이 없으면 401 (키를 아무나 못 쓰게)', async () => {
    const r = await request('/api/gov/B553457/cultureinfo/area2?keyword=test');
    assert.strictEqual(r.status, 401);
  });

  await test('data.go.kr: 주소에 serviceKey 를 붙이고 _type=json 을 기본으로 넣는다', async () => {
    const url = app.buildDataGoKrUrl('B553457/cultureinfo/area2', { keyword: '연남동', numOfRows: '20' }, 'abc%2Fdef%3D%3D');
    assert.ok(url.startsWith('https://apis.data.go.kr/B553457/cultureinfo/area2?serviceKey=abc%2Fdef%3D%3D&'));
    assert.ok(url.includes('_type=json'));
    assert.ok(url.includes('numOfRows=20'));
    assert.ok(url.includes('keyword=' + encodeURIComponent('연남동')));
  });

  await test('data.go.kr: Encoding 키는 그대로, Decoding 키는 한 번만 인코딩(이중 인코딩 방지)', async () => {
    assert.strictEqual(app.dataGoKrKeyParam('ab%2Fc%3D%3D'), 'ab%2Fc%3D%3D');
    assert.strictEqual(app.dataGoKrKeyParam('ab/c=='), 'ab%2Fc%3D%3D');
  });

  await test('data.go.kr: 클라이언트가 보낸 serviceKey·이상한 파라미터는 버린다', async () => {
    const url = app.buildDataGoKrUrl('B553457/cultureinfo/area2', { ServiceKey: 'evil', 'a b': 'x', _type: 'xml' }, 'k');
    assert.ok(!url.includes('evil'));
    assert.ok(!url.includes('a+b') && !url.includes('a%20b'));
    assert.ok(url.includes('_type=xml') && !url.includes('_type=json'), '사용자가 고른 형식은 유지');
  });

  await test('data.go.kr: 다른 호스트·상위 경로로 새는 경로는 거절(null)', async () => {
    for (const bad of ['../etc/passwd', 'B553457/../x', 'evil.com/x', 'B553457', '//x/y', 'B553457/culture info']) {
      assert.strictEqual(app.buildDataGoKrUrl(bad, {}, 'k'), null, bad);
    }
  });

  // ── 공유누리(eshare.go.kr) #165 ──
  await test('eshare: 로그인 토큰이 없으면 목록을 주지 않는다(401)', async () => {
    const r = await request('/api/eshare/near/meeting?lat=34.77&lng=127.64');
    assert.strictEqual(r.status, 401);
  });

  await test('eshare: 키는 주소 경로에 한 번만 인코딩해 붙이고 JSON 본문 POST 로 부른다', async () => {
    const seen = [];
    const fakeFetch = async (url, opts) => {
      seen.push({ url: String(url), opts });
      return { ok: true, status: 200, text: async () => '{"resultCode":"200","data":[]}' };
    };
    await app.fetchEshare('rsrc/list/010100', { pageNo: 1 }, 'ab/c==', fakeFetch);
    assert.strictEqual(seen[0].url, 'https://www.eshare.go.kr/eshare-openapi/rsrc/list/010100/ab%2Fc%3D%3D');
    assert.strictEqual(seen[0].opts.method, 'POST');
    assert.deepStrictEqual(JSON.parse(seen[0].opts.body), { pageNo: 1 });
  });

  await test('eshare: 실패해도 키·주소가 결과에 섞이지 않는다', async () => {
    const denied = await app.fetchEshare('rsrc/list/010100', {}, 'topSecret', async () => (
      { ok: false, status: 401, text: async () => 'bad key topSecret' }));
    assert.strictEqual(denied.ok, false);
    assert.strictEqual(denied.status, 401);
    const broken = await app.fetchEshare('rsrc/list/010100', {}, 'topSecret', async (url) => {
      throw new Error('connect failed ' + url);
    });
    assert.strictEqual(broken.status, 0);
    assert.ok(!JSON.stringify([denied, broken]).includes('topSecret'));
  });

  await test('eshare: 장소 정보를 앱 형식으로 바꾼다(위도 이름 lat·latl, 좌표 뒤바뀜, 빈 값)', async () => {
    const a = app.normalizeEshareSpace({ rsrcNo: 'BA1', rsrcNm: ' 회의실 ', addr: '서울 마포구', daddr: '2층', lot: '126.92', lat: '37.55', instUrlAddr: 'https://ex.go.kr/a', imgFileUrlAddr: '' });
    assert.deepStrictEqual(a, { id: 'BA1', name: '회의실', address: '서울 마포구 2층', lat: 37.55, lng: 126.92, reserveUrl: 'https://ex.go.kr/a', imageUrl: '' });
    const swapped = app.normalizeEshareSpace({ rsrcNo: 'BA2', rsrcNm: 'x', lot: 37.55, latl: 126.92 });
    assert.deepStrictEqual([swapped.lat, swapped.lng], [37.55, 126.92]);
    const none = app.normalizeEshareSpace({ rsrcNo: 'BA3', rsrcNm: 'x', lot: null, lat: '0', instUrlAddr: 'javascript:alert(1)' });
    assert.deepStrictEqual([none.lat, none.lng, none.reserveUrl], [null, null, '']);
    assert.strictEqual(app.normalizeEshareSpace({ rsrcNo: 'BA4' }), null, '이름이 없으면 버린다');
  });

  await test('eshare: 전국 목록을 끝 쪽까지 받고, 한 쪽이라도 실패하면 반쪽 목록을 쓰지 않는다', async () => {
    const page = (n) => ({ ok: true, status: 200, text: async () => JSON.stringify({ data: Array.from({ length: n }, (_, i) => ({ rsrcNo: `A${i}`, rsrcNm: 'x', lat: 37.5, lot: 127 })) }) });
    const asked = [];
    const full = await app.scanEshare('010100', 2, 'k', async (_, o) => {
      const { pageNo } = JSON.parse(o.body); asked.push(pageNo); return page(pageNo <= 2 ? 1000 : 5);
    });
    assert.deepStrictEqual(asked, [1, 2, 3, 4]);
    assert.strictEqual(full.spaces.length, 2010);
    const half = await app.scanEshare('010100', 2, 'k', async (_, o) => (
      JSON.parse(o.body).pageNo === 2 ? { ok: false, status: 500, text: async () => '' } : page(1000)));
    assert.strictEqual(half.spaces, null);
    assert.strictEqual(half.status, 500);
  });

  await test('eshare: 가까운 순으로 정렬하고 반경 밖은 뺀다', async () => {
    const at = (id, lat, lng) => ({ id, name: id, lat, lng });
    const r = app.nearestEshare([at('far', 34.95, 127.52), at('b', 34.79, 127.65), at('a', 34.776, 127.646)], 34.775, 127.645, 10, 20);
    assert.deepStrictEqual(r.map((s) => s.id), ['a', 'b']);
    assert.ok(r[0].distance > 100 && r[0].distance < 200, String(r[0].distance));
    assert.strictEqual(app.nearestEshare([at('a', 34.776, 127.646), at('b', 34.79, 127.65)], 34.775, 127.645, 10, 1).length, 1);
  });

  await test('eshare: 문화·숙박은 상세 분류로 거르고, 아는 분류는 다시 묻지 않는다', async () => {
    const asked = [];
    const fakeFetch = async (_, o) => {
      asked.push(JSON.parse(o.body).rsrcNoList);
      return { ok: true, status: 200, text: async () => JSON.stringify({ data: [{ rsrcNo: 'hall', rsrcClsCd: '010401' }, { rsrcNo: 'desk', rsrcClsCd: '019900' }, { rsrcNo: 'stay', rsrcClsCd: '010601' }] }) };
    };
    const spaces = ['hall', 'desk', 'stay', 'gone'].map((id) => ({ id }));
    const kept = await app.keepEshareClasses(spaces, /^010[46]/, 'k', fakeFetch);
    assert.deepStrictEqual(kept.map((s) => s.id), ['hall', 'stay']);
    await app.keepEshareClasses(spaces, /^010[46]/, 'k', fakeFetch);
    assert.strictEqual(asked.length, 1);
    const failed = await app.keepEshareClasses([{ id: 'new' }], /^010[46]/, 'k', async () => ({ ok: false, status: 500, text: async () => '' }));
    assert.strictEqual(failed, null);
  });

  await test('eshare: 상세 분류는 20곳씩 나눠 묻고, 일부만 실패하면 받은 곳은 보여 준다', async () => {
    const spaces = Array.from({ length: 45 }, (_, i) => ({ id: `split${i}` }));
    const sizes = [];
    const kept = await app.keepEshareClasses(spaces, /^010[46]/, 'k', async (_, o) => {
      const ids = JSON.parse(o.body).rsrcNoList;
      sizes.push(ids.length);
      if (ids.includes('split20')) return { ok: false, status: 500, text: async () => '' };
      return { ok: true, status: 200, text: async () => JSON.stringify({ data: ids.map((id) => ({ rsrcNo: id, rsrcClsCd: '010401' })) }) };
    });
    assert.deepStrictEqual(sizes, [20, 20, 5]);
    assert.strictEqual(kept.length, 25);
    // 실패한 20곳은 '분류 없음'으로 굳히지 않고 다음에 다시 묻는다.
    const again = await app.keepEshareClasses(spaces, /^010[46]/, 'k', async (_, o) => ({
      ok: true, status: 200, text: async () => JSON.stringify({ data: JSON.parse(o.body).rsrcNoList.map((id) => ({ rsrcNo: id, rsrcClsCd: '010601' })) }),
    }));
    assert.strictEqual(again.length, 45);
  });

  await test('eshare: 키 이름의 대소문자·밑줄·띄어쓰기가 달라도 찾고, 다른 키는 집지 않는다', async () => {
    assert.strictEqual(app.eshareKeyFrom({ Durunubi_key: 'x', eshareApiKey: ' k1 ' }), 'k1');
    assert.strictEqual(app.eshareKeyFrom({ 'Eshare_API_key ': 'k2' }), 'k2');
    assert.strictEqual(app.eshareKeyFrom({ Durunubi_key: 'x' }), '');
    assert.strictEqual(app.eshareKeyFrom(null), '');
  });

  await test('eshare: 상태 확인은 키 없이도 열리고 키가 없으면 configured=false', async () => {
    const r = await request('/api/eshare/status');
    assert.strictEqual(r.status, 200);
    assert.strictEqual(r.body.configured, false);
  });

  await test('data.go.kr: 응답 본문에 키가 되돌아와도 가려서 보낸다', async () => {
    const out = app.maskDataGoKrKey('<msg>bad key topSecret%2Fx in url</msg>', 'topSecret%2Fx');
    assert.ok(!out.includes('topSecret'));
    const out2 = app.maskDataGoKrKey('echo topSecret/x', 'topSecret%2Fx');
    assert.ok(!out2.includes('topSecret'), '디코딩된 형태도 가린다');
  });

  // #22: 같은 이메일의 다른 방식 계정(구글 등)이 있어도 네이버 로그인이 500 으로 끝나지 않아야 한다.
  await test('ensureNaverUser: 이메일이 이미 쓰이면 네이버 전용 이메일로 새 계정을 만든다', async () => {
    const created = [];
    const fakeAuth = {
      getUser: async () => { const e = new Error('none'); e.code = 'auth/user-not-found'; throw e; },
      createUser: async (props) => {
        created.push(props);
        if (props.email === 'same@example.com') {
          const e = new Error('exists'); e.code = 'auth/email-already-exists'; throw e;
        }
        return { uid: props.uid };
      }
    };
    const rec = await app.ensureNaverUser(fakeAuth, {
      uid: 'naver_77', email: 'same@example.com', naverId: '77', nickname: '닉'
    });
    assert.strictEqual(rec.uid, 'naver_77');
    assert.strictEqual(created.length, 2);
    assert.strictEqual(created[1].email, 'naver_77@oomu.app');
  });

  await test('ensureNaverUser: 이메일 충돌이 아닌 오류는 그대로 던진다(숨기지 않는다)', async () => {
    const fakeAuth = {
      getUser: async () => { throw new Error('none'); },
      createUser: async () => { const e = new Error('boom'); e.code = 'auth/internal-error'; throw e; }
    };
    await assert.rejects(() => app.ensureNaverUser(fakeAuth, {
      uid: 'naver_1', email: 'a@b.c', naverId: '1', nickname: 'n'
    }), /boom/);
  });

  // #56: 가입 화면의 번호 중복 확인은 계정 정보 없이 true/false 만 돌려준다.
  await test('isPhoneRegistered: private/contact 에 같은 번호가 있으면 true, 다른 문서 id 만 있으면 false', async () => {
    const fakeDb = (docs) => ({
      collectionGroup: (name) => {
        assert.strictEqual(name, 'private');
        return { where: (field, op, value) => {
          assert.deepStrictEqual([field, op, value], ['phone', '==', '01012345678']);
          return { limit: () => ({ get: async () => ({ docs }) }) };
        } };
      }
    });
    assert.strictEqual(await app.isPhoneRegistered(fakeDb([{ id: 'contact' }]), '01012345678'), true);
    assert.strictEqual(await app.isPhoneRegistered(fakeDb([{ id: 'other' }]), '01012345678'), false);
    assert.strictEqual(await app.isPhoneRegistered(fakeDb([]), '01012345678'), false);
  });

  // #123: 번호 한 개는 살아 있는 계정 하나에만 묶인다. 서버가 phone_claims 에 기억한다.
  const phoneFixture = (opts = {}) => {
    const store = new Map();
    const docRef = (path) => ({
      path,
      get: async () => ({ exists: store.has(path), data: () => store.get(path) }),
      set: async (data) => { store.set(path, data); },
      delete: async () => { store.delete(path); }
    });
    const contacts = opts.contacts || []; // [{ uid, phone }]
    const db = {
      collection: (name) => ({ doc: (id) => docRef(`${name}/${id}`) }),
      collectionGroup: (name) => {
        assert.strictEqual(name, 'private');
        return { where: (field, op, value) => ({ limit: () => ({ get: async () => ({
          docs: contacts.filter((c) => c.phone === value).map((c) => ({ id: 'contact', ref: { parent: { parent: { id: c.uid } } } }))
        }) }) }) };
      },
      runTransaction: async (fn) => {
        if (opts.beforeTransaction) opts.beforeTransaction(store); // 사전 확인과 기록 사이에 끼어드는 다른 계정
        return fn({ get: (ref) => ref.get(), set: (ref, data) => ref.set(data) });
      }
    };
    const alive = new Set(opts.alive || []);
    const auth = { getUser: async (uid) => {
      if (alive.has(uid)) return { uid };
      throw Object.assign(new Error('none'), { code: 'auth/user-not-found' });
    } };
    return { store, db, auth };
  };
  const verified = (store, phone, when = Date.now()) => store.set(`phone_verifications/${phone}`, { verified: true, verifiedAt: when });
  const phone = '01012345678';

  await test('phoneClaimId: 번호를 그대로 적지 않고 해시로 만든다(같은 번호는 같은 값)', async () => {
    const id = app.phoneClaimId(phone);
    assert.match(id, /^[0-9a-f]{64}$/);
    assert.ok(!id.includes(phone));
    assert.strictEqual(id, app.phoneClaimId(phone));
    assert.notStrictEqual(id, app.phoneClaimId(phone.slice(0, -1) + '9'));
  });

  await test('claimPhone: 인증을 끝낸 번호는 내 계정에 묶이고, 같은 계정이 다시 해도 성공한다', async () => {
    const f = phoneFixture({ alive: ['me'] });
    verified(f.store, phone);
    assert.deepStrictEqual(await app.claimPhone(f.db, f.auth, phone, 'me'), { ok: true });
    assert.strictEqual(f.store.get(`phone_claims/${app.phoneClaimId(phone)}`).uid, 'me');
    assert.deepStrictEqual(await app.claimPhone(f.db, f.auth, phone, 'me'), { ok: true });
  });

  await test('claimPhone: 한 번의 인증은 한 번만 쓰인다(묶은 뒤 인증 표시가 꺼진다)', async () => {
    const f = phoneFixture({ alive: ['me'] });
    verified(f.store, phone);
    await app.claimPhone(f.db, f.auth, phone, 'me');
    assert.strictEqual(f.store.get(`phone_verifications/${phone}`).verified, false);
  });

  await test('claimPhone: 문자 인증을 안 거친 번호는 묶지 않는다', async () => {
    const f = phoneFixture({ alive: ['me'] });
    const result = await app.claimPhone(f.db, f.auth, phone, 'me');
    assert.deepStrictEqual(result, { ok: false, code: 'PHONE_NOT_VERIFIED' });
    assert.strictEqual(f.store.size, 0);
  });

  await test('claimPhone: 인증한 지 10분이 지났으면 묶지 않는다', async () => {
    const f = phoneFixture({ alive: ['me'] });
    verified(f.store, phone, Date.now() - 11 * 60 * 1000);
    assert.strictEqual((await app.claimPhone(f.db, f.auth, phone, 'me')).code, 'PHONE_NOT_VERIFIED');
  });

  await test('claimPhone: 다른 살아 있는 계정이 이미 묶은 번호는 막는다', async () => {
    const f = phoneFixture({ alive: ['me', 'other'] });
    f.store.set(`phone_claims/${app.phoneClaimId(phone)}`, { uid: 'other' });
    verified(f.store, phone);
    assert.deepStrictEqual(await app.claimPhone(f.db, f.auth, phone, 'me'), { ok: false, code: 'PHONE_ALREADY_REGISTERED' });
    assert.strictEqual(f.store.get(`phone_claims/${app.phoneClaimId(phone)}`).uid, 'other');
  });

  await test('claimPhone: 사전 확인 뒤 기록 직전에 다른 계정이 먼저 묶으면 기록 단계에서 막는다', async () => {
    const claimPath = `phone_claims/${app.phoneClaimId(phone)}`;
    const f = phoneFixture({
      alive: ['me', 'rival'],
      beforeTransaction: (store) => store.set(claimPath, { uid: 'rival' })
    });
    verified(f.store, phone);
    assert.deepStrictEqual(await app.claimPhone(f.db, f.auth, phone, 'me'), { ok: false, code: 'PHONE_ALREADY_REGISTERED' });
    assert.strictEqual(f.store.get(claimPath).uid, 'rival');
    assert.strictEqual(f.store.get(`phone_verifications/${phone}`).verified, true); // 실패했으면 인증은 쓰이지 않았다
  });

  await test('claimPhone: 묶은 계정이 이미 없어졌으면(탈퇴) 번호를 넘겨받는다', async () => {
    const f = phoneFixture({ alive: ['me'] });
    f.store.set(`phone_claims/${app.phoneClaimId(phone)}`, { uid: 'gone' });
    verified(f.store, phone);
    assert.deepStrictEqual(await app.claimPhone(f.db, f.auth, phone, 'me'), { ok: true });
    assert.strictEqual(f.store.get(`phone_claims/${app.phoneClaimId(phone)}`).uid, 'me');
  });

  await test('claimPhone: 옛 가입(등록부 없음)이 연락처에 같은 번호를 갖고 있어도 막는다', async () => {
    const f = phoneFixture({ alive: ['me', 'old'], contacts: [{ uid: 'old', phone }] });
    verified(f.store, phone);
    assert.strictEqual((await app.claimPhone(f.db, f.auth, phone, 'me')).code, 'PHONE_ALREADY_REGISTERED');
    assert.ok(!f.store.has(`phone_claims/${app.phoneClaimId(phone)}`));
  });

  await test('claimPhone: 내 연락처에 있는 번호는 나를 막지 않고, 없어진 계정의 연락처는 무시한다', async () => {
    const f = phoneFixture({ alive: ['me'], contacts: [{ uid: 'me', phone }, { uid: 'gone', phone }] });
    verified(f.store, phone);
    assert.deepStrictEqual(await app.claimPhone(f.db, f.auth, phone, 'me'), { ok: true });
  });

  await test('isPhoneTakenByOther: 발송 전 확인 — 남의 계정이 쓰면 true, 내 것·탈퇴 계정 것은 false', async () => {
    const taken = phoneFixture({ alive: ['other'], contacts: [{ uid: 'other', phone }] });
    assert.strictEqual(await app.isPhoneTakenByOther(taken.db, taken.auth, phone, 'me'), true);
    assert.strictEqual(await app.isPhoneTakenByOther(taken.db, taken.auth, phone, 'other'), false);
    const gone = phoneFixture({ alive: [], contacts: [{ uid: 'other', phone }] });
    assert.strictEqual(await app.isPhoneTakenByOther(gone.db, gone.auth, phone, 'me'), false);
    const claimed = phoneFixture({ alive: ['other'] });
    claimed.store.set(`phone_claims/${app.phoneClaimId(phone)}`, { uid: 'other' });
    assert.strictEqual(await app.isPhoneTakenByOther(claimed.db, claimed.auth, phone, 'me'), true);
  });

  await test('POST /api/phone/claim 은 로그인한 계정만, 번호 형식도 본다', async () => {
    const res = await request('/api/phone/claim', { method: 'POST', body: { phone } });
    assert.strictEqual(res.status, 401);
  });

  // #28: 연락처 일괄 차단. 번호로 가입자를 찾아 내 차단 목록에 넣고, 명수만 돌려준다.
  const num = (n) => phone.slice(0, -1) + String(n); // 같은 형식의 다른 번호
  const contactFixture = (opts = {}) => {
    const store = new Map(opts.store || []);
    const writes = [];
    const docRef = (path) => ({
      path,
      get: async () => ({ exists: store.has(path), data: () => store.get(path) }),
      set: async (data, o) => { writes.push({ path, data }); store.set(path, o?.merge ? { ...(store.get(path) || {}), ...data } : data); }
    });
    const contacts = opts.contacts || []; // [{ uid, phone }]
    const db = {
      collection: (name) => ({ doc: (id) => docRef(`${name}/${id}`) }),
      getAll: async (...refs) => Promise.all(refs.map((r) => r.get())),
      collectionGroup: (name) => {
        assert.strictEqual(name, 'private');
        return { where: (field, op, values) => {
          assert.deepStrictEqual([field, op], ['phone', 'in']);
          assert.ok(values.length <= 30, 'in 조회는 30개까지');
          return { get: async () => ({ docs: contacts.filter((c) => values.includes(c.phone))
            .map((c) => ({ id: 'contact', ref: { parent: { parent: { id: c.uid } } } })) }) };
        } };
      },
      runTransaction: async (fn) => fn({ get: (ref) => ref.get(), set: (ref, data, o) => ref.set(data, o) })
    };
    const alive = new Set(opts.alive || []);
    const auth = { getUser: async (uid) => {
      if (alive.has(uid)) return { uid };
      throw Object.assign(new Error('none'), { code: 'auth/user-not-found' });
    } };
    const fieldValue = { arrayUnion: (...uids) => ({ union: uids }) };
    return { store, writes, db, auth, fieldValue };
  };
  const syncOf = (f, list, now = Date.parse('2026-12-28T00:00:00Z')) =>
    app.syncContactBlocks(f.db, f.auth, 'me', list, now, f.fieldValue);
  const blockedWrite = (f) => f.writes.find((w) => w.path === 'user_states/me');

  await test('normalizeContactPhones: 다양한 표기를 010 형식으로 맞추고 중복·잘못된 번호는 버린다', async () => {
    const dashed = phone.replace(/(\d{3})(\d{4})(\d{4})/, '$1-$2-$3');
    const intl = '+82 ' + phone.slice(1);
    const got = app.normalizeContactPhones([phone, dashed, intl, '02-123-4567', '', null, 12345]);
    assert.deepStrictEqual([...got], [phone]);
  });

  await test('syncContactBlocks: 등록부(해시)에 있는 가입자를 내 차단 목록에 넣고 명수만 돌려준다', async () => {
    const f = contactFixture({ alive: ['friend'], store: [[`phone_claims/${app.phoneClaimId(num(1))}`, { uid: 'friend' }]] });
    const r = await syncOf(f, [num(1), num(2)]);
    assert.deepStrictEqual(r, { ok: true, matched: 1, added: 1 });
    assert.deepStrictEqual(blockedWrite(f).data, { blockedUids: { union: ['friend'] } });
  });

  await test('syncContactBlocks: 옛 가입자(연락처 문서)도 찾는다', async () => {
    const f = contactFixture({ alive: ['old'], contacts: [{ uid: 'old', phone: num(3) }] });
    const r = await syncOf(f, [num(3)]);
    assert.deepStrictEqual(r, { ok: true, matched: 1, added: 1 });
    assert.deepStrictEqual(blockedWrite(f).data, { blockedUids: { union: ['old'] } });
  });

  await test('syncContactBlocks: 내 번호와 탈퇴한 계정은 세지 않고, 이미 차단한 계정은 다시 넣지 않는다', async () => {
    const f = contactFixture({
      alive: ['me', 'kept'],
      contacts: [{ uid: 'me', phone: num(1) }, { uid: 'gone', phone: num(2) }, { uid: 'kept', phone: num(3) }],
      store: [['user_states/me', { blockedUids: ['kept'] }]]
    });
    const r = await syncOf(f, [num(1), num(2), num(3)]);
    assert.deepStrictEqual(r, { ok: true, matched: 1, added: 0 });
    assert.strictEqual(blockedWrite(f), undefined, '새로 넣을 계정이 없으면 쓰지 않는다');
  });

  await test('syncContactBlocks: 번호와 상대 계정 정보를 어디에도 적지 않는다(응답은 명수 둘뿐)', async () => {
    const f = contactFixture({ alive: ['friend'], contacts: [{ uid: 'friend', phone: num(1) }] });
    const r = await syncOf(f, [num(1)]);
    assert.deepStrictEqual(Object.keys(r).sort(), ['added', 'matched', 'ok']);
    const dump = JSON.stringify(f.writes);
    for (const n of [num(1), num(1).slice(1)]) assert.ok(!dump.includes(n), '번호가 저장 내용에 들어갔다');
    assert.ok(f.writes.every((w) => w.path.startsWith('contact_sync_limits/') || w.path === 'user_states/me'));
  });

  await test('syncContactBlocks: 하루 3번까지, 날이 바뀌면 다시, 쓸 번호가 없으면 횟수를 쓰지 않는다', async () => {
    const f = contactFixture({ alive: [] });
    for (let i = 0; i < 3; i++) assert.strictEqual((await syncOf(f, [num(1)])).ok, true);
    assert.deepStrictEqual(await syncOf(f, [num(1)]), { ok: false, code: 'LIMIT' });
    assert.strictEqual((await syncOf(f, [num(1)], Date.parse('2026-12-29T00:00:00Z'))).ok, true);
    const g = contactFixture({ alive: [] });
    for (let i = 0; i < 5; i++) assert.deepStrictEqual(await syncOf(g, ['', '02-123-4567']), { ok: true, matched: 0, added: 0 });
    assert.strictEqual(g.writes.length, 0);
  });

  await test('syncContactBlocks: 하루는 한국 시간 자정에 바뀐다(UTC 자정이 아님, #217)', async () => {
    // 한국 시간 12/28 23:59:59 = UTC 14:59:59. 3번 쓰고, 같은 한국 날짜 안에서는 막힌다.
    const f = contactFixture({ alive: [] });
    const beforeMidnight = Date.parse('2026-12-28T14:59:59Z');
    for (let i = 0; i < 3; i++) assert.strictEqual((await syncOf(f, [num(1)], beforeMidnight)).ok, true);
    assert.deepStrictEqual(await syncOf(f, [num(1)], beforeMidnight), { ok: false, code: 'LIMIT' });
    // 한국 시간 12/29 00:00:00 = UTC 15:00:00 → 새 날이라 다시 쓸 수 있다.
    assert.strictEqual((await syncOf(f, [num(1)], Date.parse('2026-12-28T15:00:00Z'))).ok, true);
    // 반대로 UTC 자정(한국 시간 오전 9시)에는 아직 같은 날이라 초기화되지 않는다.
    const g = contactFixture({ alive: [] });
    const beforeUtcMidnight = Date.parse('2026-12-28T23:59:59Z'); // 한국 12/29 08:59:59
    for (let i = 0; i < 3; i++) assert.strictEqual((await syncOf(g, [num(1)], beforeUtcMidnight)).ok, true);
    assert.deepStrictEqual(await syncOf(g, [num(1)], Date.parse('2026-12-29T00:00:00Z')), { ok: false, code: 'LIMIT' });
  });

  await test('syncContactBlocks: 500개를 넘기면 거절하고 아무것도 쓰지 않는다', async () => {
    const f = contactFixture({ alive: [] });
    assert.deepStrictEqual(await syncOf(f, Array(501).fill(num(1))), { ok: false, code: 'TOO_MANY' });
    assert.deepStrictEqual(await syncOf(f, 'x'), { ok: false, code: 'TOO_MANY' });
    assert.strictEqual(f.writes.length, 0);
    const ok = await syncOf(f, Array(500).fill(num(1)));
    assert.strictEqual(ok.ok, true);
  });

  await test('POST /api/contacts/block-sync 는 로그인한 계정만', async () => {
    const res = await request('/api/contacts/block-sync', { method: 'POST', body: { phones: [phone] } });
    assert.strictEqual(res.status, 401);
  });

  // #55: 이메일 찾기 — 가린 이메일만, 소셜 가입은 가입 방식만.
  await test('maskEmail / describeAccount: 앞 3글자만 남기고, 소셜 가짜 이메일은 숨긴다', async () => {
    assert.strictEqual(app.maskEmail('sample11@example.com'), 'sam*****@example.com');
    assert.strictEqual(app.maskEmail('ab@x.com'), 'a***@x.com');
    assert.strictEqual(app.maskEmail('nope'), '');
    assert.deepStrictEqual(app.describeAccount('u1', 'hello@x.com'), { provider: 'email', email: 'hel***@x.com' });
    assert.deepStrictEqual(app.describeAccount('kakao_9', 'kakao_9@oomu.app'), { provider: 'kakao', email: '' });
    assert.deepStrictEqual(app.describeAccount('naver_9', 'naver_9@oomu.app'), { provider: 'naver', email: '' });
  });

  await test('POST /api/auth/find-email rejects bad phone or code before touching the DB', async () => {
    for (const body of [{}, { phone: '123', code: '123456' }, { phone: '01012345678', code: '12' }]) {
      const res = await request('/api/auth/find-email', { method: 'POST', body });
      assert.strictEqual(res.status, 400);
      assert.strictEqual(res.body.success, false);
    }
  });

  await test('consumePhoneCode: 틀린 번호는 시도 횟수만 올리고, 맞으면 소비한다', async () => {
    const salt = 'abc';
    const hashedCode = require('crypto').createHash('sha256').update('123456' + salt).digest('hex');
    const state = { data: { hashedCode, salt, expiresAt: Date.now() + 60000, attempts: 0 }, updates: [] };
    const db = { collection: () => ({ doc: () => ({
      get: async () => ({ exists: true, data: () => state.data }),
      update: async (u) => { state.updates.push(u); }
    }) }) };
    const bad = await app.consumePhoneCode(db, '01012345678', '000000');
    assert.strictEqual(bad.ok, false);
    assert.strictEqual(state.updates.length, 1);
    const good = await app.consumePhoneCode(db, '01012345678', '123456');
    assert.strictEqual(good.ok, true);
    assert.strictEqual(state.updates.length, 2);
    assert.strictEqual(state.updates[1].verified, true);
  });


  // ── 직접 추가 태그 모으기 (#81) ─────────────────────────────
  // 서버(Admin SDK)만 crowd_tags 를 쓴다. 실제 Firestore 대신 메모리 가짜 DB 로 규칙을 확인한다.
  function fakeCrowdDb() {
    const store = new Map(); // path -> data
    const docRef = (path) => ({
      path,
      collection: (name) => collRef(`${path}/${name}`),
    });
    const collRef = (path) => ({
      doc: (id) => docRef(`${path}/${id}`),
      where: (field, op, value) => ({
        limit: () => ({
          get: async () => {
            const docs = [];
            for (const [k, v] of store) {
              const parts = k.split('/');
              const parent = parts.slice(0, -1).join('/');
              if (parent === path && v[field] === value) docs.push({ id: parts[parts.length - 1], data: () => v });
            }
            return { docs };
          },
        }),
      }),
      limit: () => ({
        get: async () => {
          const docs = [];
          for (const [k, v] of store) {
            const parts = k.split('/');
            if (parts.slice(0, -1).join('/') === path) docs.push({ id: parts[parts.length - 1], data: () => v });
          }
          return { docs };
        },
      }),
    });
    return {
      store,
      collection: (name) => collRef(name),
      runTransaction: async (fn) => {
        const writes = [];
        const tx = {
          get: async (ref) => ({ exists: store.has(ref.path), data: () => store.get(ref.path) }),
          set: (ref, data, opts) => writes.push(() => store.set(ref.path, opts && opts.merge ? { ...(store.get(ref.path) || {}), ...data } : data)),
        };
        const out = await fn(tx);
        writes.forEach((w) => w());
        return out;
      },
    };
  }

  await test('normalizeCrowdTag: 공백 정리·# 제거, 너무 짧거나 길거나 링크·번호·욕설은 거절', async () => {
    assert.deepStrictEqual(app.normalizeCrowdTag('  #보드게임   카페 탐방 '), { ok: true, tag: '보드게임 카페 탐방' });
    assert.strictEqual(app.normalizeCrowdTag('').ok, false);
    assert.strictEqual(app.normalizeCrowdTag('가').ok, false);
    assert.strictEqual(app.normalizeCrowdTag('가'.repeat(21)).ok, false);
    assert.strictEqual(app.normalizeCrowdTag('가'.repeat(20)).ok, true);
    assert.strictEqual(app.normalizeCrowdTag('www.test.com 가자').ok, false);
    assert.strictEqual(app.normalizeCrowdTag('연락주세요 01012345678').ok, false);
    assert.strictEqual(app.normalizeCrowdTag('a@b.kr').ok, false);
    assert.strictEqual(app.normalizeCrowdTag('시발 모임').ok, false);
    assert.strictEqual(app.normalizeCrowdTag(null).ok, false);
    assert.strictEqual(app.normalizeCrowdTag(12345).ok, false);
  });

  await test('recordCrowdTag: 같은 사람이 같은 태그를 또 보내도 횟수는 1번만, 다른 사람이면 올라간다', async () => {
    const db = fakeCrowdDb();
    const a1 = await app.recordCrowdTag(db, 'userA', '보드게임 카페 탐방', 'game');
    assert.deepStrictEqual(a1, { counted: true, count: 1 });
    const a2 = await app.recordCrowdTag(db, 'userA', '보드게임 카페 탐방', 'game');
    assert.deepStrictEqual(a2, { counted: false, count: 1 });
    const b1 = await app.recordCrowdTag(db, 'userB', '보드게임 카페 탐방', 'game');
    assert.deepStrictEqual(b1, { counted: true, count: 2 });
    // 같은 글자라도 다른 놀거리 구역이면 따로 센다
    const c1 = await app.recordCrowdTag(db, 'userA', '보드게임 카페 탐방', 'movie');
    assert.deepStrictEqual(c1, { counted: true, count: 1 });
  });

  await test('recordCrowdTag: 하루 한도(20개)를 넘기면 거절하고, 이미 센 태그 재시도는 한도를 쓰지 않는다', async () => {
    const db = fakeCrowdDb();
    for (let i = 0; i < 20; i++) {
      await app.recordCrowdTag(db, 'spammer', `태그번호${String.fromCharCode(0xAC00 + i)}`, 'food');
    }
    await assert.rejects(() => app.recordCrowdTag(db, 'spammer', '스물한번째', 'food'), (e) => e.code === 'limit');
    const again = await app.recordCrowdTag(db, 'spammer', `태그번호${String.fromCharCode(0xAC00)}`, 'food');
    assert.strictEqual(again.counted, false);
    // 다음 날이면 다시 쓸 수 있다
    const next = await app.recordCrowdTag(db, 'spammer', '스물한번째', 'food', '2999-01-01');
    assert.strictEqual(next.counted, true);
  });

  await test('listCrowdTags: 기준(기본 3명) 이상만, 많은 순서로, 구역별로', async () => {
    const db = fakeCrowdDb();
    for (const u of ['u1', 'u2', 'u3']) await app.recordCrowdTag(db, u, '심야 보드게임', 'game');
    for (const u of ['u1', 'u2', 'u3', 'u4']) await app.recordCrowdTag(db, u, '레고 조립 모임', 'game');
    for (const u of ['u1', 'u2']) await app.recordCrowdTag(db, u, '두 명뿐인 태그', 'game');
    for (const u of ['u1', 'u2', 'u3']) await app.recordCrowdTag(db, u, '영화 태그', 'movie');
    const list = await app.listCrowdTags(db, 'game');
    assert.deepStrictEqual(list.map((x) => [x.tag, x.count]), [['레고 조립 모임', 4], ['심야 보드게임', 3]]);
    assert.ok(!JSON.stringify(list).includes('u1'), '누가 추가했는지는 응답에 없다');
    assert.strictEqual((await app.listCrowdTags(db, 'game', { min: 2 })).length, 3);
    assert.strictEqual((await app.listCrowdTags(db, 'game', { min: 2, limit: 1 })).length, 1);
    assert.deepStrictEqual((await app.listCrowdTags(db, 'movie')).map((x) => x.tag), ['영화 태그']);
  });

  await test('POST/GET /api/v1/tags/crowdsourced 는 로그인한 계정만', async () => {
    const post = await request('/api/v1/tags/crowdsourced', { method: 'POST', body: { tag: '보드게임', pillar: 'game' } });
    assert.strictEqual(post.status, 401);
    const get = await request('/api/v1/tags/crowdsourced?pillar=game');
    assert.strictEqual(get.status, 401);
  });


  // ── GPS 동네 인증을 서버가 확인 (#82) ───────────────────────
  function fakeUsersDb(users = {}) {
    const store = new Map(Object.entries(users).map(([k, v]) => [`users/${k}`, v]));
    const ref = (path) => ({
      path,
      get: async () => ({ exists: store.has(path), data: () => store.get(path) }),
      set: async (data, opts) => { store.set(path, opts && opts.merge ? { ...(store.get(path) || {}), ...data } : data); },
    });
    return {
      store,
      collection: (name) => ({ doc: (id) => ref(`${name}/${id}`) }),
      runTransaction: async (fn) => {
        const writes = [];
        const tx = {
          get: async (r) => r.get(),
          set: (r, data, opts) => writes.push(() => r.set(data, opts)),
        };
        const out = await fn(tx);
        for (const w of writes) await w();
        return out;
      },
    };
  }
  const SEONGSU = { lat: 37.5446, lng: 127.0557 };
  const geocodeSeongsu = async () => SEONGSU;

  await test('haversineMeters: 같은 점은 0, 위도 0.01도는 약 1.1km', async () => {
    assert.strictEqual(Math.round(app.haversineMeters(37.5, 127, 37.5, 127)), 0);
    const m = app.haversineMeters(37.5, 127, 37.51, 127);
    assert.ok(m > 1050 && m < 1170, String(m));
  });

  await test('verifyGps: 설정한 동네 3km 안이면 서버가 인증 시각과 뭉갠 좌표를 기록한다', async () => {
    const db = fakeUsersDb({ me: { location: '서울 성동구 성수동', nickname: '나' } });
    const r = await app.verifyGps(db, 'me', 37.5461, 127.0577, geocodeSeongsu, { now: 1700000000000 });
    assert.strictEqual(r.verified, true);
    assert.deepStrictEqual(r.geoCell, { lat: 37.55, lng: 127.06 });
    const saved = db.store.get('users/me');
    assert.strictEqual(saved.gpsVerifiedAt, 1700000000000);
    assert.deepStrictEqual(saved.geoCell, { lat: 37.55, lng: 127.06 });
    assert.strictEqual(saved.nickname, '나', '다른 필드는 건드리지 않는다');
  });

  await test('verifyGps: 3km 밖이면 거절하고 아무것도 쓰지 않는다', async () => {
    const db = fakeUsersDb({ me: { location: '서울 성동구 성수동' } });
    await assert.rejects(() => app.verifyGps(db, 'me', 37.4979, 127.0276, geocodeSeongsu), (e) => e.code === 'far');
    assert.strictEqual(db.store.get('users/me').gpsVerifiedAt, undefined);
    assert.strictEqual(db.store.get('users/me').geoCell, undefined);
  });

  await test('verifyGps: 동네가 비었거나 동네 좌표를 못 찾으면 인증하지 않는다', async () => {
    const empty = fakeUsersDb({ me: { location: '' } });
    await assert.rejects(() => app.verifyGps(empty, 'me', 37.54, 127.05, geocodeSeongsu), (e) => e.code === 'no_location');
    const none = fakeUsersDb({});
    await assert.rejects(() => app.verifyGps(none, 'me', 37.54, 127.05, geocodeSeongsu), (e) => e.code === 'no_location');
    const lost = fakeUsersDb({ me: { location: '어딘가' } });
    await assert.rejects(() => app.verifyGps(lost, 'me', 37.54, 127.05, async () => null), (e) => e.code === 'geocode_failed');
  });

  await test('verifyGps: 하루 10번까지만 시도할 수 있다(내일은 다시)', async () => {
    const db = fakeUsersDb({ me: { location: '서울 성동구 성수동' } });
    for (let i = 0; i < 10; i++) {
      await assert.rejects(() => app.verifyGps(db, 'me', 37.4979, 127.0276, geocodeSeongsu, { today: '2026-12-17' }), (e) => e.code === 'far');
    }
    await assert.rejects(() => app.verifyGps(db, 'me', 37.5461, 127.0577, geocodeSeongsu, { today: '2026-12-17' }), (e) => e.code === 'limit');
    const next = await app.verifyGps(db, 'me', 37.5461, 127.0577, geocodeSeongsu, { today: '2026-12-18' });
    assert.strictEqual(next.verified, true);
  });

  await test('POST /api/v1/profile/verify-gps 는 로그인한 계정만', async () => {
    const res = await request('/api/v1/profile/verify-gps', { method: 'POST', body: { lat: 37.5, lng: 127.0 } });
    assert.strictEqual(res.status, 401);
  });

  console.log(`\n--- Test Results: ${passed} passed, ${failed} failed ---`);
  if (failed > 0) {
    process.exit(1);
  }
}

// Start temporary test server on random port
server = http.createServer(app);
server.listen(0, async () => {
  const port = server.address().port;
  baseUrl = `http://127.0.0.1:${port}`;
  try {
    await runTests();
  } finally {
    server.close();
  }
});
