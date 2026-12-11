```mermaid
erDiagram
    APP_ROLES {
        NUMBER role_id PK
        VARCHAR2 role_name UK
    }
    APP_USERS {
        NUMBER user_id PK
        NUMBER role_id FK
        VARCHAR2 username UK
        VARCHAR2 email UK
    }
    STATIONS {
        NUMBER station_id PK
        VARCHAR2 station_code UK
    }
    DATA_SOURCES {
        NUMBER source_id PK
        VARCHAR2 source_code UK
        VARCHAR2 source_type UK
    }
    IMPORT_BATCHES {
        NUMBER batch_id PK
        NUMBER source_id FK
        NUMBER initiated_by_user_id FK
    }
    STAGING_WATER_LEVELS {
        NUMBER staging_id PK
        NUMBER batch_id FK
    }
    WATER_LEVEL_READINGS {
        NUMBER reading_id PK
        NUMBER station_id FK
        NUMBER batch_id FK
        NUMBER source_id FK
    }
    REJECTED_RECORDS {
        NUMBER rejection_id PK
        NUMBER batch_id FK
    }
    IMPORT_REPORTS {
        NUMBER report_id PK
        NUMBER batch_id FK
    }
    FORECAST_METHODS {
        NUMBER method_id PK
        VARCHAR2 method_code UK
    }
    FORECAST_RUNS {
        NUMBER run_id PK
        NUMBER method_id FK
        NUMBER station_id FK
        NUMBER initiated_by_user_id FK
    }
    FORECASTS {
        NUMBER forecast_id PK
        NUMBER run_id FK
    }
    WATER_LEVEL_THRESHOLDS {
        NUMBER threshold_id PK
        NUMBER station_id FK
        NUMBER source_batch_id FK
        NUMBER configured_by_user_id FK
    }
    RISK_ALERTS {
        NUMBER alert_id PK
        NUMBER station_id FK
        NUMBER reading_id FK
        NUMBER forecast_id FK
        NUMBER resolved_by_user_id FK
    }
    AUDIT_LOG {
        NUMBER audit_id PK
        NUMBER user_id FK
    }

    APP_ROLES ||--o{ APP_USERS : role_id
    APP_USERS o|--o{ IMPORT_BATCHES : initiated_by_user_id
    APP_USERS o|--o{ FORECAST_RUNS : initiated_by_user_id
    APP_USERS o|--o{ WATER_LEVEL_THRESHOLDS : configured_by_user_id
    APP_USERS o|--o{ RISK_ALERTS : resolved_by_user_id
    APP_USERS o|--o{ AUDIT_LOG : user_id

    DATA_SOURCES ||--o{ IMPORT_BATCHES : source_id
    IMPORT_BATCHES ||--o{ STAGING_WATER_LEVELS : batch_id
    IMPORT_BATCHES ||--o{ WATER_LEVEL_READINGS : batch_id_source_id
    IMPORT_BATCHES ||--o{ REJECTED_RECORDS : batch_id
    IMPORT_BATCHES ||--o| IMPORT_REPORTS : batch_id
    IMPORT_BATCHES o|--o{ WATER_LEVEL_THRESHOLDS : source_batch_id

    STATIONS ||--o{ WATER_LEVEL_READINGS : station_id
    STATIONS ||--o{ FORECAST_RUNS : station_id
    STATIONS ||--o| WATER_LEVEL_THRESHOLDS : station_id
    STATIONS ||--o{ RISK_ALERTS : station_id

    FORECAST_METHODS ||--o{ FORECAST_RUNS : method_id
    FORECAST_RUNS ||--o{ FORECASTS : run_id

    WATER_LEVEL_READINGS o|--o| RISK_ALERTS : reading_id
    FORECASTS o|--o| RISK_ALERTS : forecast_id
```
