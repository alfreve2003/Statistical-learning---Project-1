# =============================================================================
# Figure 4 of the report (fig:scree): PCA scree plot
#
# Bars: proportion of variance explained by each principal component.
# Line: cumulative proportion. Dashed horizontal lines at 80, 90 and 95 %,
# dotted vertical lines at the number of components that reach them
# (q80, q90, q95). The x-axis is limited to the first 200 components.
#
# The script repeats the steps of Project.Rmd that the figure depends on
# (rescaling, 70/15/15 split and the PCA of 3.1), so the numbers are identical
# to the ones in the notebook. Run it from the project root or from the
# Scripts folder: the paths are resolved from wherever MNIST.RData is found.
# =============================================================================

library(ggplot2)
library(tibble)

seed <- 42
# Project root: the current folder (root) or its parent (Scripts folder)
root <- if (file.exists("MNIST.RData")) "." else if (file.exists("../MNIST.RData")) ".." else
  stop("MNIST.RData not found: run the script from the project root or from Scripts")
load(file.path(root, "MNIST.RData"))
img_dir <- file.path(root, "Latex", "img")

# --- Part 1.1: rescaling and split (as in the .Rmd) --------------------------
x_MNIST <- x_MNIST / 255

set.seed(seed)
n <- nrow(x_MNIST)
idx <- sample(1:n)
n_train <- round(0.70 * n)
idx_train <- idx[1:n_train]
X_train <- x_MNIST[idx_train, ]

# --- Part 3.1: PCA on the clean training images (as in the .Rmd) -------------
pca_train <- prcomp(X_train, center = TRUE, scale. = FALSE)

eigenvalues <- pca_train$sdev^2
explained_variance <- eigenvalues / sum(eigenvalues)
cumulative_variance <- cumsum(explained_variance)

thresholds <- c(0.80, 0.90, 0.95)
q_thr <- sapply(thresholds, function(t) which(cumulative_variance >= t)[1])
q_thr # 44, 87, 154

# --- Figure ------------------------------------------------------------------
n_show <- 200
variance_table <- tibble(
  component = seq_len(n_show),
  explained_variance = explained_variance[1:n_show],
  cumulative_variance = cumulative_variance[1:n_show]
)

# Both quantities are proportions in [0, 1], so they share one axis; the bars
# are drawn on a secondary scale (x 10) so they are visible next to the
# cumulative curve.
bar_scale <- 10

marks <- tibble(q = q_thr, thr = thresholds,
                label = paste0("q = ", q_thr, " (", thresholds * 100, "%)"))

p <- ggplot(variance_table, aes(x = component)) +
  geom_col(aes(y = explained_variance * bar_scale, fill = "Per component"),
           width = 0.8) +
  geom_hline(data = marks, aes(yintercept = thr),
             linetype = "dashed", color = "grey40") +
  geom_vline(data = marks, aes(xintercept = q),
             linetype = "dotted", color = "grey30") +
  geom_line(aes(y = cumulative_variance, color = "Cumulative"), linewidth = 0.9) +
  geom_point(data = marks, aes(x = q, y = thr), color = "firebrick", size = 2) +
  geom_text(data = marks, aes(x = q, y = 0.12, label = label),
            angle = 90, hjust = 0, vjust = -0.5, size = 3.2, color = "grey20") +
  scale_fill_manual(name = NULL, values = c("Per component" = "steelblue")) +
  scale_color_manual(name = NULL, values = c("Cumulative" = "firebrick")) +
  scale_x_continuous(breaks = c(1, seq(25, n_show, by = 25)),
                     expand = expansion(mult = c(0.01, 0.01))) +
  scale_y_continuous(
    name = "Cumulative proportion of variance",
    limits = c(0, 1), breaks = seq(0, 1, by = 0.1),
    sec.axis = sec_axis(~ . / bar_scale,
                        name = "Proportion of variance per component",
                        breaks = seq(0, 0.1, by = 0.02))
  ) +
  labs(x = "Principal component") +
  theme_minimal(base_size = 12) +
  theme(legend.position = "bottom",
        panel.grid.minor = element_blank())

# Print on screen
print(p)

# Save to the img folder of the report
dir.create(img_dir, showWarnings = FALSE, recursive = TRUE)
ggsave(file.path(img_dir, "scree_plot.png"), p, width = 8, height = 4.5, dpi = 300,
       bg = "white")
