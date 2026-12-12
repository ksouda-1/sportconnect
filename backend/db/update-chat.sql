-- Brings a database made before teams and match chat up to date, without deleting anything (npm run db:update).
-- Safe to run again. New databases get all of this from schema.sql.

-- Teams: players already in a match are split by the order they joined (first A, then B, and so on).
ALTER TABLE match_participants ADD COLUMN IF NOT EXISTS team CHAR(1);
UPDATE match_participants p SET team = CASE WHEN o.n % 2 = 1 THEN 'A' ELSE 'B' END
FROM (SELECT id, row_number() OVER (PARTITION BY match_id ORDER BY joined_at, id) AS n FROM match_participants) o
WHERE o.id = p.id AND p.team IS NULL;
ALTER TABLE match_participants
    ALTER COLUMN team SET NOT NULL,
    DROP CONSTRAINT IF EXISTS match_participants_team_check,
    ADD CONSTRAINT match_participants_team_check CHECK (team IN ('A', 'B'));

CREATE TABLE IF NOT EXISTS match_messages (
    id BIGSERIAL PRIMARY KEY,
    match_id UUID NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    room VARCHAR(3) NOT NULL CHECK (room IN ('all', 'A', 'B')),
    body VARCHAR(500) NOT NULL CHECK (length(btrim(body)) > 0),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_match_messages_room ON match_messages (match_id, room, id);
