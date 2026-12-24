// Vercel 서버리스 진입점 — functions/app.js(Express 서버)를 그대로 서빙한다.
// 저장소 맨 위(root)에서 동작하도록 두어, Vercel 기본 설정(Root Directory 변경 없이) 배포된다.
module.exports = require('../functions/app.js');
