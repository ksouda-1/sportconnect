/**
 * Every API error is returned as:
 *   { "error": { "code": "MATCH_FULL", "message": "...", "fields": { "password": "..." } } }
 * `code` is stable and meant for the app to translate; `message` is English, for developers.
 */
class ApiError extends Error {
  constructor(status, code, message, fields) {
    super(message);
    this.status = status;
    this.code = code;
    this.fields = fields;
  }
}

const badRequest = (code, message, fields) => new ApiError(400, code, message, fields);
const validation = (fields) => new ApiError(400, 'VALIDATION_ERROR', 'Some fields are invalid.', fields);
const unauthorized = (code = 'UNAUTHORIZED', message = 'Authentication required.') => new ApiError(401, code, message);
const forbidden = (code, message) => new ApiError(403, code, message);
const notFound = (what = 'Resource') => new ApiError(404, 'NOT_FOUND', `${what} not found.`);
const conflict = (code, message) => new ApiError(409, code, message);

function errorHandler(err, req, res, next) { // eslint-disable-line no-unused-vars
  if (err instanceof ApiError) {
    const body = { code: err.code, message: err.message };
    if (err.fields) body.fields = err.fields;
    if (err.details) Object.assign(body, err.details);
    return res.status(err.status).json({ error: body });
  }
  if (err.type === 'entity.parse.failed') {
    return res.status(400).json({ error: { code: 'INVALID_JSON', message: 'Request body is not valid JSON.' } });
  }
  // Postgres: invalid UUID text
  if (err.code === '22P02') {
    return res.status(404).json({ error: { code: 'NOT_FOUND', message: 'Resource not found.' } });
  }
  console.error('❌ Unhandled error:', err);
  res.status(500).json({ error: { code: 'SERVER_ERROR', message: 'Something went wrong.' } });
}

module.exports = { ApiError, badRequest, validation, unauthorized, forbidden, notFound, conflict, errorHandler };
