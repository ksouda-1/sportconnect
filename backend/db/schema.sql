-- SportConnect Istanbul — database schema (Project I, football only)
-- Rebuild with: npm run db:reset   (drops and recreates every table)

CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS btree_gist;

DROP TABLE IF EXISTS match_messages, notifications, transactions, ratings, match_ratings, match_participants, matches,
    venue_time_slots, venue_admin_assignments, venues, password_resets, user_verifications, users, universities CASCADE;

-- Recognized universities (.edu.tr domains). Managed through seed data in Project I.
CREATE TABLE universities (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(150) NOT NULL,
    domain VARCHAR(100) UNIQUE NOT NULL          -- e.g. 'altinbas.edu.tr'; subdomains (ogr.altinbas.edu.tr) also match
);

-- 1. Users
CREATE TABLE users (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    email VARCHAR(255) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    full_name VARCHAR(100) NOT NULL,
    role VARCHAR(20) NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'venue_admin', 'system_admin')),
    status VARCHAR(20) NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'suspended', 'banned', 'deleted')),
    district VARCHAR(100),
    position VARCHAR(20) CHECK (position IN ('goalkeeper', 'defender', 'midfielder', 'forward')),
    skill_level VARCHAR(20) CHECK (skill_level IN ('beginner', 'intermediate', 'advanced')),
    edu_email VARCHAR(255) UNIQUE,
    university_id UUID REFERENCES universities(id),
    is_edu_verified BOOLEAN NOT NULL DEFAULT FALSE,
    reliability_score NUMERIC(3, 2) DEFAULT 4.00 CHECK (reliability_score >= 1.00 AND reliability_score <= 5.00), -- see src/services/ratings.js
    privacy_accepted_at TIMESTAMP WITH TIME ZONE NOT NULL,       -- KVKK notice acceptance
    failed_login_count INT NOT NULL DEFAULT 0,
    last_failed_login_at TIMESTAMP WITH TIME ZONE,
    locked_until TIMESTAMP WITH TIME ZONE,
    password_changed_at TIMESTAMP WITH TIME ZONE,                -- logins from before this time stop working
    deleted_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 2. .edu.tr verification requests (single-use, 15-minute tokens, stored hashed)
CREATE TABLE user_verifications (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    university_id UUID NOT NULL REFERENCES universities(id),
    target_edu_email VARCHAR(255) NOT NULL,
    token_hash VARCHAR(255) NOT NULL UNIQUE,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    is_used BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- 2b. "Forgot my password" links (single-use, 30-minute tokens, stored hashed)
CREATE TABLE password_resets (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash VARCHAR(64) NOT NULL UNIQUE,
    expires_at TIMESTAMP WITH TIME ZONE NOT NULL,
    used_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX idx_password_resets_user ON password_resets (user_id, created_at);

-- 3. Venues (halı sahas)
CREATE TABLE venues (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    name VARCHAR(150) NOT NULL,
    district VARCHAR(100) NOT NULL,
    address TEXT NOT NULL,
    pitch_type VARCHAR(50) NOT NULL DEFAULT 'Outdoor Artificial Turf',
    formats VARCHAR(10)[] NOT NULL CHECK (cardinality(formats) > 0 AND formats <@ ARRAY['5v5', '7v7', '11v11']::VARCHAR(10)[]),
    base_price_per_hour NUMERIC(10, 2) NOT NULL CHECK (base_price_per_hour > 0),
    open_hour SMALLINT NOT NULL CHECK (open_hour BETWEEN 0 AND 23),   -- local Istanbul time
    close_hour SMALLINT NOT NULL CHECK (close_hour BETWEEN 1 AND 24),
    phone VARCHAR(30),
    is_estimate BOOLEAN NOT NULL DEFAULT FALSE,   -- price and formats are our guess, not published by the venue
    photo VARCHAR(100),                           -- file name in backend/venue-photos (not in git)
    photo_credit VARCHAR(150),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT valid_opening_hours CHECK (close_hour > open_hour)
);

-- 4. Venue admin assignments (used from Project II)
CREATE TABLE venue_admin_assignments (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    venue_id UUID NOT NULL REFERENCES venues(id) ON DELETE CASCADE,
    assigned_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    UNIQUE (user_id, venue_id)
);

-- 5. Venue time slots (60 minutes, generated from opening hours)
CREATE TABLE venue_time_slots (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    venue_id UUID NOT NULL REFERENCES venues(id) ON DELETE CASCADE,
    start_time TIMESTAMP WITH TIME ZONE NOT NULL,
    end_time TIMESTAMP WITH TIME ZONE NOT NULL,
    is_hot_slot BOOLEAN NOT NULL DEFAULT FALSE,
    price NUMERIC(10, 2) NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'booked', 'maintenance')),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT check_valid_time_range CHECK (end_time > start_time),
    CONSTRAINT unique_venue_slot_start UNIQUE (venue_id, start_time),
    CONSTRAINT no_overlapping_slots EXCLUDE USING gist (venue_id WITH =, tstzrange(start_time, end_time) WITH &&)
);

