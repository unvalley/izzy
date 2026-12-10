-- Event store for Izzy's own analytics. One row per event.
--
-- What is deliberately absent: IP addresses, user agents, anything a person typed,
-- and any identifier that outlives an uninstall. `install` is a UUID the app makes
-- on first launch and keeps in its own storage, so reinstalling produces a new one
-- and nothing here points back at a person.
CREATE TABLE IF NOT EXISTS events (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  install TEXT NOT NULL,
  name TEXT NOT NULL,
  at INTEGER NOT NULL,          -- unix seconds, from the device clock
  received_at INTEGER NOT NULL, -- unix seconds, from the worker
  app TEXT,                     -- "1.0.0 (24)"
  os TEXT,                      -- "18.0"
  device TEXT,                  -- "iPhone" or "iPad"
  lang TEXT,                    -- interface language, "ja" or "en"
  props TEXT                    -- JSON object, string values only
);

-- Retention and daily use read by install and day; everything else reads by name.
CREATE INDEX IF NOT EXISTS events_install_at ON events (install, at);
CREATE INDEX IF NOT EXISTS events_name_at ON events (name, at);

-- Invitations (worker/referral.js). A person is their Apple Account for Izzy, read from the
-- App Store-signed AppTransaction and stored only as keyed hashes (the REFERRAL_SECRET secret),
-- so these rows join to nothing else: not to `events`, and not to anything Apple holds.
CREATE TABLE IF NOT EXISTS referral_codes (
  code TEXT PRIMARY KEY,          -- the person's own invitation code
  account TEXT NOT NULL UNIQUE,   -- keyed hash of their appTransactionId
  environment TEXT NOT NULL,      -- "Production" or "Sandbox" (TestFlight)
  created_at INTEGER NOT NULL     -- unix milliseconds
);

-- One row per Apple Account that entered a code: the first code is the only one. It counts for
-- the inviter once the friend buys Izzy Pro after entering it.
CREATE TABLE IF NOT EXISTS referrals (
  invitee TEXT PRIMARY KEY,       -- keyed hash of the friend's appTransactionId
  code TEXT NOT NULL,             -- the code they entered
  at INTEGER NOT NULL,            -- unix milliseconds
  purchase TEXT UNIQUE,           -- keyed hash of the Izzy Pro purchase's originalTransactionId
  purchased_at INTEGER            -- unix milliseconds, from the App Store
);
CREATE INDEX IF NOT EXISTS referrals_code ON referrals (code, purchased_at);

-- Izzy Pro purchases the App Store refunded or revoked, from its server notifications, as the same
-- keyed hash as `referrals.purchase`. A refunded purchase stops counting for the inviter.
CREATE TABLE IF NOT EXISTS refunds (
  purchase TEXT PRIMARY KEY,
  refunded_at INTEGER NOT NULL    -- unix milliseconds
);

-- One-time App Store offer codes for Izzy Pro, made in App Store Connect and loaded with
-- scripts/offer_codes.mjs: "friend" codes sell Pro at the friend price, "free" codes give it.
-- `account` is filled when a code is given to someone, and the row stays: each person is given
-- at most one of each kind, ever.
CREATE TABLE IF NOT EXISTS offer_codes (
  offer_code TEXT PRIMARY KEY,
  kind TEXT NOT NULL CHECK (kind IN ('friend', 'free')),
  expires_at INTEGER,             -- unix milliseconds; App Store Connect codes last at most six months
  account TEXT,
  given_at INTEGER,
  purpose TEXT CHECK (purpose IN ('self', 'gift')),
  UNIQUE (kind, account)
);
