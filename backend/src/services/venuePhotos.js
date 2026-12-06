const fs = require('fs');
const path = require('path');
const config = require('../config');

const PHOTO_DIR = path.join(__dirname, '..', '..', 'venue-photos');

// Whether each photo file exists, checked once: the files only change with a deploy (restart the server after adding one).
// Checking the disk for every match in every list made the match list 8 times slower than other pages (stress/README.md).
const exists = new Map();

/** Address of a venue photo, or null when the file isn't there. */
function photoUrl(file) {
  if (!file) return null;
  if (!exists.has(file)) exists.set(file, fs.existsSync(path.join(PHOTO_DIR, file)));
  return exists.get(file) ? `${config.publicApiUrl}/venue-photos/${encodeURIComponent(file)}` : null;
}

/** Check the disk again next time (for tests). */
const forgetPhotos = () => exists.clear();

module.exports = { PHOTO_DIR, photoUrl, forgetPhotos };
