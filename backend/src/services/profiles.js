const db = require('../db');
const { notFound } = require('../errors');
const { VERIFIED_AFTER } = require('./ratings');

const RELIABILITY = `u.reliability_score,
            (SELECT count(DISTINCT r.match_id)::int FROM ratings r WHERE r.ratee_id = u.id AND r.is_counted) AS rated_matches,
            (SELECT count(*)::int FROM match_participants p WHERE p.user_id = u.id AND p.status = 'no_show') AS no_shows,
            (SELECT count(*)::int FROM ratings r WHERE r.ratee_id = u.id AND r.is_revealed AND r.feedback_tag = 'honor') AS honors`;

/** Own profile: everything the user may see about themselves. */
async function getProfile(userId) {
  const { rows } = await db.query(
    `SELECT u.id, u.email, u.full_name, u.role, u.district, u.position, u.skill_level,
            u.is_edu_verified, u.edu_email, u.privacy_accepted_at, u.created_at,
            ${RELIABILITY},
            un.id AS university_id, un.name AS university_name
     FROM users u LEFT JOIN universities un ON un.id = u.university_id
     WHERE u.id = $1 AND u.status <> 'deleted'`,
    [userId]
  );
  if (!rows[0]) throw notFound('User');
  return shapeProfile(rows[0], true);
}

/** Another player's profile: no email addresses. */
async function getPublicProfile(userId) {
  const { rows } = await db.query(
    `SELECT u.id, u.full_name, u.district, u.position, u.skill_level, u.is_edu_verified, u.created_at,
            ${RELIABILITY},
            un.id AS university_id, un.name AS university_name
     FROM users u LEFT JOIN universities un ON un.id = u.university_id
     WHERE u.id = $1 AND u.status <> 'deleted'`,
    [userId]
  );
  if (!rows[0]) throw notFound('User');
  return shapeProfile(rows[0], false);
}

function shapeProfile(row, isOwn) {
  const profile = {
    id: row.id,
    full_name: row.full_name,
    district: row.district,
    position: row.position,
    skill_level: row.skill_level,
    campus: row.is_edu_verified ? { university_id: row.university_id, university_name: row.university_name } : null,
    member_since: row.created_at,
    reliability: {
      score: Math.round(Number(row.reliability_score) * 10) / 10,
      is_new: row.rated_matches < VERIFIED_AFTER,
      rated_matches: row.rated_matches,
      no_shows: row.no_shows,
      honors: row.honors,
    },
  };
  if (isOwn) {
    Object.assign(profile, {
      email: row.email,
      role: row.role,
      edu_email: row.is_edu_verified ? row.edu_email : null,
      privacy_accepted_at: row.privacy_accepted_at,
    });
  }
  return profile;
}

module.exports = { getProfile, getPublicProfile };
