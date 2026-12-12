# =============================================================================
# Random forest of Part 4.2, fitted with ranger instead of randomForest
#
# ranger grows the trees in parallel (num.threads), so it is much faster than
# randomForest on 784 pixels. The procedure is the same as in Project.Rmd:
#
#   - Tuning: mtry in {30, 60, 120} and ntree in {50, 100, 150}. For each mtry
#     a single forest of 150 trees is fitted on the training images, and the
#     validation error of its first 50, 100 and 150 trees is computed by
#     majority vote. The combination with the lowest error is chosen (in case
#     of a tie, the smallest mtry * ntree).
#   - Final model: trained on training + validation images with the chosen
#     hyperparameters and evaluated once on the test images.
#
# This is done for the five types of image of Part 4: clean, low noise, high
# noise, reconstructed low noise and reconstructed high noise.
#
# The script repeats the steps of Project.Rmd that the classifier depends on
# (rescaling, 70/15/15 split, the noise of 2.2, the PCA of 3.1 and the
# reconstruction with q80 components of 3.4), so the data are identical to
# the ones in the notebook. The forests themselves are not identical to the
# randomForest ones, because ranger uses its own random number generator; the
# results should be close but will not match exactly.
#
# Run it from the project root or from the Scripts folder: the paths are
# resolved from wherever MNIST.RData is found. The results are printed and
# saved to rf_ranger_results.rds in the project root.
# =============================================================================

library(ranger)

seed <- 42
n_threads <- max(1, parallel::detectCores() - 1) # leave one core free

# Project root: the current folder (root) or its parent (Scripts folder)
root <- if (file.exists("MNIST.RData")) "." else if (file.exists("../MNIST.RData")) ".." else
  stop("MNIST.RData not found: run the script from the project root or from Scripts")
load(file.path(root, "MNIST.RData"))

# --- Part 1.1: rescaling and split (as in the .Rmd) --------------------------
y_MNIST <- as.factor(y_MNIST)
x_MNIST <- x_MNIST / 255
colnames(x_MNIST) <- paste0("px", seq_len(ncol(x_MNIST))) # ranger needs column names

set.seed(seed)
n <- nrow(x_MNIST)
idx <- sample(1:n)
n_train <- round(0.70 * n)
n_val   <- round(0.15 * n)
idx_train <- idx[1:n_train]
idx_val   <- idx[(n_train + 1):(n_train + n_val)]
idx_test  <- idx[(n_train + n_val + 1):n]

X_train <- x_MNIST[idx_train, ]; y_train <- y_MNIST[idx_train]
X_val   <- x_MNIST[idx_val, ];   y_val   <- y_MNIST[idx_val]
X_test  <- x_MNIST[idx_test, ];  y_test  <- y_MNIST[idx_test]

# --- Part 2.1: noise levels (as in the .Rmd) ---------------------------------
musq <- mean(X_train[X_train != 0]^2)
sigmaLow    <- sqrt(musq / 4)
sigmaMedium <- sqrt(musq)
sigmaHigh   <- sqrt(musq * 4)

# --- Part 2.2: noisy images (as in the .Rmd) ---------------------------------
# The medium noise is drawn too, although it is not used in Part 4, so that
# the random numbers of the low and high noise are the same as in the .Rmd.
set.seed(seed)
m <- ncol(X_train)

add_noise <- function(X) {
  low <- X; medium <- X; high <- X
  for (i in 1:nrow(X)) {
    low[i, ]    <- low[i, ]    + rnorm(m, mean = 0, sd = sigmaLow)
    medium[i, ] <- medium[i, ] + rnorm(m, mean = 0, sd = sigmaMedium)
    high[i, ]   <- high[i, ]   + rnorm(m, mean = 0, sd = sigmaHigh)
  }
  clip <- function(A) pmin(pmax(A, 0), 1)
  list(low = clip(low), high = clip(high))
}

# Same order as in the .Rmd: training, validation, test
noisy_train <- add_noise(X_train)
noisy_val   <- add_noise(X_val)
noisy_test  <- add_noise(X_test)

# --- Part 3: PCA on the clean training images and reconstruction -------------
pca_train <- prcomp(X_train, center = TRUE, scale. = FALSE)
cumulative_variance <- cumsum(pca_train$sdev^2) / sum(pca_train$sdev^2)
q80 <- which(cumulative_variance >= 0.80)[1]
V_k <- pca_train$rotation[, 1:q80, drop = FALSE]

reconstruct <- function(X) {
  Z <- sweep(X, 2, pca_train$center, `-`) %*% V_k
  X_rec <- sweep(Z %*% t(V_k), 2, pca_train$center, `+`)
  X_rec <- pmin(pmax(X_rec, 0), 1)
  colnames(X_rec) <- colnames(X)
  X_rec
}

# --- Part 4: evaluation metrics (as in the .Rmd) -----------------------------
evaluate <- function(pred, y_true) {
  conf_mat  <- table(Actual = y_true, Predicted = pred)
  precision <- diag(conf_mat) / colSums(conf_mat)
  recall    <- diag(conf_mat) / rowSums(conf_mat)
  f1        <- 2 * precision * recall / (precision + recall)
  list(conf_mat = conf_mat,
       accuracy = mean(pred == y_true),
       f1       = f1,
       macro_f1 = mean(f1))
}

