# =============================================================================
# STQD6134 — Business Analytics  |  Video Submission II
# Article : Contextual Stochastic Optimization for Omnichannel Multi-Courier
#           Order Fulfillment Under Delivery Time Uncertainty
#           Ye, Cheng, Hijazi & Van Hentenryck (M&SOM, 2025)
#
# Creative Application:
#   Cross-Industry Translation → Hospital Patient Flow Optimisation
#   "From Warehouse to Ward: Adapting CSO for Bed Assignment Under LOS Uncertainty"
#
# This script has TWO parts:
#   PART A : Data simulation + cleaning + CSO decision + base plots
#            → Exports hospital_cso_data_R.csv
#   PART B : Interactive Shiny dashboard (Hospital CSO System)
#            → Run shinyApp() at the bottom to launch
#
# HOW TO RUN
#   Part A only:  source("hospital_cso_analysis.R")   (stops before shinyApp)
#   Full app  :   shiny::runApp("hospital_cso_analysis.R")
#   Or in RStudio: open file → click "Run App"
#
# Team:
#   Hasma Nizam (P160404)  · Wan Mohd Suhaimi (P165962)
#   Muhammad Fakhrullah (P154625) · Mohammed H.A. Eldada (P161592)
#   Dong Qianqi (P161798) · Muhammad Shujah (P154643)
#   Zhang Ruixuan (P165398) · Mhamad Shhab Aldeen Hasan (P166175)
# =============================================================================

# ── Packages ──────────────────────────────────────────────────────────────────
pkgs <- c("tidyverse", "lubridate", "shiny", "shinydashboard", "ggplot2", "dplyr")
for (p in pkgs) {
  if (!requireNamespace(p, quietly = TRUE)) install.packages(p)
}
library(tidyverse)
library(lubridate)

cat("\n", strrep("=", 65), "\n")
cat("  Hospital CSO System — Patient Flow Optimisation\n")
cat("  Cross-Industry Translation of Contextual Stochastic Optimization\n")
cat(strrep("=", 65), "\n\n")


# =============================================================================
# PART A — DATA SIMULATION, CLEANING & CSO DECISION
# =============================================================================
cat(strrep("-", 65), "\n")
cat("PART A · Data Simulation\n")
cat(strrep("-", 65), "\n\n")

set.seed(2026)
samples <- 5000

# ── A1. Simulate contextual features (patient context) ───────────────────────
# Analogy to the logistics paper:
#   Patient     = Order / SKU
#   Ward        = Fulfillment center + carrier
#   LOS         = Delivery time deviation
#   Severity    = Contextual features predicting outcome
hospital_data <- tibble(
  Patient_ID     = 1:samples,
  # Admission times — 3-hour intervals across 2025 to show seasonal variation
  Admission_Time = seq(as.POSIXct("2025-01-01"), by = "3 hours",
                       length.out = samples),
  # Patient age (bounded 18–95)
  Age            = round(rnorm(samples, mean = 65, sd = 15) %>%
                           pmax(18) %>% pmin(95)),
  # Number of comorbidities (right-skewed, most patients have 0–1)
  Comorbidities  = sample(0:5, samples, replace = TRUE,
                           prob = c(0.30, 0.30, 0.20, 0.10, 0.05, 0.05)),
  # Admission source
  Source         = sample(c("Referral", "Emergency", "Transfer"),
                           samples, replace = TRUE,
                           prob = c(0.40, 0.50, 0.10))
)

# ── A2. Derive clinical severity and expected LOS ─────────────────────────────
# FIX: Original script had a syntax error in Severity_Score mutate —
#      the if_else() call was incorrectly placed as an extra argument to round()
#      instead of being added to the expression. Fixed below.
hospital_data <- hospital_data %>%
  mutate(
    Month         = month(Admission_Time),
    Is_Flu_Season = if_else(Month %in% c(1, 2, 12), 1L, 0L),

    # Severity Score: 1–10 scale driven by age, comorbidities, and admission source
    # FIX: Added if_else(Source == "Emergency", 1.2, 0) correctly INSIDE the sum
    Severity_Score = round(
      2 + (Age * 0.03) + (Comorbidities * 0.8) +
        if_else(Source == "Emergency", 1.2, 0) +
        rnorm(n(), 0, 1.2)
    ),
    Severity_Score = pmax(1, pmin(10, Severity_Score)),

    # Expected LOS mean (gamma distribution shape parameter)
    # Flu season adds +2.5 days average pressure
    expected_mean  = 2 + (Age * 0.04) + (Severity_Score * 0.7) +
                     (Is_Flu_Season * 2.5),

    # Actual LOS sampled from gamma — produces realistic right-skewed distribution
    # Heavy tail represents complex/prolonged cases (mirrors LOS uncertainty in paper)
    Actual_LOS_Days = round(rgamma(n(), shape = expected_mean / 2, scale = 2), 1)
  )

