# =============================================================================
# Figure 5 of the report (fig:reconstruction): PCA reconstructions of noisy
# training images, one image per noise level (subfigures a, b, c)
#
# Layout of each image: 7 rows (clean, noisy, reconstructions with q25, q50,
# q80, q90 and q95 PCs) x 5 columns (digits 0, 3, 4, 7 and 9, the first index
# in each row of id_sample).
#
# The script repeats the steps of Project.Rmd that the figure depends on
# (rescaling, 70/15/15 split, id_sample, the noise of 2.2, the PCA of 3.1 and
# the reconstruction of 3.2), so the images are identical to the ones in the
# notebook. Only the training images are made noisy: in the .Rmd the training
# loop is the first one after set.seed, so the validation and test loops do
# not change its draws. Only the images shown are reconstructed: each image
# is reconstructed on its own, so the result is the same as reconstructing
# the whole training set. Run it from the project root or from the Scripts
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
idx_train <- idx[1:n_train]
X_train <- x_MNIST[idx_train, ]
y_train <- y_MNIST[idx_train]

# --- Part 1.2: three random training images per digit (as in the .Rmd) -------
set.seed(seed)
id_sample <- matrix(NA, 10, 3)
for (d in 0:9) {
  id_sample[d + 1, ] <- sample(which(y_train == d), 3)
}
digits <- c(0, 3, 4, 7, 9)
ids <- id_sample[digits + 1, 1] # one image per digit shown

# --- Part 2.1: noise levels (as in the .Rmd) ---------------------------------
musq <- mean(X_train[X_train != 0]^2)
sigmaLow    <- sqrt(musq / 4)
sigmaMedium <- sqrt(musq)
sigmaHigh   <- sqrt(musq * 4)

# --- Part 2.2: noise on the training images (as in the .Rmd) -----------------
set.seed(seed)
m <- ncol(X_train)
X_low <- X_train; X_medium <- X_train; X_high <- X_train
for (i in 1:nrow(X_train)) {
  X_low[i, ]    <- X_low[i, ]    + rnorm(m, mean = 0, sd = sigmaLow)
  X_medium[i, ] <- X_medium[i, ] + rnorm(m, mean = 0, sd = sigmaMedium)
  X_high[i, ]   <- X_high[i, ]   + rnorm(m, mean = 0, sd = sigmaHigh)
}
X_low    <- pmin(pmax(X_low, 0), 1)
X_medium <- pmin(pmax(X_medium, 0), 1)
X_high   <- pmin(pmax(X_high, 0), 1)

# --- Part 3.1: PCA on the clean training images (as in the .Rmd) -------------
pca_train <- prcomp(X_train, center = TRUE, scale. = FALSE)
cumulative_variance <- cumsum(pca_train$sdev^2) / sum(pca_train$sdev^2)
qs <- sapply(c(0.25, 0.50, 0.80, 0.90, 0.95),
             function(t) which(cumulative_variance >= t)[1])
qs # 4, 11, 44, 87, 154

# --- Part 3.2: reconstruction (as in the .Rmd) -------------------------------
# Returns a list: element i is the reconstruction with qs[i] PCs, clipped.
reconstruct <- function(X_noisy) {
  Z <- sweep(X_noisy, 2, pca_train$center, `-`) %*% pca_train$rotation
  lapply(qs, function(q) {
    V_k   <- pca_train$rotation[, 1:q, drop = FALSE]
    X_hat <- Z[, seq_len(q), drop = FALSE] %*% t(V_k)
    X_rec <- sweep(X_hat, 2, pca_train$center, `+`)
    pmin(pmax(X_rec, 0), 1)
  })
}

# --- Figure ------------------------------------------------------------------
noisy <- list(low = X_low, medium = X_medium, high = X_high)
row_labels <- c("Clean", "Noisy", paste0("q = ", qs))

draw_grid <- function(X_noisy) {
  X_clean <- X_train[ids, , drop = FALSE]
  X_n     <- X_noisy[ids, , drop = FALSE]
  rows    <- c(list(X_clean, X_n), reconstruct(X_n))
  par(mfrow = c(length(rows), length(ids)),
      mar = c(0.15, 0.15, 0.15, 0.15), oma = c(0, 5.5, 0, 0))
  for (r in seq_along(rows)) {
    for (j in seq_along(ids)) show_digit(rows[[r]][j, ])
    mtext(row_labels[r], side = 2, outer = TRUE, las = 1, adj = 0,
          line = 5, cex = 1.1, at = 1 - (r - 0.5) / length(rows))
  }
}

dir.create(img_dir, showWarnings = FALSE, recursive = TRUE)
for (lvl in names(noisy)) {
  # Print on screen
  draw_grid(noisy[[lvl]])
  # Save to the img folder of the report
  png(file.path(img_dir, paste0("reconstruction_", lvl, ".png")),
      width = 1150, height = 1400, res = 200)
  draw_grid(noisy[[lvl]])
  dev.off()
}

par(mfrow = c(1, 1), mar = c(5, 4, 4, 2) + 0.1, oma = c(0, 0, 0, 0))
