# Contextual Stochastic Optimization in Healthcare — Hospital Patient Flow

> **Course:** STQD6134 — Business Analytics
> **Assignment:** Video Submission II (20%)
> **Institution:** Universiti Kebangsaan Malaysia (UKM)
> **Supervisor:** Assoc. Prof. Dr. Zamira Hasanah Zamzuri

---

## Reference Article

> Ye, T., Cheng, S., Hijazi, A. & Van Hentenryck, P. (2025).
> *Contextual Stochastic Optimization for Omnichannel Multi-Courier Order Fulfillment Under Delivery Time Uncertainty.*
> **Manufacturing & Service Operations Management (M&SOM)**. Published 14 October 2025.

---

## Creative Application — Cross-Industry Translation

**"From Warehouse to Ward: Adapting CSO for Hospital Patient Flow"**

The logistics CSO framework (warehouse → courier → delivery time) maps directly to hospital patient routing (ED → ward → length of stay). Both domains share:

| Logistics | Healthcare |
|---|---|
| Order / SKU | Patient with clinical condition |
| Fulfillment option (warehouse + carrier) | Care pathway (ICU / HDU / General Ward) |
| Delivery time deviation | Length of Stay (LOS) deviation |
| Shipping fees + late penalties | Bed costs + overcrowding stress |
| Consolidating shipments (batching) | Cohorting (grouping infectious patients) |
| Missing counterfactual outcomes | Alternative ward placements never observed |

---

## Repository Structure

```
stqd6134-cso-hospital/
├── R/
│   └── hospital_cso_analysis.R    ← single script: simulation + Shiny app
├── data/
│   └── hospital_cso_data_R.csv    ← simulated dataset (5,000 patients)
├── docs/
│   ├── Academic_Analysis_Report.pdf
│   ├── Business_Analytic_2_Slide.pdf
│   ├── List_of_Reference.pdf
│   └── Team_Contribution_BA.pdf
└── README.md
```

---

## Simulated Dataset Variables

| Variable | Type | Description |
|---|---|---|
| `Patient_ID` | integer | Unique patient identifier |
| `Admission_Time` | datetime | Admission timestamp (3-hour intervals, 2025) |
| `Age` | integer | Patient age (18–95) |
| `Comorbidities` | integer | Number of comorbidities (0–5) |
| `Source` | character | Admission source: Emergency / Referral / Transfer |
| `Month` | integer | Month of admission (1–12) |
| `Is_Flu_Season` | integer | 1 if Jan/Feb/Dec, else 0 |
| `Severity_Score` | numeric | Clinical severity (1–10); 1.5% intentionally missing |
| `expected_mean` | numeric | Gamma distribution shape parameter for LOS |
| `Actual_LOS_Days` | numeric | Simulated length of stay (days); 2% extreme outliers |
| `is_outlier` | logical | TRUE for extreme LOS cases (readmissions, complications) |
| `is_missing` | logical | TRUE for missing Severity Scores |
| `Recommended_Ward` | character | CSO ward assignment decision |
| `CSO_Strategy` | character | C-SAA (cost-neutral) or C-RO (risk-averse) |

**5,000 rows · 14 columns · 83 missing Severity Scores · 99 LOS outliers**

---

## CSO Ward Assignment Logic

| Condition | Ward Assigned | CSO Rationale |
|---|---|---|
| `is.na(Severity_Score)` | Immediate Triage Required | Missing data → escalate for assessment |
| Severity ≥ 8 OR LOS > 14 | Specialized ICU | Tail risk exceeds safe threshold |
| Severity ≥ 6 | HDU (High Dependency) | Moderate risk; intermediate care |
| Severity ≥ 4 | General Ward | Standard pathway |
| Severity < 4 | Emergency Observation | Low risk; short stay expected |

**Strategy switch:** C-SAA during normal periods (minimise average cost); C-RO during flu season months 1, 2, 12 (minimise worst-case congestion).

---

## Shiny Dashboard Features

| Panel | What it shows |
|---|---|
| **ICU Needs** KPI | Count of patients requiring ICU (LOS>14 or Severity>8) |
| **Tail Risk** KPI | % of patients with LOS exceeding 14-day threshold |
| **Robustness** KPI | Model stability (mean vs median LOS alignment) |
| **Risk Loss Avoided** KPI | Estimated $savings vs greedy heuristic |
| **LOS Probability Density** | Full LOS distribution with mean + threshold lines |
| **Model Resilience** | Base Model vs CSO stability score distributions |
| **Optimization Table** | Ward decisions with patient count, avg/max LOS |
| **Ward Capacity Stress** | Real-time ICU/HDU/General/ER occupancy gauge |