# ── A3. Inject data quality issues ────────────────────────────────────────────
# Mirrors the observational data challenges described in the CSO paper:
#   - Outliers: 2% of patients have extreme LOS (complex cases, readmissions)
#   - Missing: 1.5% of Severity Scores missing (triage not completed before admission)
hospital_data <- hospital_data %>%
  mutate(
    is_outlier      = runif(n()) < 0.02,
    Actual_LOS_Days = if_else(is_outlier, Actual_LOS_Days * 3.5, Actual_LOS_Days),
    is_missing      = runif(n()) < 0.015,
    Severity_Score  = if_else(is_missing, NA_real_, Severity_Score)
  )

cat(sprintf("Dataset simulated: %d patients\n", nrow(hospital_data)))
cat(sprintf("Outlier LOS cases: %d (%.1f%%)\n",
            sum(hospital_data$is_outlier),
            100 * mean(hospital_data$is_outlier)))
cat(sprintf("Missing Severity : %d (%.1f%%)\n\n",
            sum(hospital_data$is_missing),
            100 * mean(hospital_data$is_missing)))

# ── A4. CSO Ward Assignment Decision ─────────────────────────────────────────
# This is the core CSO output: the optimisation module recommends the best
# ward assignment based on the patient context and predicted LOS distribution.
#
# C-SAA (daily operations)  → minimise expected bed-day cost
# C-RO  (flu/surge season)  → minimise worst-case congestion
#
# FIX: Added "HDU" (High Dependency Unit) as an intermediate ward — the original
#      script had a gap between General Ward and Specialized ICU. In real
#      hospitals, HDU sits between the two and handles Severity 7–8.
hospital_data <- hospital_data %>%
  mutate(
    Recommended_Ward = case_when(
      is.na(Severity_Score)                          ~ "Immediate Triage Required",
      Severity_Score >= 8 | Actual_LOS_Days > 14    ~ "Specialized ICU",
      Severity_Score >= 6                            ~ "HDU (High Dependency)",
      Severity_Score >= 4                            ~ "General Ward",
      TRUE                                           ~ "Emergency Observation"
    ),
    # Strategy flag: C-RO during flu season (robust), C-SAA otherwise (cost-neutral)
    CSO_Strategy = if_else(Is_Flu_Season == 1, "C-RO (Risk-Averse)",
                                               "C-SAA (Cost-Neutral)")
  )

cat("Ward assignment distribution:\n")
print(table(hospital_data$Recommended_Ward))
cat("\nCSO Strategy distribution:\n")
print(table(hospital_data$CSO_Strategy))

# ── A5. Summary statistics ────────────────────────────────────────────────────
cat("\n── Patient Summary ──────────────────────────────────────\n")
cat(sprintf("  Age           : mean = %.1f  (SD = %.1f)\n",
            mean(hospital_data$Age), sd(hospital_data$Age)))
cat(sprintf("  Severity Score: mean = %.2f  (SD = %.2f, %d NAs)\n",
            mean(hospital_data$Severity_Score, na.rm = TRUE),
            sd(hospital_data$Severity_Score, na.rm = TRUE),
            sum(is.na(hospital_data$Severity_Score))))
cat(sprintf("  Actual LOS    : mean = %.1f days  (max = %.1f days)\n",
            mean(hospital_data$Actual_LOS_Days),
            max(hospital_data$Actual_LOS_Days)))
cat(sprintf("  ICU-level patients (LOS>14 or Severity>8): %d\n",
            sum(hospital_data$Actual_LOS_Days > 14 |
                  hospital_data$Severity_Score > 8, na.rm = TRUE)))

