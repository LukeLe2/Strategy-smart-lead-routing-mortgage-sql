-- ============================================================================
-- SMART LEAD ROUTING ENGINE — US MORTGAGE & LENDING (SQL)
-- Objective: Route incoming borrower leads (Purchase, Rate-Term Refi,
--            Cash-Out Refi, HELOC) to top-funding NMLS-licensed Loan Officers
--            using Empirical Bayes smoothing + daily capacity guardrails.
-- ============================================================================

WITH global_prior AS (
    -- Baseline funded pull-through rate across all historical mortgage leads
    SELECT AVG(is_funded * 1.0) AS prior_fund_rate
    FROM historical_loans
),

lo_segment_stats AS (
    -- Historical funded performance per Loan Officer, State, and Loan Product
    SELECT
        lo_id,
        state,
        loan_type, -- e.g. 'Rate-Term Refi', 'Cash-Out Refi', 'HELOC', 'Purchase (FHA)'
        COUNT(*) AS total_leads,
        SUM(is_funded) AS funded_loans
    FROM historical_loans
    GROUP BY lo_id, state, loan_type
),

smoothed_affinity AS (
    -- Empirical Bayes smoothing (prior weight = 25 leads) to prevent low-volume noise
    SELECT
        s.lo_id,
        s.state,
        s.loan_type,
        s.total_leads,
        s.funded_loans,
        ROUND(
            (s.funded_loans + 25.0 * g.prior_fund_rate) / (s.total_leads + 25.0),
            4
        ) AS smoothed_fund_rate
    FROM lo_segment_stats s
    CROSS JOIN global_prior g
),

candidate_matches AS (
    -- Match incoming leads with NMLS-licensed Loan Officers under daily lead cap
    SELECT
        l.lead_id,
        l.state,
        l.loan_type,
        l.loan_amount,
        l.est_origination_rev,
        lo.lo_id,
        lo.nmls_id,
        lo.current_daily_leads,
        lo.max_daily_cap,
        COALESCE(a.smoothed_fund_rate, g.prior_fund_rate) AS expected_fund_rate,
        -- Score = smoothed pull-through minus quadratic load penalty
        COALESCE(a.smoothed_fund_rate, g.prior_fund_rate)
            - 0.04 * POWER((lo.current_daily_leads * 1.0 / lo.max_daily_cap), 2) AS routing_score
    FROM incoming_leads l
    CROSS JOIN global_prior g
    JOIN licensed_loan_officers lo
        ON lo.licensed_state = l.state
       AND lo.nmls_status = 'ACTIVE'
       AND lo.current_daily_leads < lo.max_daily_cap
    LEFT JOIN smoothed_affinity a
        ON a.lo_id = lo.lo_id
       AND a.state = l.state
       AND a.loan_type = l.loan_type
),

ranked_assignments AS (
    -- Select highest-scoring NMLS-eligible Loan Officer per incoming lead
    SELECT
        lead_id,
        state,
        loan_type,
        loan_amount,
        lo_id AS assigned_lo_id,
        nmls_id,
        ROUND(expected_fund_rate, 4) AS expected_fund_rate,
        ROUND(expected_fund_rate * est_origination_rev, 2) AS expected_origination_rev,
        ROW_NUMBER() OVER (
            PARTITION BY lead_id
            ORDER BY routing_score DESC, current_daily_leads ASC
        ) AS rn
    FROM candidate_matches
)

SELECT
    lead_id,
    state,
    loan_type,
    loan_amount,
    assigned_lo_id,
    nmls_id,
    expected_fund_rate,
    expected_origination_rev
FROM ranked_assignments
WHERE rn = 1
ORDER BY expected_origination_rev DESC;
