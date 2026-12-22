-- 2-3 이전 시험 사본 전용. 트랜잭션은 호출자가 관리한다.
CREATE TABLE RESEARCH_SOURCE (
    id TEXT PRIMARY KEY NOT NULL,
    source_type TEXT NOT NULL CHECK(source_type IN ('batch','hold_ledger','direct')),
    batch_id TEXT UNIQUE,
    manifest_name TEXT,
    manifest_sha256 TEXT,
    document_id TEXT,
    document_sha256 TEXT,
    decision_document TEXT,
    verification_level TEXT NOT NULL,
    import_key TEXT NOT NULL UNIQUE,
    imported_at TEXT NOT NULL,
    payload_json TEXT NOT NULL CHECK(json_valid(payload_json))
);

-- 어휘와 관계 삭제 후에도 식별자와 판단 근거를 보존한다.
CREATE TABLE RESEARCH_SUBJECT (
    id TEXT PRIMARY KEY NOT NULL,
    subject_type TEXT NOT NULL CHECK(subject_type IN
        ('meaning','word_note','relation','relation_candidate')),
    subject_key TEXT NOT NULL UNIQUE,
    word_id TEXT,
    strong_number TEXT,
    relation_id INTEGER,
    word_id_1 TEXT,
    word_id_2 TEXT,
    created_at TEXT NOT NULL,
    CHECK (
        (subject_type IN ('meaning','word_note') AND word_id IS NOT NULL
         AND relation_id IS NULL AND word_id_1 IS NULL AND word_id_2 IS NULL)
        OR
        (subject_type IN ('relation','relation_candidate') AND word_id IS NULL
         AND word_id_1 IS NOT NULL AND word_id_2 IS NOT NULL AND word_id_1 < word_id_2
         AND ((subject_type='relation') = (relation_id IS NOT NULL)))
    )
);
CREATE UNIQUE INDEX research_word_scope ON RESEARCH_SUBJECT(word_id, subject_type)
    WHERE word_id IS NOT NULL;
CREATE UNIQUE INDEX research_relation_scope ON RESEARCH_SUBJECT(relation_id, word_id_1, word_id_2)
    WHERE relation_id IS NOT NULL;

CREATE TABLE RESEARCH_DECISION (
    id TEXT PRIMARY KEY NOT NULL,
    subject_id TEXT NOT NULL REFERENCES RESEARCH_SUBJECT(id),
    revision INTEGER NOT NULL CHECK(revision >= 1),
    decision_type TEXT NOT NULL CHECK(decision_type IN
        ('approve','revoke','hold','release_hold','reject_relation','approve_deletion','undo')),
    previous_decision_id TEXT,
    source_id TEXT NOT NULL REFERENCES RESEARCH_SOURCE(id),
    decision_group_id TEXT NOT NULL,
    change_group_id TEXT,
    history_id INTEGER,
    reason TEXT,
    reopen_condition TEXT,
    note_snapshot TEXT,
    decided_at TEXT,
    recorded_at TEXT NOT NULL,
    operation TEXT NOT NULL,
    operation_json TEXT NOT NULL CHECK(json_valid(operation_json)),
    UNIQUE(subject_id, revision),
    UNIQUE(subject_id, id),
    UNIQUE(previous_decision_id),
    FOREIGN KEY(subject_id, previous_decision_id) REFERENCES RESEARCH_DECISION(subject_id,id),
    CHECK((revision=1) = (previous_decision_id IS NULL)),
    CHECK(previous_decision_id IS NULL OR previous_decision_id <> id)
);
CREATE INDEX research_decision_source ON RESEARCH_DECISION(source_id);
CREATE INDEX research_decision_group ON RESEARCH_DECISION(decision_group_id);

CREATE TABLE RESEARCH_MEANING_SNAPSHOT (
    decision_id TEXT NOT NULL REFERENCES RESEARCH_DECISION(id),
    seq INTEGER NOT NULL CHECK(seq >= 1),
    meaning TEXT NOT NULL CHECK(meaning <> ''),
    PRIMARY KEY(decision_id,seq)
);

CREATE TABLE RESEARCH_RELATION_SNAPSHOT (
    decision_id TEXT PRIMARY KEY NOT NULL REFERENCES RESEARCH_DECISION(id),
    relation_id INTEGER,
    word_id_1 TEXT NOT NULL,
    word_id_2 TEXT NOT NULL,
    direction_code TEXT NOT NULL,
    category_code TEXT,
    relation_type TEXT,
    status_code TEXT,
    note TEXT,
    source TEXT,
    description TEXT,
    relation_group_id TEXT,
    relation_exists INTEGER NOT NULL CHECK(relation_exists IN (0,1)),
    CHECK(word_id_1 < word_id_2),
    CHECK(relation_exists=0 OR relation_id IS NOT NULL)
);