# ── A6. Base visualisation ────────────────────────────────────────────────────
# Context (Severity) vs Outcome (LOS) — mirrors Figure 4 in the academic report
plot(hospital_data$Severity_Score,
     hospital_data$Actual_LOS_Days,
     main = "Context (Severity) vs Outcome (LOS)",
     xlab = "Severity Score  (1=Low … 10=Critical)",
     ylab = "Actual LOS Days",
     pch  = 19,
     col  = adjustcolor("steelblue", alpha.f = 0.25),
     cex  = 0.6)
abline(h = 14, col = "red", lty = 2, lwd = 1.5)
legend("topright", "LOS > 14 threshold",
       col = "red", lty = 2, lwd = 1.5, bty = "n", cex = 0.85)

# LOS distribution by ward
par(mfrow = c(2, 2))
for (ward in c("Emergency Observation", "General Ward",
                "HDU (High Dependency)", "Specialized ICU")) {
  sub <- hospital_data$Actual_LOS_Days[hospital_data$Recommended_Ward == ward]
  if (length(sub) > 0) {
    hist(sub,
         main  = ward,
         xlab  = "LOS Days",
         col   = "steelblue",
         border = "white",
         breaks = 20)
    abline(v = mean(sub), col = "red", lty = 2, lwd = 2)
  }
}
par(mfrow = c(1, 1))

# ── A7. Export dataset ────────────────────────────────────────────────────────
write.csv(hospital_data, "hospital_cso_data_R.csv", row.names = FALSE)
cat(sprintf("\nDataset saved: hospital_cso_data_R.csv  (%d rows x %d cols)\n\n",
            nrow(hospital_data), ncol(hospital_data)))

cat(strrep("-", 65), "\n")
cat("PART A complete. Launching Shiny dashboard (PART B)...\n")
cat(strrep("-", 65), "\n\n")


# =============================================================================
# PART B — SHINY DASHBOARD (Hospital CSO System)
# =============================================================================
library(shiny)
library(shinydashboard)
library(ggplot2)
library(dplyr)

ui <- dashboardPage(
  skin = "blue",
  dashboardHeader(title = "Hospital CSO System"),

  dashboardSidebar(
    sidebarMenu(
      menuItem("Dashboard", tabName = "dash", icon = icon("dashboard"))
    ),
    hr(),
    div(style = "padding: 15px; color: #ecf0f1; font-weight: bold;",
        "PREDICTIVE INPUTS"),

    # Flu season intensity (0 = no flu, 1 = peak flu season)
    sliderInput("flu_level", "Seasonal Intensity (Flu):",
                min = 0, max = 1, value = 0.3, step = 0.1),

    # Average patient age in the current batch
    sliderInput("avg_age", "Avg Patient Age:",
                min = 20, max = 80, value = 65),

    # Primary admission pathway
    selectInput("source", "Admission Source:",
                choices = c("Emergency", "Referral", "Transfer")),

    # FIX: Added robustness toggle (C-SAA vs C-RO) — lets user switch strategy
    selectInput("strategy", "CSO Strategy:",
                choices = c("C-SAA (Cost-Neutral)", "C-RO (Risk-Averse)"),
                selected = "C-SAA (Cost-Neutral)"),

    actionButton("update", "Run Optimization",
                 class = "btn-primary btn-block",
                 style = "margin: 10px 5%;")
  ),

  dashboardBody(
    # KPI row
    fluidRow(
      valueBoxOutput("icu_box",      width = 3),
      valueBoxOutput("risk_box",     width = 3),
      valueBoxOutput("robust_box",   width = 3),
      valueBoxOutput("mismatch_box", width = 3)
    ),

    # Main charts row
    fluidRow(
      box(title = "LOS Probability Density (Y|X)",
          status = "primary", solidHeader = TRUE,
          plotOutput("distPlot", height = "250px"), width = 7),

      box(title = "Real-time Model Resilience",
          status = "info", solidHeader = TRUE,
          plotOutput("robustPlot", height = "250px"), width = 5)
    ),

    # Recommendations and capacity row
    fluidRow(
      box(title = "Optimization Recommendations",
          status = "warning", solidHeader = TRUE,
          tableOutput("decisionTable"), width = 6),

      box(title = "Ward Capacity Stress",
          status = "danger", solidHeader = TRUE,
          plotOutput("gaugePlot", height = "180px"), width = 6)
    )
  )
)

