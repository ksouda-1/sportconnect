const fs = require('fs');
const path = require('path');
const config = require('../config');

const PHOTO_DIR = path.join(__dirname, '..', '..', 'venue-photos');

/** Address of a venue photo, or null when this computer doesn't have the file (photos are not in git). */
function photoUrl(file) {
  if (!file || !fs.existsSync(path.join(PHOTO_DIR, file))) return null;
  return `${config.publicApiUrl}/venue-photos/${encodeURIComponent(file)}`;
}

module.exports = { PHOTO_DIR, photoUrl };
