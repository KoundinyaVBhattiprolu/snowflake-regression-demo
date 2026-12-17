# regression.R
# Two small linear regressions on monthly order data from Snowflake's TPC-H sample.
#
# Input : monthly.csv  (export of ANALYTICS_DEMO.ANALYTICS.MONTHLY_ORDERS_CONTROL,
#                       one row per nation per month; see sql/monthly_orders_control.sql)
# Output: printed model results + residual plots in plots/
#
# Run from this folder:  Rscript regression.R

# ---- 1. Read the data --------------------------------------------------------
d <- read.csv("monthly.csv", stringsAsFactors = FALSE)
names(d) <- toupper(names(d))            # Snowflake exports column names in upper case

# Snowsight may export the month as "1992-01-01" or "1992-01-01 00:00:00.000";
# the first 10 characters are the date either way.
d$MONTH  <- as.Date(substr(d$MONTH, 1, 10))
d$NATION <- factor(d$NATION)

cat("Rows:", nrow(d), " Nations:", nlevels(d$NATION),
    " Months:", length(unique(d$MONTH)),
    " From", format(min(d$MONTH)), "to", format(max(d$MONTH)), "\n\n")

dir.create("plots", showWarnings = FALSE)

# ---- 2. Model 1: revenue explained by number of orders -----------------------
# Question: for each extra order in a month, how much more revenue do we see?
m1 <- lm(REVENUE ~ ORDERS, data = d)

cat("==================== MODEL 1: REVENUE ~ ORDERS ====================\n")
print(summary(m1))
cat("95% confidence intervals:\n")
print(confint(m1))
cat("\n")

# ---- 3. Model 2: is there a trend in monthly orders over time? ---------------
# NATION is included so each nation gets its own baseline level ("controlling for nation").
# as.numeric(MONTH) turns a date into days since 1970-01-01, so the slope is "orders per day".
m2 <- lm(ORDERS ~ as.numeric(MONTH) + NATION, data = d)

cat("============ MODEL 2: ORDERS ~ as.numeric(MONTH) + NATION ============\n")
s2      <- summary(m2)
row     <- "as.numeric(MONTH)"
coef_m  <- s2$coefficients[row, , drop = FALSE]   # estimate, std. error, t, p
ci_m    <- confint(m2)[row, ]
print(coef_m)
cat("95% CI per day :", round(ci_m, 5), "\n")
cat("Slope per year :", round(coef_m[1, "Estimate"] * 365, 3), "orders per nation per year\n")
cat("95% CI per year:", round(ci_m * 365, 3), "\n")
cat("R-squared      :", round(s2$r.squared, 4), "\n")
cat("Adj. R-squared :", round(s2$adj.r.squared, 4), "\n")
cat("Residual SE    :", round(s2$sigma, 2), "orders\n\n")

# Extra context for Model 2: how much of the R-squared is just "nations differ"?
m2_nation_only <- lm(ORDERS ~ NATION, data = d)
cat("R-squared with NATION only (no time trend):",
    round(summary(m2_nation_only)$r.squared, 4), "\n\n")

# ---- 3b. Follow-up check: does month length matter? --------------------------
# February has 28 days, others have 30 or 31, so a raw monthly count can dip just
# because the month is short. Add the number of days in each month as a predictor.
next_month <- function(x) seq(x, by = "month", length.out = 2)[2]
d$DAYS <- as.numeric(do.call(c, lapply(d$MONTH, next_month)) - d$MONTH)

m2b <- lm(ORDERS ~ as.numeric(MONTH) + NATION + DAYS, data = d)
s2b <- summary(m2b)
cat("======= MODEL 2b: ORDERS ~ as.numeric(MONTH) + NATION + DAYS =======\n")
print(s2b$coefficients[c("as.numeric(MONTH)", "DAYS"), , drop = FALSE])
cat("95% CI for DAYS:", round(confint(m2b)["DAYS", ], 2), "orders per extra day\n")
cat("Slope per year :", round(coef(m2b)["as.numeric(MONTH)"] * 365, 3), "orders per nation per year\n")
cat("R-squared      :", round(s2b$r.squared, 4), "\n\n")

cat("Out-of-control months in the view:\n")
print(d[as.logical(d$OUT_OF_CONTROL), c("NATION", "MONTH", "ORDERS", "LCL", "DAYS")], row.names = FALSE)
cat("\n")

# ---- 4. Residual plots -------------------------------------------------------
# which = 1: residuals vs fitted  (want a flat, random cloud)
# which = 2: normal QQ plot       (want points close to the straight line)
save_plot <- function(model, which, file, title) {
  png(file.path("plots", file), width = 800, height = 600, res = 110)
  plot(model, which = which, main = title, sub.caption = "")
  invisible(dev.off())
}
save_plot(m1, 1, "m1_residuals_vs_fitted.png", "Model 1: revenue ~ orders")
save_plot(m1, 2, "m1_qq.png",                  "Model 1: revenue ~ orders")
save_plot(m2, 1, "m2_residuals_vs_fitted.png", "Model 2: orders ~ month + nation")
save_plot(m2, 2, "m2_qq.png",                  "Model 2: orders ~ month + nation")

