# 외부 데이터와 출처

**선정 원칙**　한국과 일본의 같은 좌표·시각을 비교할 수 있는 예보부터 도입한다. 현지 관측은 지점과 품질을 검증한 뒤 별도 표시한다. 스팟의 실제 연습 수심과 도로 개방 여부는 운영자가 근거를 확인한다.

아래 1~3은 공급자가 공개한 문서의 GitHub 원본에서 요청 형식과 설명을 확인했다. 대상 서버로의 연결이 이 작업 환경에서 제한되어, **실제 응답·지점별 가용성·연안 오차는 미검증**이다. 예시 좌표는 해역 조회 형식을 설명하기 위한 값이며 입수 지점이 아니다.

## 1. 날씨 — Open-Meteo Weather Forecast API

- [공식 문서](https://open-meteo.com/en/docs) · [문서 원본](https://github.com/open-meteo/open-meteo-website/blob/main/src/routes/en/docs/%2Bpage.svelte) · [모델 선택값](https://github.com/open-meteo/open-meteo-website/blob/main/src/routes/en/docs/options.ts)
- 한·일 비교용으로 전 지구 모델 ECMWF IFS를 명시해 먼저 시험한다. 기상은 해상 격자와 분리해 입구에 가까운 좌표를 쓴다. 바람과 강수는 상세 보조값이다. 풍속을 조류로 쓰지 않는다.

```http
GET https://api.open-meteo.com/v1/forecast?latitude=33.24&longitude=126.56&models=ecmwf_ifs&hourly=weather_code,wind_speed_10m,precipitation&wind_speed_unit=ms&forecast_days=5&timezone=UTC
```

| 응답 | 처리 |
| --- | --- |
| `hourly.time`, `hourly_units` | UTC 시각과 응답 단위 확인. 배열 길이, 누락, 중복 시각을 검사 |
| `weather_code` | WMO 0 맑음, 1·2 구름 조금, 3 흐림, 51·53·55·61·63·65·80·81·82 비. 95·96·99 뇌우는 제외. 안개·결빙·눈 등 미지원 상태와 미상 코드는 초기 검색에서 제외 |
| `wind_speed_10m`, `precipitation` | 10m 높이 풍속(m/s), 직전 1시간 강수량(mm). 누적값과 순간값을 구별 |

구름·안개 코드는 해당 시각, 비 코드는 직전 한 시간을 나타낸다. 09~12시 방문이면 정시 자료 09·10·11·12시를 확인하고 12시의 비 코드를 놓치지 않는다. 첫 시각의 비는 직전 한 시간 기록으로 따로 알리되 보수적으로 날씨 일치 판정에도 포함한다. 09시 직전 강수량 자체는 방문 중 합계에 더하지 않는다.

[일본 JMA 모델](https://open-meteo.com/en/docs/jma-api)은 일본 후보 지역에서 기본 모델과 대조한다. [한국 KMA 모델 안내 원본](https://github.com/open-meteo/open-meteo-website/blob/main/src/routes/en/docs/kma-api/%2Bpage.svelte)에는 제공 시스템 전환 중 갱신 중단 공지가 있다. 이는 Open-Meteo 내 KMA 제공 경로에 해당한다. 갱신 재개 확인 전에는 이 경로에 의존하지 않는다.

## 2. 표층 수온·유속·파고 — Open-Meteo Marine Weather API

- [공식 문서와 인용 안내](https://open-meteo.com/en/docs/marine-weather-api) · [문서 원본](https://github.com/open-meteo/open-meteo-website/blob/main/src/routes/en/docs/marine-weather-api/%2Bpage.svelte) · [지원 변수와 모델](https://github.com/open-meteo/open-meteo-website/blob/main/src/routes/en/docs/marine-weather-api/options.ts)
- 원자료는 [Copernicus Marine 해양 물리 예보](https://data.marine.copernicus.eu/product/GLOBAL_ANALYSISFORECAST_PHY_001_024/description)와 [파랑 예보](https://data.marine.copernicus.eu/product/GLOBAL_ANALYSISFORECAST_WAV_001_027/description)다. 수온·유속과 파랑은 모델을 분리해 요청한다.

```http
GET https://marine-api.open-meteo.com/v1/marine?latitude=26.22&longitude=127.61&models=meteofrance_currents&hourly=sea_surface_temperature,ocean_current_velocity,ocean_current_direction&cell_selection=sea&forecast_days=5&timezone=UTC
GET https://marine-api.open-meteo.com/v1/marine?latitude=26.22&longitude=127.61&models=meteofrance_wave&hourly=wave_height&cell_selection=sea&forecast_days=5&timezone=UTC
```

| 응답 | 해석과 제한 |
| --- | --- |
| `sea_surface_temperature` | 표층 수온(℃). 10m·20m 수심의 수온으로 표시하지 않는다. 원 모델의 6시간 자료가 시간별로 보간될 수 있다 |
| `ocean_current_velocity` | 표층 합성 유속. 유동·파랑·조석이 함께 반영된다. 응답 단위가 km/h라면 3.6으로 나눠 m/s로 저장 |
| `ocean_current_direction` | 물이 흘러가는 방향. 북쪽 0°, 동쪽 90°. 방향은 상세에 표시 |
| `wave_height` | 유의파고(m). 연안 쇄파나 최대 파고로 해석하지 않는다 |
| `sea_level_height_msl` | 필요시 별도 검토할 평균해수면 기준 수위다. 조류 속도나 입수 지점의 수심 산출에 사용하지 않는다 |

**조류 검색의 한계**　SMOC 유속 모델의 격자는 약 0.08°(약 8km)다. 좁은 수로·방파제·만 안쪽에서 유속이나 방향이 크게 달라질 수 있다. 지점마다 실제 응답 격자와 연안 지형을 대조한다. 검증 전에는 필터를 닫고 운영자만 ‘표층 유속 참고값’으로 확인한다. 조석만의 흐름을 묻는 **순수 조류** 필터는 지역별 조류 관측·예측 자료를 확보할 때까지 보류한다. 조위의 오르내림으로 유속을 추정하지 않는다.

## 3. 수심 — Open Topo Data의 GEBCO 2020

- [조회 API](https://www.opentopodata.org/api/) · [GEBCO 2020 설명](https://www.opentopodata.org/datasets/gebco2020/) · [API 명세 원본](https://github.com/ajnisbet/opentopodata/blob/master/docs/api.md) · [데이터 원본 설명 및 출처 표기](https://github.com/ajnisbet/opentopodata/blob/master/docs/datasets/gebco2020.md)

```http
GET https://api.opentopodata.org/v1/gebco2020?locations=33.20,126.56%7C26.22,127.61&interpolation=nearest
```

입력은 WGS84 위도, 경도 순이다. `status=OK`, `results[].dataset`과 위치를 대조한다. `elevation`의 해저 음수값은 부호를 바꿔 대략적인 수심 후보로만 사용한다. 0·양수·누락은 수심 미확인이다. 육지 높이를 절댓값으로 바꾸지 않는다.

- 이 자료는 15초각(적도에서 약 450m) 격자의 **정적 지형**이다. 실시간 수심, 현재 물높이, 연습할 수 있는 수심의 상한을 보장하지 않는다. 최신판을 자동으로 쓰는 API도 아니다.
- 스팟 등록 시 운영자가 적법하게 이용 가능한 지역 측량·해도·현장 조사 자료로 구간과 기준면, 조사일, 검토 기한, 출처를 기록한다. 기준면이 다르거나 지점을 특정할 수 없으면 수심 필터에는 사용하지 않는다. 거친 격자값과 조위를 임의로 합하지 않는다.
- [공개 서버 제한](https://github.com/ajnisbet/opentopodata/blob/master/docs/index.md)은 요청당 최대 100개 위치, 초당 1회, 하루 1,000회다. 스팟 등록·재검토 때만 조회한다. The GEBCO_2020 Grid와 Open Topo Data를 함께 표기하고 공식 인증처럼 표현하지 않는다.

## 4. 국가별 현지 자료 확보 계획

아래는 **추가 조사 창구**다. 공개 웹 정보와 재배포 가능한 API를 구분한다. 개별 상품의 현재 URL, 권한, 키, 언어, 제공 주기와 재이용 조건은 아직 확인하지 않았다.

| 지역 | 기관과 출처 | 확인할 자료·용도 |
| --- | --- | --- |
| 한국 | [기상청 API허브](https://apihub.kma.go.kr/) · [공공데이터포털](https://www.data.go.kr/) | 해양기상부이 수온·파고·풍속 관측과 기상특보. 지점 ID, 결측 기호, 관측 지연 확인 |
| 한국 | [국립해양조사원](https://www.khoa.go.kr/) · [해양경찰청](https://www.kcg.go.kr/) | 조류 예보 지점·유향 기준, 연안 출입통제 고시, 관할 해경서와 지자체 공지 |
| 일본 | [일본 기상청 방재정보](https://www.jma.go.jp/bosai/) · [해상보안청 해양정보부](https://www1.kaiho.mlit.go.jp/) | 기상·해상 경보, 지역별 조류 예측의 지점과 적용 범위 |
| 일본 | [해상보안청 바다 안전 정보](https://www6.kaiho.mlit.go.jp/) 및 현·시정촌·시설 관리 주체 | 해역 공사·통제, 주차장·보행로 시간, 휴일 예외. 일본어 원문과 한국어 요약 병기 |

차량 게이트, 주차, 해변까지의 보행로, 어업 작업은 통합 API를 전제하지 않는다. 관리자가 공식 공지나 현장 관리자의 확인을 출처별로 등록한다. 공지 URL·기관·적용 범위·유효 구간·확인 시각·재확인 기한을 남긴다. 통제 공지가 보이지 않는다는 이유만으로 개방 처리하지 않는다.

## 5. 갱신과 출처 표시

| 자료 | 초기 수집 제안 | 화면·검색 처리 |
| --- | --- | --- |
| 기상 | 매시간 향후 72시간 갱신. 마지막 정상 수집 후 3시간 이내 | 결측 또는 만료 시 해당 시간의 검색 대상에서 제외 |
| 해양 | 3시간마다 확인. 원 모델은 수온·유속 약 24시간, 파랑 약 12시간마다 갱신 | 마지막 정상 수집 후 9시간 이내. 선택값 누락 시 제외, 미선택 값은 ‘자료 없음’ |
| 관측 | 도입 시 제공 주기에 맞춰 수집 | 관측 시각·거리·측정 깊이 표시. 미래 시점의 예보를 대체하지 않음 |
| 공지·시간표·수심 | 지점 등록, 공지 변경, 검토 만료 전 재확인 | 수집 시각과 유효 기간을 구별. 확인 기한이 지난 통제·경로는 추천 중단 |

위 시간은 운영 가설이다. 같은 오래된 예보를 다시 받아도 새 발표로 표시하지 않는다. 발표 시각이 없으면 ‘발표 시각 미제공’과 마지막 수집 시각을 표시한다. 모델 갱신 중단과 과거 예보 재전송은 지점별 감시 대상으로 둔다.

- 카드에는 자료 옆에 제공처 링크, 관측·예보·현장 확인 구분, 대상 시각과 마지막 수집 시각을 둔다. 상세에 원 모델명·격자 정보·단위 변환·라이선스 링크를 둔다.
- 예시 문구 — **표층 수온 23℃ · 예보 · 6월 12일 10시 KST** / [Open-Meteo](https://open-meteo.com/) · Météo-France · Generated using E.U. Copernicus Marine Service Information · [물리](https://doi.org/10.48670/moi-00016) · [파랑](https://doi.org/10.48670/moi-00017) · [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) · 현지 시각 변환. 기상에는 실제 사용한 ECMWF 등 모델 제공처를 함께 표기한다.
- [Open-Meteo 이용 조건](https://open-meteo.com/en/terms)과 [데이터 라이선스](https://open-meteo.com/en/licence)는 별도로 확인한다. [공식 저장소](https://github.com/open-meteo/open-meteo#data-license)와 [요금 조건 원본](https://github.com/open-meteo/open-meteo-website/blob/main/src/routes/en/terms/%2Bpage.svelte) 기준 비상업용 공개 API는 키 없이 사용하며 분당 600·시간당 5,000·일 10,000회 미만 조건을 따른다. 광고·유료 서비스에는 별도 상업 이용 계약을 검토한다. 데이터 출처 표기는 계속 필요하다.

## 도입 전 검증

1. 대한민국과 일본에서 각 2곳 이상을 골라 개방 해안과 만 안쪽을 모두 포함한다. 입구, 해상 지점, 실제 반환 격자 좌표를 지도에서 확인한다. 방파제 반대편이나 다른 만의 격자는 제외한다.
2. 위 세 API에 양국 좌표를 넣어 응답 상태, 모델, 단위, UTC 변환과 72시간 구간의 결측을 기록한다. 모델별 시각 차이와 자료 변동을 최소 한 갱신 주기 이상 비교한다.
3. 현지 기관 자료로 수심·시간표·주변 공지를 대조한다. 유속은 관측 지점과 조건이 대표성을 갖는지 별도 검토한다. 승인 근거가 없는 지점은 유속 필터를 열지 않는다.
4. 데이터 표시·저장·재배포 권리와 갱신 비용을 확인한다. 출처 누락, 오래된 캐시, 공급 중단과 임시 통제를 가정해 [인수 조건](product.md#인수-조건)을 확인한 뒤에만 공개한다.
5. 필리핀·미국도 같은 절차를 통과한 지역만 연다. 전 지구 모델이 응답해도 현지 통제와 수심 근거가 없으면 공개하지 않는다.