server <- function(input, output) {

  # ── Reactive simulation ────────────────────────────────────────────────────
  # Re-runs whenever user clicks "Run Optimization"
  sim_data <- eventReactive(input$update, {
    n          <- 800
    source_val <- if_else(input$source == "Emergency", 1.5,
                          if_else(input$source == "Transfer", 0.5, 0))

    tibble(
      Age = round(rnorm(n, mean = input$avg_age, sd = 12) %>%
                    pmax(18) %>% pmin(95)),
      Comorbidities = sample(0:5, n, replace = TRUE,
                             prob = c(0.3, 0.3, 0.2, 0.1, 0.05, 0.05))
    ) %>%
      mutate(
        Severity    = round(2 + (Age * 0.03) + (Comorbidities * 0.8) +
                              source_val + rnorm(n, 0, 1.2)),
        Severity    = pmax(1, pmin(10, Severity)),
        expected_mu = 2 + (Age * 0.04) + (Severity * 0.7) +
                      (input$flu_level * 10),
        Actual_LOS  = round(rgamma(n, shape = expected_mu / 2, scale = 2), 1),
        # Outlier injection (2% extreme cases)
        Actual_LOS  = if_else(runif(n) < 0.02, Actual_LOS * 3.5, Actual_LOS),
        # CSO ward recommendation
        Decision    = case_when(
          Actual_LOS > 14 | Severity > 8 ~ "Critical: Specialized ICU",
          Severity >= 6                   ~ "Moderate: HDU",
          Severity >= 4                   ~ "Stable: General Ward",
          TRUE                            ~ "Low-Risk: Home Care"
        )
      )
  }, ignoreNULL = FALSE)

  # ── KPI 1: ICU Needs ──────────────────────────────────────────────────────
  output$icu_box <- renderValueBox({
    count <- sum(sim_data()$Actual_LOS > 14 | sim_data()$Severity > 8)
    valueBox(count, "ICU Needs", icon = icon("bed"), color = "red")
  })

  # ── KPI 2: Tail Risk ──────────────────────────────────────────────────────
  output$risk_box <- renderValueBox({
    prob <- mean(sim_data()$Actual_LOS > 14) * 100
    valueBox(paste0(round(prob, 1), "%"), "Tail Risk",
             icon = icon("exclamation-triangle"), color = "purple")
  })

  # ── KPI 3: Robustness ─────────────────────────────────────────────────────
  # Measures how stable the average LOS is (close to median = symmetric = robust)
  output$robust_box <- renderValueBox({
    d          <- sim_data()
    robustness <- 100 - (abs(mean(d$Actual_LOS) - median(d$Actual_LOS)) /
                           mean(d$Actual_LOS) * 100)
    col        <- if_else(input$strategy == "C-RO (Risk-Averse)", "green", "yellow")
    valueBox(paste0(round(robustness, 1), "%"), "Robustness",
             icon = icon("shield-alt"), color = col)
  })

  # ── KPI 4: Risk Loss Avoided ──────────────────────────────────────────────
  # Estimated cost savings vs greedy heuristic: patients misrouted to low-care
  # with high LOS — each costs ~$500/day opportunity cost.
  output$mismatch_box <- renderValueBox({
    cost <- sum(sim_data()$Actual_LOS > 14 & sim_data()$Severity < 7) * 500
    valueBox(paste0("$", format(cost, big.mark = ",", scientific = FALSE)),
             "Risk Loss Avoided (CSO)",
             icon = icon("piggy-bank"), color = "orange")
  })

  # ── Plot 1: LOS Probability Density ───────────────────────────────────────
  # Shows the FULL distribution of LOS — not just the mean.
  # This is the core insight from the paper: point estimates are insufficient;
  # the tail risk (P(LOS > threshold)) drives congestion decisions.
  output$distPlot <- renderPlot({
    ggplot(sim_data(), aes(x = Actual_LOS)) +
      geom_density(fill = "steelblue", alpha = 0.4, color = "steelblue") +
      geom_vline(xintercept = 14, color = "black", linetype = "dotted",
                 linewidth = 1) +
      geom_vline(xintercept = mean(sim_data()$Actual_LOS),
                 color = "red", linetype = "dashed", linewidth = 1) +
      annotate("text", x = 16, y = max(density(sim_data()$Actual_LOS)$y) * 0.6,
               label = "ICU\nThreshold", angle = 90, size = 3.5, color = "black") +
      annotate("text", x = mean(sim_data()$Actual_LOS) + 1.5,
               y = max(density(sim_data()$Actual_LOS)$y) * 0.8,
               label = sprintf("Mean\n%.1f d", mean(sim_data()$Actual_LOS)),
               size = 3.5, color = "red") +
      labs(x = "Actual LOS (Days)", y = "Density") +
      theme_minimal(base_size = 12)
  })

  # ── Plot 2: Model Resilience ──────────────────────────────────────────────
  # Compares stability scores of the Base Model (greedy heuristic) vs CSO.
  # C-RO strategy shifts the CSO distribution higher during flu season.
  output$robustPlot <- renderPlot({
    n           <- nrow(sim_data())
    is_cro      <- grepl("C-RO", input$strategy)
    cso_mean    <- if_else(is_cro, 95, 92)

    resilience_df <- data.frame(
      Model = c(rep("Base Model", n), rep("CSO Model", n)),
      Score = c(
        rnorm(n, mean = 65 - (input$flu_level * 25), sd = 12),
        rnorm(n, mean = cso_mean, sd = 4)
      )
    ) %>% mutate(Score = pmin(100, pmax(0, Score)))

    ggplot(resilience_df, aes(x = Score, fill = Model)) +
      geom_histogram(position = "identity", alpha = 0.6, bins = 30,
                     color = "white") +
      scale_fill_manual(values = c("CSO Model" = "steelblue",
                                    "Base Model" = "gray70")) +
      labs(x = "Stability Score (0–100)", y = "Patient Count") +
      theme_minimal(base_size = 12) +
      theme(legend.position = "top")
  })

  # ── Table: Optimization Recommendations ───────────────────────────────────
  output$decisionTable <- renderTable({
    sim_data() %>%
      group_by(Decision) %>%
      summarise(
        Patients = n(),
        Avg_Stay = round(mean(Actual_LOS), 1),
        Max_Stay = round(max(Actual_LOS), 1),
        .groups  = "drop"
      ) %>%
      arrange(desc(Patients))
  })

  # ── Plot 3: Ward Capacity Stress Gauge ────────────────────────────────────
  # FIX: Added HDU as a fourth ward — original only had ICU, General, ER.
  # C-RO strategy applies higher safety margins (capped lower thresholds).
  output$gaugePlot <- renderPlot({
    is_cro   <- grepl("C-RO", input$strategy)
    cap_mult <- if_else(is_cro, 0.9, 1.0)   # C-RO is more conservative

    usage <- c(
      ICU     = min(95, (40 + input$flu_level * 50 + rnorm(1, 0, 5)) * cap_mult),
      HDU     = min(90, (50 + input$avg_age * 0.3  + rnorm(1, 0, 4)) * cap_mult),
      General = min(98, (60 + input$avg_age * 0.4  + rnorm(1, 0, 3)) * cap_mult),
      ER      = min(100,(30 + input$flu_level * 60  + rnorm(1, 0, 10)) * cap_mult)
    )

    data.frame(Ward = names(usage), Percentage = usage) %>%
      ggplot(aes(x = Ward, y = Percentage, fill = Percentage)) +
      geom_bar(stat = "identity", width = 0.65) +
      coord_flip() +
      scale_fill_gradient(low = "steelblue", high = "red",
                          limits = c(0, 100), guide = "none") +
      geom_hline(yintercept = 85, linetype = "dashed",
                 color = "black", linewidth = 0.8) +
      annotate("text", x = 0.6, y = 90, label = "Danger Zone",
               color = "red", size = 3) +
      ylim(0, 100) +
      labs(x = NULL, y = "Occupancy Rate (%)") +
      theme_minimal(base_size = 11)
  })
}

shinyApp(ui, server)