**Interactive controls:** Flu intensity slider · Patient age slider · Admission source selector · CSO Strategy toggle (C-SAA / C-RO)

---

## How to Run

### Requirements
- R ≥ 4.1
- Packages: `tidyverse`, `lubridate`, `shiny`, `shinydashboard`, `ggplot2`, `dplyr`
  (auto-installed by the script)

### Steps

```r
# Part A only (data simulation + plots + export CSV)
setwd("path/to/stqd6134-cso-hospital")
source("R/hospital_cso_analysis.R")   # stops before shinyApp

# Full Shiny app
shiny::runApp("R/hospital_cso_analysis.R")
# Or open in RStudio → click "Run App"
```

---

## Fixes Applied to Original Script

| # | Issue | Fix |
|---|---|---|
| 1 | **Syntax error in `Severity_Score` mutate** — `if_else()` was incorrectly placed as a second argument to `round()` instead of being added to the expression | Fixed: moved `if_else(Source == "Emergency", 1.2, 0)` inside the sum |
| 2 | **Shiny `server` function defined inside `ui`** — server was indented as if it were part of the dashboardBody, making `shinyApp(ui, server)` fail with "server not found" | Fixed: server defined at top level, not nested |
| 3 | **Missing HDU ward** — original had only 3 wards; gap between General Ward and Specialized ICU is clinically unrealistic | Added "HDU (High Dependency)" for Severity 6–7 |
| 4 | **C-RO strategy had no effect on dashboard** — strategy selector existed but was not wired to any reactive logic | Added `is_cro` flag that adjusts robustness KPI colour, model resilience mean, and capacity stress cap |
| 5 | **`install.packages()` called inline** | Replaced with safe `if (!requireNamespace(...))` pattern |
| 6 | **`size` deprecated in `geom_vline()`** | Replaced with `linewidth` (ggplot2 ≥ 3.4) |
| 7 | **Gauge plot missing HDU** | Added 4th bar for HDU alongside ICU, General, ER |
| 8 | **No `CSO_Strategy` column in exported CSV** | Added `CSO_Strategy` column to exported data |

---

## Expert Interview Validation

A LinkedIn interview was conducted with **Norainy Preemamilla Binti Narayanan**, Bed Board and Patient Liaison Assistant, to validate the healthcare application:

- **Q1 (Admission delays):** Insurance approval and room availability are the primary causes — validating the need for capacity-constraint modelling
- **Q2 (LOS probabilistically):** LOS is currently treated deterministically ("Condition X = 3 days") — confirming the gap that CSO's full distribution approach fills
- **Q3 (Decision support):** A system for expected discharge exists, but no tool monitors inter-ward transfers — a direct use case for the CSO routing layer

---

## Team Contributions

| Member | Role |
|---|---|
| Suhaimi (P165962) | Lead, article selection, Part 2 animation & slide design |
| Nizam (P160404) | Coordinator, references, Part 1 presentation |
| Mohammed (P161592) | Part 1 lead, report writing, slide design |
| Fakhrullah (P154625) | Video compilation, references, Part 2 presentation |
| Dong Qianqi (P161798) | Part 1 writing & slides |
| Shujah (P154643) | Part 1 discussion |
| Zhang Ruixuan (P165398) | Dataset, R code & Shiny dashboard, Part 2 slides/presentation |
| **Shhab (P166175)** | **Expert questionnaire design, expert interview (LinkedIn), Part 2 discussion** |

---

## New Skills Demonstrated

| Skill | Tool / Method |
|---|---|
| **Shiny dashboard development** | `shiny` + `shinydashboard` — reactive KPIs, multi-panel layout |
| **Healthcare operations modelling** | Gamma-distributed LOS simulation, clinical severity scoring |
| **Cross-industry framework translation** | Mapping logistics CSO concepts to patient routing decisions |
| **Stochastic data simulation** | `rgamma()`, outlier injection, missing data generation |
| **Robust vs risk-neutral strategies** | C-SAA vs C-RO toggle wired to reactive dashboard outputs |
| **Primary research / expert interview** | LinkedIn outreach to hospital bed management professional |
| **Academic paper analysis** | Critical evaluation of M&SOM research methodology |
