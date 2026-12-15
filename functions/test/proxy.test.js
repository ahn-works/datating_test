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

  // 9. Kakao OAuth: Missing Code
  await test('POST /api/auth/kakao rejects missing code', async () => {
    const res = await request('/api/auth/kakao', {
      method: 'POST',
      body: {}
    });
    assert.strictEqual(res.status, 400);
    assert.strictEqual(res.body.success, false);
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
