/**
 * A gentle check of the live beta: 20 visitors browsing for 30 seconds, reading only
 * (no accounts, no bookings). Don't raise these numbers: it's a shared free server.
 *
 *   node stress/live.js
 */
const fs = require('fs');
const path = require('path');
const autocannon = require('autocannon');

const URL = process.env.LIVE_URL || 'https://sportconnect-api.onrender.com';
const paths = ['/api/v1/matches', '/api/v1/venues', '/health'];

autocannon({
  url: URL, connections: 20, duration: 30, timeout: 20,
  requests: paths.map((p) => ({ method: 'GET', path: p })),
}, (err, res) => {
  if (err) throw err;
  const out = {
    started: new Date().toISOString(), url: URL, connections: 20, seconds: 30, paths,
    requests_per_second: Math.round(res.requests.average), total: res.requests.total,
    latency_ms: { p50: res.latency.p50, p90: res.latency.p90, p99: res.latency.p99, max: res.latency.max },
    errors: res.errors + res.timeouts, non_2xx: res.non2xx,
    status_codes: Object.fromEntries(Object.entries(res.statusCodeStats || {}).map(([c, v]) => [c, v.count])),
  };
  console.log(JSON.stringify(out, null, 2));
  fs.mkdirSync(path.join(__dirname, 'results'), { recursive: true });
  fs.writeFileSync(path.join(__dirname, 'results', 'live.json'), JSON.stringify(out, null, 2));
});
