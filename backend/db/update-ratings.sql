-- Brings a database made before ratings were added up to date, without deleting anything (npm run db:update).
-- Safe to run again. New databases get all of this from schema.sql.

ALTER TABLE ratings
    ALTER COLUMN score DROP NOT NULL,
    ALTER COLUMN score TYPE NUMERIC(2, 1),
    DROP CONSTRAINT IF EXISTS ratings_feedback_tag_check,
    ADD CONSTRAINT ratings_feedback_tag_check CHECK (feedback_tag IN ('honor', 'no_show')),
    ADD COLUMN IF NOT EXISTS is_counted BOOLEAN NOT NULL DEFAULT FALSE,
    DROP CONSTRAINT IF EXISTS no_show_has_no_score,
    ADD CONSTRAINT no_show_has_no_score CHECK ((score IS NULL) = (feedback_tag IS NOT DISTINCT FROM 'no_show'));
CREATE INDEX IF NOT EXISTS idx_ratings_ratee ON ratings (ratee_id);

CREATE TABLE IF NOT EXISTS match_ratings (
    match_id UUID NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    score INT NOT NULL CHECK (score >= 1 AND score <= 5),
    is_revealed BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (match_id, user_id)
);

ALTER TABLE notifications
    DROP CONSTRAINT IF EXISTS notifications_type_check,
    ADD CONSTRAINT notifications_type_check
        CHECK (type IN ('player_joined', 'player_left', 'match_cancelled', 'ratings_open', 'ratings_revealed'));