# --- Part 4.2: random forest with ranger -------------------------------------

# Validation error for each combination of mtry and ntree. For each mtry, a
# single forest with the largest ntree is fitted, and the error for a smaller
# number of trees is computed with its first trees only.
tune_rf <- function(X_tr, y_tr, X_va, y_va,
                    mtry_grid = c(30, 60, 120), ntree_grid = c(50, 100, 150)) {
  errors <- matrix(NA, nrow = length(mtry_grid), ncol = length(ntree_grid),
                   dimnames = list(mtry = mtry_grid, ntree = ntree_grid))
  classes <- levels(y_tr)

  for (i in seq_along(mtry_grid)) {
    fit <- ranger(x = X_tr, y = y_tr, num.trees = max(ntree_grid),
                  mtry = mtry_grid[i], num.threads = n_threads, seed = seed)

    # Prediction of each individual tree (one column per tree). For
    # classification ranger returns the index of the class in levels(y_tr).
    trees <- predict(fit, data = X_va, predict.all = TRUE,
                     num.threads = n_threads)$predictions

    for (j in seq_along(ntree_grid)) {
      k <- ntree_grid[j]
      # Votes of the first k trees for each class (one column per class)
      counts <- sapply(seq_along(classes),
                       function(cl) rowSums(trees[, 1:k, drop = FALSE] == cl))
      # Majority vote; ties go to the first class, as which.max(table()) in the .Rmd
      votes <- classes[max.col(counts, ties.method = "first")]
      errors[i, j] <- mean(votes != y_va)
    }
  }
  errors
}

# Combination with the lowest validation error
# (in case of a tie, the cheapest one: smallest mtry * ntree)
choose_rf <- function(errors) {
  combos <- expand.grid(mtry  = as.numeric(rownames(errors)),
                        ntree = as.numeric(colnames(errors)))
  combos$error <- as.vector(errors)
  combos$cost  <- combos$mtry * combos$ntree
  combos <- combos[order(combos$error, combos$cost), ]
  combos[1, ]
}

# Fits a random forest with the given hyperparameters and returns the
# predictions for the test set
rf_fit_predict <- function(X_tr, y_tr, X_te, mtry, ntree) {
  fit <- ranger(x = X_tr, y = y_tr, num.trees = ntree, mtry = mtry,
                num.threads = n_threads, seed = seed)
  predict(fit, data = X_te, num.threads = n_threads)$predictions
}

# --- The five types of image -------------------------------------------------
datasets <- list(
  
  "Clean" = list(train = X_train, val = X_val, test = X_test),
  "Low noise" = list(train = noisy_train$low, val = noisy_val$low,
                     test = noisy_test$low),
  "High noise" = list(train = noisy_train$high, val = noisy_val$high,
                      test = noisy_test$high),
  "Reconstructed (low)" = list(train = reconstruct(noisy_train$low),
                               val   = reconstruct(noisy_val$low),
                               test  = reconstruct(noisy_test$low)),
  "Reconstructed (high)" = list(train = reconstruct(noisy_train$high),
                                val   = reconstruct(noisy_val$high),
                                test  = reconstruct(noisy_test$high))
)

y_train_val <- factor(c(as.character(y_train), as.character(y_val)),
                      levels = levels(y_train))

results <- list()
for (name in names(datasets)) {
  d <- datasets[[name]]
  cat("\n=====", name, "=====\n")
  t0 <- Sys.time()

  # Tuning on the training and validation images
  val_err <- tune_rf(d$train, y_train, d$val, y_val)
  best <- choose_rf(val_err)
  cat("Validation error:\n"); print(val_err)
  cat("Selected: mtry =", best$mtry, ", ntree =", best$ntree, "\n")

  # Final model on training + validation, evaluated once on the test images
  pred <- rf_fit_predict(rbind(d$train, d$val), y_train_val, d$test,
                         mtry = best$mtry, ntree = best$ntree)
  ev <- evaluate(pred, y_test)
  cat("Test confusion matrix:\n"); print(ev$conf_mat)
  cat("Test accuracy:", round(ev$accuracy, 4),
      "| Macro F1:", round(ev$macro_f1, 4), "\n")
  cat("Time:", format(round(Sys.time() - t0, 1)), "\n")

  results[[name]] <- list(val_err = val_err, best = best, eval = ev)
}

# --- Summary (as in 4.2.8) ---------------------------------------------------
selected <- do.call(rbind, lapply(results, `[[`, "best"))
rownames(selected) <- names(results)
cat("\nHyperparameters selected for each type of image:\n")
print(selected[, c("mtry", "ntree", "error")])

rf_results <- rbind(
  Accuracy   = sapply(results, function(r) r$eval$accuracy),
  "Macro F1" = sapply(results, function(r) r$eval$macro_f1)
)
cat("\nTest results (ranger):\n")
print(round(rf_results, 4))

saveRDS(list(results = results, selected = selected, rf_results = rf_results),
        file.path(root, "rf_ranger_results.rds"))
