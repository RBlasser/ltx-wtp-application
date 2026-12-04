-- =========================================================================================
-- ESQUEMA DE BASE DE DATOS DEDICADA: LATINEX DATA HUB WTP STANDALONE APP
-- =========================================================================================
-- IMPORTANTE:
-- Esta aplicación es completamente INDEPENDIENTE del portal oficial y NO interactúa ni
-- escribe en 'cm-db'. Posee su propio motor persistente (PostgreSQL o SQLite) para almacenar
-- de forma segura y estructurada todas las respuestas de la evaluación de precios (WTP).
-- =========================================================================================

-- 1. Tabla de Sesiones y Control de Acceso por Token Único (Standalone Auth / Tokens)
CREATE TABLE IF NOT EXISTS wtp_survey_sessions (
    session_id VARCHAR(64) PRIMARY KEY,
    institution_alias VARCHAR(100) NOT NULL, -- Identificador neutral (ej. 'Entidad #1', 'Puesto de Bolsa A')
    market_segment VARCHAR(50) NOT NULL,    -- 'Puesto de Bolsa', 'Banco Comercial', 'Wealth Management', etc.
    invitation_token VARCHAR(128) UNIQUE NOT NULL,
    respondent_role_category VARCHAR(50),   -- 'Decisor de Negocio / Mesa', 'Decisor Técnico / TI'
    is_completed BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    completed_at TIMESTAMP WITH TIME ZONE
);

-- 2. Tabla Principal de Respuestas de Sensibilidad de Precios (Van Westendorp + NMS)
CREATE TABLE IF NOT EXISTS wtp_survey_responses (
    response_id VARCHAR(64) PRIMARY KEY,
    session_id VARCHAR(64) NOT NULL REFERENCES wtp_survey_sessions(session_id) ON DELETE CASCADE,
    
    -- Metadatos de la Evaluación
    institution_alias VARCHAR(100) NOT NULL,
    market_segment VARCHAR(50) NOT NULL,
    respondent_role_category VARCHAR(50) NOT NULL,
    package_code_evaluated VARCHAR(50) NOT NULL,
    
    -- Parámetros de Esfuerzo Operativo y Valor Intrínseco
    manual_hours_per_month NUMERIC(6, 2) NOT NULL DEFAULT 46.0,
    evaluated_intrinsic_value_usd NUMERIC(10, 2) NOT NULL DEFAULT 1415.0,
    
    -- Los 4 Umbrales de Precio de Van Westendorp (USD / mes)
    price_too_cheap NUMERIC(10, 2) NOT NULL,
    price_cheap NUMERIC(10, 2) NOT NULL,
    price_expensive NUMERIC(10, 2) NOT NULL,
    price_too_expensive NUMERIC(10, 2) NOT NULL,
    
    -- Calibración de Probabilidad de Compra (Extensión Newton-Miller-Smith 1..5)
    nms_score_cheap SMALLINT NOT NULL CHECK (nms_score_cheap BETWEEN 1 AND 5),
    nms_score_expensive SMALLINT NOT NULL CHECK (nms_score_expensive BETWEEN 1 AND 5),
    
    -- Interés en Servicios Complementarios (Almacenado como JSON para extensibilidad)
    -- Ej: [{"service_id": "srv_aws_s3_hechos_relevantes", "setup_usd": 500, "monthly_usd": 100}]
    selected_complementary_services JSONB,
    
    -- Notas cualitativas y observaciones
    qualitative_notes TEXT,
    
    -- Timestamps de Auditoría
    submitted_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP,
    
    -- REGLA DE INTEGRIDAD MATEMÁTICA ESTRICTA (VAN WESTENDORP)
    -- Garantiza en el motor de base de datos que jamás existan datos con inconsistencias lógicas
    CONSTRAINT chk_strict_van_westendorp_inequality CHECK (
        price_too_cheap > 0 AND
        price_too_cheap < price_cheap AND
        price_cheap < price_expensive AND
        price_expensive < price_too_expensive
    )
);

