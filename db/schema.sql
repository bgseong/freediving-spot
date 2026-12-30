-- 설계 검토용 DDL. PostgreSQL 18 + PostGIS 3.6, 비어 있는 DB 기준.
-- UTC로 저장할 시각은 timestamptz, 현지 표시는 spots.time_zone을 사용한다.
BEGIN;

CREATE EXTENSION IF NOT EXISTS postgis;

-- 출처 하나는 인용할 수 있는 모델, 기관 문서 또는 현장 확인 기록 한 건이다.
CREATE TABLE sources (
    id text PRIMARY KEY,
    title text NOT NULL,
    provider text NOT NULL,
    url text NOT NULL CHECK (url LIKE 'https://%'),
    attribution text NOT NULL,
    license_url text CHECK (license_url LIKE 'https://%')
);

CREATE TABLE spots (
    id text PRIMARY KEY,
    country_code text NOT NULL CHECK (country_code ~ '^[A-Z]{2}$'),
    region_code text NOT NULL CHECK (left(region_code, 3) = country_code || '-'),
    time_zone text NOT NULL,
    name_ko text NOT NULL,
    name_local text NOT NULL,
    sea_point geography(Point, 4326) NOT NULL,
    published boolean NOT NULL DEFAULT false,
    -- 공지가 0건일 때도 검토한 기간과 다음 확인 시각이 필요하다.
    review_source text REFERENCES sources,
    reviewed_at timestamptz,
    review_due_at timestamptz,
    reviewed_period tstzrange,
    CHECK (NOT published OR (
        review_source IS NOT NULL AND reviewed_at IS NOT NULL
        AND review_due_at IS NOT NULL AND review_due_at > reviewed_at
        AND reviewed_period IS NOT NULL AND NOT isempty(reviewed_period)
    ))
);

CREATE INDEX spots_region_idx ON spots (country_code, region_code) WHERE published;
CREATE INDEX spots_sea_idx ON spots USING gist (sea_point);

CREATE TABLE spot_modes (
    spot_id text NOT NULL REFERENCES spots,
    mode text NOT NULL CHECK (mode IN ('fun', 'freediving')),
    description_ko text NOT NULL,
    PRIMARY KEY (spot_id, mode)
);

-- 지점별로 검증한 연속 수심 구간만 등록. GEBCO 격자 추정값은 넣지 않는다.
CREATE TABLE depth_bands (
    spot_id text NOT NULL,
    mode text NOT NULL,
    min_m numeric NOT NULL CHECK (min_m >= 0),
    max_m numeric NOT NULL CHECK (max_m >= min_m),
    vertical_datum text NOT NULL,
    survey_date date NOT NULL,
    source_id text NOT NULL REFERENCES sources,
    review_due_at timestamptz NOT NULL,
    PRIMARY KEY (spot_id, mode),
    FOREIGN KEY (spot_id, mode) REFERENCES spot_modes
);

-- 자동차 경로는 주차와 마지막 보행 구간까지 포함한다.
CREATE TABLE routes (
    id text PRIMARY KEY,
    spot_id text NOT NULL REFERENCES spots,
    transport text NOT NULL CHECK (transport IN ('car', 'walk')),
    entrance geography(Point, 4326) NOT NULL,
    instructions_ko text NOT NULL,
    parking_ko text,
    walk_m integer NOT NULL CHECK (walk_m >= 0),
    always_open boolean NOT NULL DEFAULT false,
    source_id text NOT NULL REFERENCES sources,
    checked_at timestamptz NOT NULL,
    review_due_at timestamptz NOT NULL CHECK (review_due_at > checked_at),
    UNIQUE (spot_id, id),
    CHECK (transport <> 'car' OR nullif(btrim(parking_ko), '') IS NOT NULL)
);

CREATE INDEX routes_lookup_idx ON routes (spot_id, transport, walk_m);

-- 요일·휴일·야간 규칙을 현지 달력의 실제 날짜로 펼친 [개시, 종료) 구간.
-- 상시 개방 경로도 명시적인 open이 필요하다. block은 항상 우선한다.
CREATE TABLE access_windows (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    route_id text NOT NULL REFERENCES routes,
    state text NOT NULL CHECK (state IN ('open', 'block')),
    period tstzrange NOT NULL CHECK (
        NOT isempty(period) AND lower_inc(period) AND NOT upper_inc(period)
        AND NOT lower_inf(period) AND NOT upper_inf(period)
    ),
    source_id text NOT NULL REFERENCES sources,
    UNIQUE (route_id, state, period, source_id)
);

CREATE INDEX windows_period_idx ON access_windows USING gist (period);

-- route_id가 NULL이면 해역 전체에 적용한다.
CREATE TABLE notices (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    spot_id text NOT NULL REFERENCES spots,
    route_id text,
    impact text NOT NULL CHECK (impact IN ('advisory', 'block')),
    summary_ko text NOT NULL,
    period tstzrange NOT NULL CHECK (
        NOT isempty(period) AND lower_inc(period) AND NOT upper_inc(period)
    ),
    source_id text NOT NULL REFERENCES sources,
    checked_at timestamptz NOT NULL,
    FOREIGN KEY (spot_id, route_id) REFERENCES routes (spot_id, id)
);

CREATE INDEX notices_spot_idx ON notices (spot_id, route_id);
CREATE INDEX notices_period_idx ON notices USING gist (period);

-- 모델이 해당 해역을 대표할 수 있다고 검토된 기간에만 유속 필터를 연다.
CREATE TABLE current_reviews (
    spot_id text NOT NULL REFERENCES spots,
    model_source text NOT NULL REFERENCES sources,
    evidence_source text NOT NULL REFERENCES sources,
    checked_at timestamptz NOT NULL,
    review_due_at timestamptz NOT NULL CHECK (review_due_at > checked_at),
    PRIMARY KEY (spot_id, model_source)
);

-- 지표별 최신 유효값. 자료가 없으면 행을 생략한다. 0으로 대체하지 않는다.
CREATE TABLE conditions (
    spot_id text NOT NULL REFERENCES spots,
    source_id text NOT NULL REFERENCES sources,
    kind text NOT NULL CHECK (kind IN ('forecast', 'observation')),
    metric text NOT NULL CHECK (metric IN (
        'weather_code', 'wind_mps', 'rain_mm', 'sst_c',
        'current_mps', 'current_to_deg', 'wave_m'
    )),
    valid_at timestamptz NOT NULL,
    value numeric NOT NULL,
    sample_point geography(Point, 4326) NOT NULL,
    issued_at timestamptz,
    fetched_at timestamptz NOT NULL,
    expires_at timestamptz NOT NULL CHECK (expires_at > fetched_at),
    PRIMARY KEY (spot_id, kind, valid_at, metric, source_id),
    CHECK (metric = 'sst_c' OR value >= 0),
    CHECK (metric <> 'current_to_deg' OR value < 360),
    CHECK (metric <> 'weather_code' OR (value = trunc(value) AND value <= 99)),
    CHECK (value NOT IN ('NaN'::numeric, 'Infinity'::numeric, '-Infinity'::numeric))
);

CREATE INDEX conditions_expiry_idx ON conditions (expires_at);

COMMIT;