-- 6. Matches
CREATE TABLE matches (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    host_id UUID REFERENCES users(id) ON DELETE SET NULL,
    venue_slot_id UUID NOT NULL REFERENCES venue_time_slots(id) ON DELETE RESTRICT,
    format VARCHAR(10) NOT NULL CHECK (format IN ('5v5', '7v7', '11v11')),
    min_players INT NOT NULL,
    max_players INT NOT NULL,
    skill_level VARCHAR(20) CHECK (skill_level IN ('beginner', 'intermediate', 'advanced', 'any')),
    description VARCHAR(500),
    is_campus_only BOOLEAN NOT NULL DEFAULT FALSE,
    university_id UUID REFERENCES universities(id),            -- set when campus-only: host's university
    -- 'completed' is derived when reading (end time has passed); the rating job also stores it
    status VARCHAR(20) NOT NULL DEFAULT 'open' CHECK (status IN ('open', 'full', 'completed', 'cancelled')),
    cancelled_at TIMESTAMP WITH TIME ZONE,
    cancelled_late BOOLEAN,                                    -- cancelled less than 6 hours before kickoff
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT valid_capacity CHECK (min_players > 0 AND max_players >= min_players),
    CONSTRAINT campus_only_has_university CHECK (NOT is_campus_only OR university_id IS NOT NULL)
);

-- Pitch double-booking lock: one non-cancelled match per slot
CREATE UNIQUE INDEX idx_unique_active_venue_slot ON matches (venue_slot_id) WHERE status <> 'cancelled';

-- 7. Match participants
CREATE TABLE match_participants (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    match_id UUID NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status VARCHAR(20) NOT NULL DEFAULT 'confirmed' CHECK (status IN ('confirmed', 'left', 'no_show')),
    team CHAR(1) NOT NULL CHECK (team IN ('A', 'B')),             -- each side holds half the places
    joined_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    left_at TIMESTAMP WITH TIME ZONE,
    left_late BOOLEAN,                                         -- left less than 4 hours before kickoff
    UNIQUE (match_id, user_id)
);

CREATE INDEX idx_participants_user ON match_participants (user_id) WHERE status = 'confirmed';

-- 8. Ratings. Within 24 hours after a match, players rate the match, honor others and report who didn't come.
CREATE TABLE match_ratings (
    match_id UUID NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    score INT NOT NULL CHECK (score >= 1 AND score <= 5),
    is_revealed BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (match_id, user_id)
);

-- One player about another: an honor, a no-show, or (added at the reveal, without a tag) what a good match gives
CREATE TABLE ratings (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    match_id UUID NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
    rater_id UUID REFERENCES users(id) ON DELETE SET NULL,
    ratee_id UUID REFERENCES users(id) ON DELETE SET NULL,
    score NUMERIC(2, 1) CHECK (score >= 1 AND score <= 5),     -- empty when the player didn't come
    feedback_tag VARCHAR(50) CHECK (feedback_tag IN ('honor', 'no_show')),
    is_revealed BOOLEAN DEFAULT FALSE,
    is_counted BOOLEAN NOT NULL DEFAULT FALSE,                 -- set at the reveal: counts for the reliability score
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT unique_match_rater_ratee UNIQUE (match_id, rater_id, ratee_id),
    CONSTRAINT no_show_has_no_score CHECK ((score IS NULL) = (feedback_tag IS NOT DISTINCT FROM 'no_show'))
);

CREATE INDEX idx_ratings_ratee ON ratings (ratee_id);

-- 9. Transactions (simulated payments; used from Project II)
CREATE TABLE transactions (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    venue_id UUID NOT NULL REFERENCES venues(id) ON DELETE CASCADE,
    match_id UUID NOT NULL REFERENCES matches(id) ON DELETE CASCADE UNIQUE,
    amount NUMERIC(10, 2) NOT NULL,
    status VARCHAR(20) DEFAULT 'simulated_paid' CHECK (status IN ('simulated_paid', 'refunded', 'cancelled')),
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- In-app notifications
CREATE TABLE notifications (
    id UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    type VARCHAR(40) NOT NULL CHECK (type IN ('player_joined', 'player_left', 'match_cancelled', 'ratings_open', 'ratings_revealed')),
    payload JSONB NOT NULL DEFAULT '{}',
    read_at TIMESTAMP WITH TIME ZONE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_notifications_user ON notifications (user_id, created_at DESC);

-- Match chat: one room for everyone in the match, and one per team that the other team can't read.
-- Messages are deleted 30 days after the match (src/services/chat.js).
CREATE TABLE match_messages (
    id BIGSERIAL PRIMARY KEY,
    match_id UUID NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    room VARCHAR(3) NOT NULL CHECK (room IN ('all', 'A', 'B')),
    body VARCHAR(500) NOT NULL CHECK (length(btrim(body)) > 0),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX idx_match_messages_room ON match_messages (match_id, room, id);
