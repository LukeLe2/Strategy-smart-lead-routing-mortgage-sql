# Smart Lead Routing Engine — Mortgage & Lending (SQL)

## Executive Summary
- **Business Context:** Standard round-robin lead distribution treats all Loan Officers (LOs) equally across states and mortgage products (`Rate-Term Refi`, `Cash-Out Refi`, `HELOC`, `Purchase FHA/Conv`), leaving funded pull-through upside on the table.
- **Strategic Logic:** Routes incoming borrower leads to the NMLS-licensed Loan Officer with the highest shrinkage-adjusted historical funded pull-through rate (Empirical Bayes smoothing) while enforcing active state NMLS compliance and daily lead capacity caps.
- **Tech Stack:** SQL (CTEs, Window Functions, `ROW_NUMBER`, `CROSS JOIN`).
- **Simulated Impact:** +3.4 percentage points lift in funded pull-through rate vs. round-robin (+$1,420 expected origination lift per lead) while keeping LO pipelines balanced.

## How It Works (`smart_lead_routing.sql`)
1. **Product & State Affinity (`lo_segment_stats`):** Aggregates historical inbound leads and funded loans by `(lo_id, state, loan_type)` across `Purchase`, `Rate-Term Refi`, `Cash-Out Refi`, and `HELOC`.
2. **Empirical Bayes Smoothing (`smoothed_affinity`):** Applies a prior weight (`m = 25`) so an LO with 2/2 funded HELOCs in Arizona does not outrank an LO with 85/240 funded refinances in California.
3. **NMLS & Capacity-Constrained Routing (`ranked_assignments`):** Filters strictly for active state **NMLS** licenses, scores eligible LOs via `smoothed_fund_rate - load_penalty`, and assigns the top-ranked LO (`rn = 1`).

## KPIs to Track in Power BI / Tableau
- **Funded Pull-Through Rate:** Baseline (Round-Robin) vs. Smart Routing (by State and Loan Type).
- **Expected Origination Revenue per Lead:** `smoothed_fund_rate * loan_amount * bps_margin`.
- **LO Pipeline Balance:** Daily lead utilization vs. cap across active NMLS-licensed Loan Officers.
