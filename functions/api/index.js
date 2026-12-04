// Vercel serverless 진입점 — Express 서버(app.js)를 그대로 서빙한다.
// Vercel 대시보드에서 Root Directory 를 'functions' 로 두면 functions/package.json 의존성으로 동작.
module.exports = require('../app.js');
