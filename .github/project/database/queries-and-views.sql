/**
 * EU AI Act Toolkit — Audit Views & Quarterly Governance Queries
 *
 * Companion SQL file to `evidence-pack-schema.sql` (SQLite-compatible).
 * Provides reusable audit views and analytical queries for preparing the
 * quarterly management review (`quarterly-ai-review-agenda.md`) and exporting
 * an internal Evidence Pack.
 *
 * DISCLAIMER: This file is an optional internal documentation aid for SMEs.
 * It does not constitute legal advice and does not guarantee compliance.
 */

-- ============================================================================
-- 1. AUDIT VIEWS
-- ============================================================================

-- High-risk or escalated AI systems with owner, compliance/review status,
-- and most recent screening details.
CREATE VIEW IF NOT EXISTS v_high_risk_systems AS
WITH latest_screenings AS (
  SELECT rs.*
  FROM risk_screenings rs
  INNER JOIN (
    SELECT ai_system_id, MAX(screening_date) AS max_date, MAX(id) AS max_id
    FROM risk_screenings
    GROUP BY ai_system_id
  ) latest
    ON rs.ai_system_id = latest.ai_system_id
   AND rs.screening_date = latest.max_date
   AND rs.id = latest.max_id
)
SELECT
  s.id AS ai_system_id,
  s.name AS system_name,
  s.category,
  s.vendor,
  s.owner,
  s.review_status,
  s.last_reviewed_date,
  ls.screening_date AS last_screening_date,
  ls.data_risk,
  ls.oversight_risk,
  ls.vendor_clarity,
  COALESCE(ls.escalation_recommended, 0) AS escalation_recommended,
  ls.escalation_reason
FROM ai_systems s
LEFT JOIN latest_screenings ls
  ON ls.ai_system_id = s.id
WHERE ls.data_risk = 'high'
   OR ls.oversight_risk = 'high'
   OR COALESCE(ls.escalation_recommended, 0) = 1
   OR s.review_status = 'escalated';

-- AI systems and third-party vendors with missing or overdue periodic reviews.
-- Default thresholds: 90 days (quarterly) for AI systems, 180 days for vendors.
CREATE VIEW IF NOT EXISTS v_overdue_reviews AS
SELECT
  'ai_system' AS entity_type,
  s.id AS entity_id,
  s.name AS entity_name,
  COALESCE(s.owner, 'unassigned') AS owner_or_contact,
  s.review_status,
  s.last_reviewed_date AS last_review_date,
  CASE
    WHEN s.last_reviewed_date IS NULL THEN NULL
    ELSE CAST(julianday('now') - julianday(s.last_reviewed_date) AS INTEGER)
  END AS days_since_review,
  CASE
    WHEN s.last_reviewed_date IS NULL THEN 'never_reviewed'
    WHEN date(s.last_reviewed_date) < date('now', '-90 days') THEN 'quarterly_review_overdue'
    ELSE 'pending_status'
  END AS overdue_reason
FROM ai_systems s
WHERE s.last_reviewed_date IS NULL
   OR date(s.last_reviewed_date) < date('now', '-90 days')
   OR s.review_status = 'pending'

UNION ALL

SELECT
  'vendor' AS entity_type,
  v.id AS entity_id,
  v.name AS entity_name,
  COALESCE(v.support_contact, 'unassigned') AS owner_or_contact,
  v.review_status,
  v.last_assessment_date AS last_review_date,
  CASE
    WHEN v.last_assessment_date IS NULL THEN NULL
    ELSE CAST(julianday('now') - julianday(v.last_assessment_date) AS INTEGER)
  END AS days_since_review,
  CASE
    WHEN v.last_assessment_date IS NULL THEN 'never_assessed'
    WHEN date(v.last_assessment_date) < date('now', '-180 days') THEN 'semi_annual_assessment_overdue'
    WHEN v.renewal_date IS NOT NULL AND date(v.renewal_date) <= date('now', '+30 days') THEN 'renewal_review_due'
    ELSE 'pending_status'
  END AS overdue_reason
FROM vendors v
WHERE v.last_assessment_date IS NULL
   OR date(v.last_assessment_date) < date('now', '-180 days')
   OR v.review_status = 'pending'
   OR (v.renewal_date IS NOT NULL AND date(v.renewal_date) <= date('now', '+30 days'));

-- Open (unresolved) incidents grouped by severity and escalation status.
CREATE VIEW IF NOT EXISTS v_open_incidents AS
SELECT
  COALESCE(i.severity, 'unspecified') AS severity,
  CASE
    WHEN i.category = 'escalation'
      OR s.review_status = 'escalated'
      OR EXISTS (
        SELECT 1
        FROM risk_screenings rs
        WHERE rs.ai_system_id = i.ai_system_id
          AND rs.escalation_recommended = 1
      )
    THEN 'escalated'
    ELSE 'standard'
  END AS escalation_status,
  COUNT(*) AS open_incident_count,
  MIN(i.incident_date) AS oldest_incident_date,
  MAX(i.incident_date) AS latest_incident_date,
  GROUP_CONCAT(DISTINCT COALESCE(s.name, 'Unlinked System')) AS affected_systems
