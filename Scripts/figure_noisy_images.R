# =============================================================================
# Figure 3 of the report (fig:noisy): clean and noisy versions of the images
#
# Layout: 4 rows (clean, low, medium, high noise) x 10 columns (one image per
# digit, the first index in each row of id_sample).
#
# The script repeats the steps of Project.Rmd that the figure depends on
# (rescaling, 70/15/15 split, id_sample, the noise levels and the noise
# generation of 2.2, copied verbatim), so the images are identical to the
# ones in the notebook. Run it from the project root or from the Scripts
# folder: the paths are resolved from wherever MNIST.RData is found.
# =============================================================================

seed <- 42
# Project root: the current folder (root) or its parent (Scripts folder)
root <- if (file.exists("MNIST.RData")) "." else if (file.exists("../MNIST.RData")) ".." else
  stop("MNIST.RData not found: run the script from the project root or from Scripts")
load(file.path(root, "MNIST.RData"))
img_dir <- file.path(root, "Latex", "img")

show_digit <- function(v, title = "") {
  img <- matrix(v, nrow = 28, ncol = 28, byrow = TRUE)
  image(t(img[28:1, ]),
        col = gray.colors(256, start = 1, end = 0),
        axes = FALSE, main = title)
}

# --- Part 1.1: rescaling and split (as in the .Rmd) --------------------------
x_MNIST <- x_MNIST / 255

set.seed(seed)
n <- nrow(x_MNIST)
idx <- sample(1:n)
n_train <- round(0.70 * n)
n_val <- round(0.15 * n)
idx_train <- idx[1:n_train]
idx_val <- idx[(n_train + 1):(n_train + n_val)]
idx_test <- idx[(n_train + n_val + 1):n]
X_train <- x_MNIST[idx_train, ]
y_train <- y_MNIST[idx_train]
X_val <- x_MNIST[idx_val, ]
X_test <- x_MNIST[idx_test, ]

# --- Part 1.2: three random training images per digit (as in the .Rmd) -------
set.seed(seed)
id_sample <- matrix(NA, 10, 3)
for (d in 0:9) {
  id_sample[d + 1, ] <- sample(which(y_train == d), 3)
}
ids <- id_sample[, 1] # one image per digit: the first one of each row

# --- Part 2.1: noise levels (as in the .Rmd) ---------------------------------
musq <- mean(X_train[X_train != 0]^2)
sigmaLow    <- sqrt(musq / 4)
sigmaMedium <- sqrt(musq)
sigmaHigh   <- sqrt(musq * 4)

# --- Part 2.2: noise (copied verbatim from the .Rmd) -------------------------
# Same seed, same datasets and same order of the random draws as in the
# notebook: one set.seed, then the full training, validation and test loops.
set.seed(seed) # Seed for reproducibility

m = ncol(X_train) # Number of pixels

# Initialize copies of the datasets
X_low <- X_train;       X_medium <- X_train;       X_high <- X_train
X_val_low <- X_val;     X_val_medium <- X_val;     X_val_high <- X_val
X_test_low <- X_test;   X_test_medium <- X_test;   X_test_high <- X_test

# Training images
for (i in 1:nrow(X_train)) {
  X_low[i, ]    <- X_low[i, ]    + rnorm(m, mean = 0, sd = sigmaLow)
  X_medium[i, ] <- X_medium[i, ] + rnorm(m, mean = 0, sd = sigmaMedium)
  X_high[i, ]   <- X_high[i, ]   + rnorm(m, mean = 0, sd = sigmaHigh)
}

# Validation images
for (i in 1:nrow(X_val)) {
  X_val_low[i, ]    <- X_val_low[i, ]    + rnorm(m, mean = 0, sd = sigmaLow)
  X_val_medium[i, ] <- X_val_medium[i, ] + rnorm(m, mean = 0, sd = sigmaMedium)
  X_val_high[i, ]   <- X_val_high[i, ]   + rnorm(m, mean = 0, sd = sigmaHigh)
}

# Test images
for (i in 1:nrow(X_test)) {
  X_test_low[i, ]    <- X_test_low[i, ]    + rnorm(m, mean = 0, sd = sigmaLow)
  X_test_medium[i, ] <- X_test_medium[i, ] + rnorm(m, mean = 0, sd = sigmaMedium)
  X_test_high[i, ]   <- X_test_high[i, ]   + rnorm(m, mean = 0, sd = sigmaHigh)
}

# Clipping values to [0, 1]
X_low         <- pmin(pmax(X_low, 0), 1)
X_medium      <- pmin(pmax(X_medium, 0), 1)
X_high        <- pmin(pmax(X_high, 0), 1)
X_val_low     <- pmin(pmax(X_val_low, 0), 1)
X_val_medium  <- pmin(pmax(X_val_medium, 0), 1)
X_val_high    <- pmin(pmax(X_val_high, 0), 1)
X_test_low    <- pmin(pmax(X_test_low, 0), 1)
X_test_medium <- pmin(pmax(X_test_medium, 0), 1)
X_test_high   <- pmin(pmax(X_test_high, 0), 1)

# --- Figure ------------------------------------------------------------------
rows <- list(Clean  = X_train,
             Low    = X_low,
             Medium = X_medium,
             High   = X_high)

draw_figure <- function() {
  par(mfrow = c(4, 10), mar = c(0.15, 0.15, 0.15, 0.15), oma = c(0, 6, 0, 0))
  for (r in seq_along(rows)) {
    for (i in ids) show_digit(rows[[r]][i, ])
    mtext(names(rows)[r], side = 2, outer = TRUE, las = 1, adj = 0,
          line = 5.5, cex = 1.1, at = 1 - (r - 0.5) / length(rows))
  }
}

# Print on screen
draw_figure()

# Save to the img folder of the report
dir.create(img_dir, showWarnings = FALSE, recursive = TRUE)
png(file.path(img_dir, "noisy_images.png"), width = 2400, height = 1000, res = 200)
draw_figure()
dev.off()

par(mfrow = c(1, 1), mar = c(5, 4, 4, 2) + 0.1, oma = c(0, 0, 0, 0))
