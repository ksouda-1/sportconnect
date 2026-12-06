const bcrypt = require('bcryptjs');
const config = require('../config');
const { ApiError } = require('../errors');

/*
 * Password hashing takes about half a second of CPU on purpose (bcrypt cost 12), and bcryptjs runs it
 * on the same thread that answers every other request. Run all at once, 20 logins each took 9 s and
 * timed out, and the rest of the API stalled with them (stress/README.md). So: one at a time, a short
 * queue, and past that an immediate "busy, try again" instead of a request that hangs.
 */
const MAX_WAITING = Number(process.env.MAX_PASSWORD_QUEUE) || 10;

let running = false;
const waiting = [];

function next() {
  const job = waiting.shift();
  if (!job) { running = false; return; }
  running = true;
  job.work().then(job.resolve, job.reject).finally(next);
}

function oneAtATime(work) {
  if (waiting.length >= MAX_WAITING) {
    return Promise.reject(new ApiError(503, 'SERVER_BUSY', 'Too many sign-ins at once. Try again in a few seconds.'));
  }
  return new Promise((resolve, reject) => {
    waiting.push({ work, resolve, reject });
    if (!running) next();
  });
}

const hashPassword = (password) => oneAtATime(() => bcrypt.hash(password, config.bcryptRounds));
const checkPassword = (password, hash) => oneAtATime(() => bcrypt.compare(password, hash));

module.exports = { hashPassword, checkPassword };