FROM incidents i
LEFT JOIN ai_systems s
  ON s.id = i.ai_system_id
WHERE i.resolved_date IS NULL
   OR TRIM(i.resolved_date) = ''
GROUP BY
  COALESCE(i.severity, 'unspecified'),
  escalation_status;

-- ============================================================================
-- 2. ANALYTICAL QUERIES FOR QUARTERLY REVIEW & EVIDENCE PACK EXPORT
-- ============================================================================

-- Query A: Risk category summary across registered AI systems
-- Useful for quarterly-ai-review-agenda.md (Portfolio & Risk Overview)
SELECT
  COALESCE(s.category, 'uncategorised') AS system_category,
  COUNT(DISTINCT s.id) AS total_systems,
  SUM(CASE WHEN s.review_status = 'completed' THEN 1 ELSE 0 END) AS review_completed,
  SUM(CASE WHEN s.review_status = 'escalated' THEN 1 ELSE 0 END) AS review_escalated,
  SUM(CASE WHEN ls.data_risk = 'high' THEN 1 ELSE 0 END) AS high_data_risk_count,
  SUM(CASE WHEN ls.oversight_risk = 'high' THEN 1 ELSE 0 END) AS high_oversight_risk_count
FROM ai_systems s
LEFT JOIN risk_screenings ls
  ON ls.id = (
    SELECT rs.id
    FROM risk_screenings rs
    WHERE rs.ai_system_id = s.id
    ORDER BY rs.screening_date DESC, rs.id DESC
    LIMIT 1
  )
GROUP BY COALESCE(s.category, 'uncategorised')
ORDER BY total_systems DESC, system_category ASC;

-- Query B: AI literacy training completion statistics
-- Useful for tracking EU AI Act Article 4 AI literacy readiness
SELECT
  COALESCE(training_type, 'other') AS training_type,
  COUNT(*) AS total_records,
  SUM(CASE WHEN completion_status = 'completed' THEN 1 ELSE 0 END) AS completed_count,
  SUM(CASE WHEN completion_status = 'in_progress' THEN 1 ELSE 0 END) AS in_progress_count,
  SUM(CASE WHEN completion_status = 'pending' THEN 1 ELSE 0 END) AS pending_count,
  ROUND(
    100.0 * SUM(CASE WHEN completion_status = 'completed' THEN 1 ELSE 0 END) / COUNT(*),
    1
  ) AS completion_rate_pct
FROM ai_literacy_records
GROUP BY COALESCE(training_type, 'other')
ORDER BY total_records DESC;

-- Query C: Vendor assessment & DPA coverage summary
-- Useful for vendor governance section of the Evidence Pack
SELECT
  v.review_status,
  COUNT(DISTINCT v.id) AS vendor_count,
  SUM(CASE WHEN v.dpa_in_place = 1 THEN 1 ELSE 0 END) AS dpa_in_place_count,
  SUM(CASE WHEN vr.escalation_required = 1 THEN 1 ELSE 0 END) AS escalation_flagged_count,
  SUM(CASE WHEN vr.human_override_capability = 0 THEN 1 ELSE 0 END) AS no_human_override_count
FROM vendors v
LEFT JOIN vendor_reviews vr
  ON vr.id = (
    SELECT r.id
    FROM vendor_reviews r
    WHERE r.vendor_id = v.id
    ORDER BY r.review_date DESC, r.id DESC
    LIMIT 1
  )
GROUP BY v.review_status
ORDER BY vendor_count DESC;

-- Query D: Evidence Pack completeness gaps (systems missing owner or screening)
SELECT
  s.id AS ai_system_id,
  s.name AS system_name,
  CASE WHEN s.owner IS NULL OR TRIM(s.owner) = '' THEN 'missing_owner' ELSE 'ok' END AS owner_check,
  CASE WHEN s.last_reviewed_date IS NULL THEN 'missing_review_date' ELSE 'ok' END AS review_date_check,
  CASE
    WHEN NOT EXISTS (SELECT 1 FROM risk_screenings rs WHERE rs.ai_system_id = s.id)
    THEN 'missing_risk_screening'
    ELSE 'ok'
  END AS screening_check
FROM ai_systems s
WHERE s.owner IS NULL
   OR TRIM(s.owner) = ''
   OR s.last_reviewed_date IS NULL
   OR NOT EXISTS (SELECT 1 FROM risk_screenings rs WHERE rs.ai_system_id = s.id)
ORDER BY s.name ASC;