-- 3. Catálogo de Servicios Complementarios Configurados
CREATE TABLE IF NOT EXISTS wtp_complementary_services_catalog (
    service_id VARCHAR(50) PRIMARY KEY,
    service_code VARCHAR(30) UNIQUE NOT NULL,
    service_name VARCHAR(150) NOT NULL,
    setup_fee_usd NUMERIC(10, 2) NOT NULL DEFAULT 0.0,
    monthly_fee_usd NUMERIC(10, 2) NOT NULL DEFAULT 0.0,
    is_active BOOLEAN DEFAULT TRUE,
    description TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Inserción inicial del catálogo oficial de los 15 servicios y componentes complementarios (Sub-entregable D1.2)
INSERT INTO wtp_complementary_services_catalog (service_id, service_code, service_name, setup_fee_usd, monthly_fee_usd, is_active, description)
VALUES 
    ('srv_whk_01', 'SRV-WHK-01', 'Webhooks de Datos de Mercado (HMAC)', 0.00, 150.00, TRUE, 'Emisión de eventos HTTP firmados (HMAC-SHA256) ante hitos de mercado (cierres, trades, estados, Hechos Relevantes) para evitar polling. Incluido sin costo adicional en Tier Enterprise.'),
    ('srv_whk_02', 'SRV-WHK-02', 'Conectores No-Code (Teams/Slack/n8n/Power Automate)', 350.00, 0.00, TRUE, 'Plantillas JSON preconfiguradas para conectar los Webhooks de Latinex a canales corporativos y flujos sin programar. Incluye 4 plantillas estándar y 2 hrs de configuración.'),
    ('srv_whk_03', 'SRV-WHK-03', 'Radar de Watchlist (Webhook filtrado)', 450.00, 100.00, TRUE, 'Suscripción de notificaciones Webhook filtrada únicamente por una lista acotada de emisores o símbolos en cartera.'),
    ('srv_e2e_01', 'SRV-E2E-01', 'Conector Docker Ingesta Directa a BD', 1200.00, 150.00, TRUE, 'Contenedor CronJob que extrae datos de la API /v1 y los persiste directo en PostgreSQL, SQL Server u Oracle sin archivos planos.'),
    ('srv_cmp_01', 'SRV-CMP-01', 'Cliente Python (latinex-datahub-py)', 450.00, 0.00, TRUE, 'Librería ligera que encapsula OAuth2 Keycloak, renovación automática de JWT y paginación por cursor hacia pandas. Incluido sin costo adicional en Tier Enterprise.'),
    ('srv_cmp_02', 'SRV-CMP-02', 'SDKs Auto-generados OAS 3.1 (Python/TS/Java)', 300.00, 0.00, TRUE, 'Paquetes cliente tipados generados automáticamente desde /v1/api-docs para acelerar integraciones corporativas ($0.00 descarga en Portal; $300.00 con arranque asistido).'),
    ('srv_cmp_03', 'SRV-CMP-03', 'Colección Postman / Bruno Auto-Auth', 0.00, 0.00, TRUE, 'Workspace importable con los 9 endpoints /v1 y script de renovación automática del JWT mediante variables locales.'),
    ('srv_cmp_04', 'SRV-CMP-04', 'Servidor MCP Ligero (IA)', 500.00, 0.00, TRUE, 'Conector de solo lectura que expone la API /v1 como herramientas seguras para asistentes de IA (Claude, Cursor, Copilot).'),
    ('srv_bi_01', 'SRV-BI-01', 'Plantilla Power BI (.pbit) con OAuth2', 750.00, 100.00, TRUE, 'Plantilla de tableros de precios, volumen y cupones conectada vía inicio de sesión organizacional OAuth2 (cero secretos en archivo).'),
    ('srv_bi_02', 'SRV-BI-02', 'Conector Excel Seguro (Credential Mgr / OAuth2)', 650.00, 0.00, TRUE, 'Módulo Power Query para Excel con credenciales protegidas en Windows Credential Manager u OAuth2, sin hardcoding en .xlsx.'),
    ('srv_wl_01', 'SRV-WL-01', 'Tablero Web White-Label (Docker Cerrado)', 1800.00, 250.00, TRUE, 'Aplicación web en contenedor cerrado con buscador de emisiones, precios y ofertas, personalizable en logo y paleta de marca.'),
    ('srv_sow_01', 'SRV-SOW-01', 'Consultoría Quick-Start API (SOW 12 hrs)', 1200.00, 0.00, TRUE, 'Acompañamiento técnico acotado para conectar sistemas internos con /v1 (OAuth2 M2M, cursor, 429 y pruebas UAT).'),
    ('srv_sow_02', 'SRV-SOW-02', 'Consultoría Arquitectura Event-Driven (10 hrs)', 1100.00, 0.00, TRUE, 'Asesoría técnica para diseñar el receptor seguro de Webhooks en el cliente (firma HMAC, cola asíncrona e idempotencia).'),
    ('srv_cap_01', 'SRV-CAP-01', 'Taller Técnico TI (4 hrs)', 950.00, 0.00, TRUE, 'Sesión práctica para desarrolladores sobre OAS 3.1, Keycloak M2M, paginación por cursor, Webhooks HMAC y /mi-consumo.'),
    ('srv_cap_02', 'SRV-CAP-02', 'Taller Práctico Negocio / Mesa (4 hrs)', 950.00, 0.00, TRUE, 'Sesión sin programación para analistas sobre /discovery, Power BI por OAuth2, alertas Teams/Slack y consultas vía MCP.')
ON CONFLICT (service_id) DO NOTHING;

-- 4. Tabla de Snapshots Analíticos del Modelo (Para Historial del Super Admin)
CREATE TABLE IF NOT EXISTS wtp_pricing_analysis_snapshots (
    snapshot_id VARCHAR(64) PRIMARY KEY,
    sample_size INT NOT NULL,
    calculated_pmc NUMERIC(10, 2) NOT NULL, -- Point of Marginal Cheapness (Límite Inferior RAP)
    calculated_opp NUMERIC(10, 2) NOT NULL, -- Optimal Price Point
    calculated_ipp NUMERIC(10, 2) NOT NULL, -- Indifference Price Point
    calculated_pme NUMERIC(10, 2) NOT NULL, -- Point of Marginal Expensiveness (Límite Superior RAP)
    optimal_revenue_price NUMERIC(10, 2) NOT NULL, -- Precio que maximiza el MRR bajo NMS
    expected_mrr_sample NUMERIC(12, 2) NOT NULL,
    snapshot_data JSONB NOT NULL, -- Curvas completas y grilla de precios en formato JSON
    generated_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Índices de Consulta Rápida
CREATE INDEX IF NOT EXISTS idx_wtp_responses_segment ON wtp_survey_responses(market_segment);
CREATE INDEX IF NOT EXISTS idx_wtp_responses_submitted ON wtp_survey_responses(submitted_at);
