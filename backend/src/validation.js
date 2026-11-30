const { validation } = require('./errors');

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const POSITIONS = ['goalkeeper', 'defender', 'midfielder', 'forward'];
const SKILL_LEVELS = ['beginner', 'intermediate', 'advanced'];

/** FR-1.2: at least 8 characters, one digit and one special character. */
function passwordProblem(password) {
  if (typeof password !== 'string' || password.length < 8) return 'Password must be at least 8 characters.';
  if (!/\d/.test(password)) return 'Password must contain a digit.';
  if (!/[^A-Za-z0-9]/.test(password)) return 'Password must contain a special character.';
  return null;
}

const isEmail = (v) => typeof v === 'string' && v.length <= 255 && EMAIL_RE.test(v);
const normalizeEmail = (v) => v.trim().toLowerCase();

/** Optional trimmed string with a max length. Returns undefined if absent, null if empty. */
function optionalText(value, field, max, fields) {
  if (value === undefined) return undefined;
  if (value === null || value === '') return null;
  if (typeof value !== 'string' || value.trim().length > max) {
    fields[field] = `Must be text of at most ${max} characters.`;
    return undefined;
  }
  return value.trim() || null;
}

function optionalEnum(value, field, allowed, fields) {
  if (value === undefined) return undefined;
  if (value === null || value === '') return null;
  if (!allowed.includes(value)) {
    fields[field] = `Must be one of: ${allowed.join(', ')}.`;
    return undefined;
  }
  return value;
}

function throwIfAny(fields) {
  if (Object.keys(fields).length > 0) throw validation(fields);
}

module.exports = {
  passwordProblem, isEmail, normalizeEmail, optionalText, optionalEnum, throwIfAny, POSITIONS, SKILL_LEVELS,
};
