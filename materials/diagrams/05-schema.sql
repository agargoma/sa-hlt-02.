-- PostgreSQL. Идентификаторы R42, V2, D7 из сценария обозначают UUID.
CREATE TABLE account (
  id uuid PRIMARY KEY,
  role varchar(24) NOT NULL CHECK (role IN ('patient','doctor','insurer','support','admin','security')),
  active boolean NOT NULL DEFAULT true
);
CREATE TABLE result (
  id uuid PRIMARY KEY,
  patient_id uuid NOT NULL REFERENCES account(id),
  source varchar(64) NOT NULL,
  external_id varchar(64) NOT NULL,
  UNIQUE (source, external_id)
);
CREATE TABLE result_version (
  id uuid PRIMARY KEY,
  result_id uuid NOT NULL REFERENCES result(id),
  version_no integer NOT NULL CHECK (version_no > 0),
  status varchar(16) NOT NULL CHECK (status IN ('preliminary','final','corrected')),
  object_key text NOT NULL UNIQUE,
  published_at timestamptz NOT NULL,
  age_band varchar(16) NOT NULL,
  UNIQUE (result_id, version_no)
);
CREATE TABLE access_grant (
  id uuid PRIMARY KEY,
  recipient_id uuid NOT NULL REFERENCES account(id),
  version_id uuid NOT NULL REFERENCES result_version(id),
  granted_at timestamptz NOT NULL,
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz,
  CHECK (expires_at > granted_at),
  CHECK (revoked_at IS NULL OR revoked_at >= granted_at),
  UNIQUE (id, version_id)
);
CREATE INDEX grant_lookup ON access_grant(recipient_id, version_id, expires_at) WHERE revoked_at IS NULL;
CREATE TABLE consent (
  grant_id uuid PRIMARY KEY REFERENCES access_grant(id),
  agreed_at timestamptz NOT NULL,
  consent_text text NOT NULL CHECK (length(trim(consent_text)) > 0),
  withdrawn_at timestamptz,
  CHECK (withdrawn_at IS NULL OR withdrawn_at >= agreed_at)
);
CREATE TABLE audit_event (
  id uuid PRIMARY KEY,
  request_id uuid NOT NULL UNIQUE,
  grant_id uuid,
  version_id uuid REFERENCES result_version(id),
  actor_id uuid NOT NULL REFERENCES account(id),
  action varchar(24) NOT NULL CHECK (action IN ('GRANT','REVOKE','PDF','FIRST_PAGE')),
  outcome varchar(16) NOT NULL CHECK (outcome IN ('ALLOW','DENY','ERROR','OK')),
  reason varchar(32),
  occurred_at timestamptz NOT NULL,
  FOREIGN KEY (grant_id, version_id) REFERENCES access_grant(id, version_id),
  CHECK (grant_id IS NULL OR version_id IS NOT NULL),
  CHECK (outcome NOT IN ('DENY','ERROR') OR reason IS NOT NULL),
  CHECK (action NOT IN ('GRANT','REVOKE') OR outcome <> 'OK' OR grant_id IS NOT NULL)
);
-- Создание разрешения, согласия и записи GRANT выполняется одной транзакцией.
-- Изменение и удаление событий для роли приложения не разрешены.