cat("Saved 4 plots to plots/\n")

# ---- 5. Result charts (for the README) ---------------------------------------
# Model 1: the data with the fitted line
png("plots/m1_fitted_line.png", width = 900, height = 600, res = 110)
plot(d$ORDERS, d$REVENUE / 1e6, pch = 16, cex = 0.5, col = rgb(0.2, 0.4, 0.7, 0.35),
     xlab = "Orders in the month (one nation)", ylab = "Revenue ($ millions)",
     main = "Model 1: lm(REVENUE ~ ORDERS)")
abline(coef(m1)[1] / 1e6, coef(m1)[2] / 1e6, col = "firebrick", lwd = 2)
legend("topleft", bty = "n",
       legend = c(sprintf("Slope: $%s per order", format(round(coef(m1)[2]), big.mark = ",")),
                  sprintf("95%% CI: $%s to $%s", format(round(confint(m1)[2, 1]), big.mark = ","),
                          format(round(confint(m1)[2, 2]), big.mark = ",")),
                  "p < 0.001",
                  sprintf("R-squared: %.3f", summary(m1)$r.squared)))
invisible(dev.off())

# Model 2: average orders per month across nations, with the fitted trend
avg <- aggregate(ORDERS ~ MONTH, data = d, FUN = mean)
trend <- coef(m2)["as.numeric(MONTH)"]
png("plots/m2_trend.png", width = 900, height = 600, res = 110)
plot(avg$MONTH, avg$ORDERS, type = "l", col = "grey40",
     ylim = c(min(avg$ORDERS), max(avg$ORDERS) + 45),
     xlab = "Month", ylab = "Average orders per nation",
     main = "Model 2: lm(ORDERS ~ as.numeric(MONTH) + NATION)")
points(avg$MONTH, avg$ORDERS, pch = 16, cex = 0.6,
       col = ifelse(format(avg$MONTH, "%m") == "02", "darkorange", "grey40"))
mid <- mean(as.numeric(avg$MONTH))
lines(avg$MONTH, mean(avg$ORDERS) + trend * (as.numeric(avg$MONTH) - mid),
      col = "firebrick", lwd = 2)
legend("topleft", bty = "n",
       legend = c(sprintf("Trend: %+.2f orders per year (95%% CI %.2f to %.2f)",
                          trend * 365, ci_m[1] * 365, ci_m[2] * 365),
                  sprintf("p = %.3f, R-squared = %.3f", coef_m[1, 4], s2$r.squared),
                  "Orange dots = February (28-29 days)"))
invisible(dev.off())

# One-page results table
res <- data.frame(
  Model    = c("1: REVENUE ~ ORDERS", "2: ORDERS ~ MONTH + NATION", "2b: ... + DAYS"),
  Term     = c("ORDERS", "MONTH (per year)", "DAYS"),
  Estimate = c(coef(m1)["ORDERS"], trend * 365, coef(m2b)["DAYS"]),
  CI_low   = c(confint(m1)["ORDERS", 1], ci_m[1] * 365, confint(m2b)["DAYS", 1]),
  CI_high  = c(confint(m1)["ORDERS", 2], ci_m[2] * 365, confint(m2b)["DAYS", 2]),
  p_value  = c(summary(m1)$coefficients["ORDERS", 4], coef_m[1, 4], s2b$coefficients["DAYS", 4]),
  R2       = c(summary(m1)$r.squared, s2$r.squared, s2b$r.squared))
fmt <- function(x) ifelse(abs(x) >= 100, format(round(x), big.mark = ","), sprintf("%.2f", x))
tab <- data.frame(res[, 1:2], Estimate = fmt(res$Estimate),
             `95% CI` = paste(fmt(res$CI_low), "to", fmt(res$CI_high)),
             `p-value` = ifelse(res$p_value < 0.001, "< 0.001", sprintf("%.3f", res$p_value)),
             `R-squared` = sprintf("%.3f", res$R2), check.names = FALSE)
png("plots/results_table.png", width = 1200, height = 330, res = 110)
par(mar = c(0, 0, 2, 0)); plot.new()
title(sprintf("Linear regression results (n = %s nation-months)", format(nrow(d), big.mark = ",")))
xs <- c(0.01, 0.29, 0.45, 0.57, 0.77, 0.89)
ys <- seq(0.85, 0.15, length.out = nrow(tab) + 1)
for (j in seq_along(tab)) {
  text(xs[j], ys[1], names(tab)[j], adj = 0, font = 2)
  text(xs[j], ys[-1], tab[[j]], adj = 0)
}
abline(h = mean(ys[1:2]), col = "grey60")
invisible(dev.off())

cat("Saved result charts to plots/\n")
