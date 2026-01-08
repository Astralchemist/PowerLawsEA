# 📈 Power Law Extremes Research

> **Module**: `powerlaw_extremes.py`  
> **Version**: 0.5.1  
> **Status**: Research Only

---

## 📖 Overview

This module implements **Extreme Value Theory (EVT)** analysis and **long-memory detection** for financial time series. Unlike the criticality module which focuses on regime states, this module quantifies:

1. **Persistence** (Hurst Exponent) - Is the market trending or mean-reverting?
2. **Tail Stability** (Hill + Bootstrap) - How reliable is our α estimate?
3. **Cascade Probability** (Hawkes Proxy) - Do extreme events cluster in time?

---

## 🧠 Core Concepts

### Extreme Value Theory (EVT)

EVT studies the statistical behavior of extreme events (maxima, minima, exceedances). Key questions:

- What is the probability of a 10-sigma move?
- How do tail events cluster in time?
- Is the market "self-exciting" (crashes beget crashes)?

### Long Memory (Persistence)

Financial time series often exhibit **long-range dependence** where past events influence the future beyond what standard models capture:

- **Hurst H > 0.5**: Trending market (momentum)
- **Hurst H = 0.5**: Random walk (no memory)
- **Hurst H < 0.5**: Mean-reverting market

### Hawkes Processes

A **self-exciting point process** where the occurrence of an event increases the probability of future events. In markets:

- A flash crash increases the probability of another crash
- Volatility clustering is a manifestation of self-excitation

---

## 🏗️ Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                 LÉVY FLIGHT DATA GENERATOR                       │
│           (Stable Distribution with α < 2)                       │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                     ROLLING ANALYSIS ENGINE                      │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │  HURST EXPONENT (R/S Analysis)                           │   │
│  │  • Scales: 8+ samples per chunk                          │   │
│  │  • Output: H ∈ [0, 1]                                     │   │
│  └──────────────────────────────────────────────────────────┘   │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │  HILL ESTIMATOR + BOOTSTRAP CI                           │   │
│  │  • 50 iterations per window                              │   │
│  │  • Output: (α, σ_α)                                       │   │
│  └──────────────────────────────────────────────────────────┘   │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │  HAWKES CASCADE PROXY                                    │   │
│  │  • Exponential decay kernel                              │   │
│  │  • Output: Cascade Score                                  │   │
│  └──────────────────────────────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
                     📊 4-Panel Visualization
```

---

## 📐 Algorithms

### 1. Hurst Exponent (Rescaled Range Analysis)

The R/S method estimates long-range dependence:

```python
def calculate_hurst_rs(series, min_chunk_size=8):
    """
    E[R(n)/S(n)] ~ n^H
    
    Where:
    - R(n) = max(cumulative deviation) - min(cumulative deviation)
    - S(n) = standard deviation of chunk
    - H = slope of log-log regression
    """
    scales = [8, 16, 32, 64, ...]  # Powers of 2
    for scale in scales:
        chunks = split_series(series, scale)
        for chunk in chunks:
            R = range(cumsum(chunk - mean(chunk)))
            S = std(chunk)
            rs_values.append(R / S)
    
    # Hurst = slope of log(scale) vs log(avg_rs)
    return linregress(log(scales), log(avg_rs)).slope
```

**Interpretation Table**:

| Hurst Value | Market Behavior | Trading Implication |
|-------------|-----------------|---------------------|
| 0.0 - 0.4 | Strong mean reversion | Fade extremes |
| 0.4 - 0.5 | Weak mean reversion | Slight fade bias |
| 0.5 | Random walk | No edge |
| 0.5 - 0.6 | Weak persistence | Slight momentum bias |
| 0.6 - 1.0 | Strong persistence | Trend following |

---

### 2. Hill Estimator with Bootstrap

Adds confidence intervals to the base Hill estimator:

```python
def hill_estimator_bootstrap(data, tail_fraction=0.05):
    """
    Returns (α, standard_error)
    
    Bootstrap procedure:
    1. Calculate base α from tail
    2. Resample tail with replacement N times
    3. Recalculate α for each resample
    4. Standard error = std(α_samples)
    """
    base_alpha = hill_estimator(data, tail_fraction)
    
    for _ in range(BOOTSTRAP_ITERATIONS):
        resampled_tail = np.random.choice(tail, size=len(tail), replace=True)
        alpha_samples.append(hill_estimator_on_resample(resampled_tail))
    
    return base_alpha, np.std(alpha_samples)
```

**Interpretation**:
- Low σ_α: Power law hypothesis supported
- High σ_α: Tail behavior inconsistent, possibly mixed distribution

---

### 3. Hawkes Cascade Proxy

Measures temporal clustering of extreme events:

```python
def hawkes_cascade_proxy(returns_abs, threshold_quantile=0.98, decay=0.1):
    """
    Simplified Hawkes intensity proxy.
    
    Score = Σ exp(-λ × (t_now - t_event))  for all past events
    
    Where:
    - t_event = timestamp of extreme event (|return| > 98th percentile)
    - λ = decay rate (how fast influence fades)
    """
    threshold = np.quantile(returns_abs, threshold_quantile)
    event_times = np.where(returns_abs > threshold)[0]
    ages = current_time - event_times
    return np.sum(np.exp(-decay * ages))
```

**Interpretation**:
- High cascade score: Many recent extreme events → self-excitation
- Low cascade score: Extreme events are isolated → no clustering

---

## ⚙️ Configuration

```python
# Random Seed
RANDOM_SEED = 99

# Simulation Parameters
SIM_N_BARS = 6000         # Number of bars to generate
SIM_LEVY_ALPHA = 1.7      # Lévy stable distribution α (< 2 = infinite variance)

# Hurst Analysis
MIN_HURST_WINDOW = 100    # Minimum window for H calculation

# Bootstrap Parameters
BOOTSTRAP_ITERATIONS = 50 # Number of resamples for CI

# Hawkes Parameters
HAWKES_DECAY = 0.1        # Exponential decay rate λ
EXTREME_QUANTILE = 0.98   # Definition of "extreme" (98th percentile)
```

---

## 🚀 Usage

### Basic Execution

```bash
python powerlaw_extremes.py
```

### Expected Output

```
---------------------------------------------------------
      POWER LAW EXTREMES RESEARCH (EVT, HURST)           
---------------------------------------------------------
2026-01-08 20:00:00 [INFO] Initializing Extremes & EVT Research...
2026-01-08 20:00:00 [INFO] Generating Levy Flight Data (N=6000, α=1.7)...
2026-01-08 20:00:01 [INFO] Running Rolling EVT Analysis...
2026-01-08 20:00:02 [INFO] Bar 1000 | H=0.62 | α=1.83±0.21 | Casc=4.52
2026-01-08 20:00:03 [INFO] Bar 2000 | H=0.58 | α=1.79±0.18 | Casc=6.31
...
=== EXTREMES SUMMARY ===
Avg Hurst: 0.61
Avg Alpha: 1.81
```

### Output Files

| File | Description |
|------|-------------|
| `powerlaw_extremes_results.png` | 4-panel chart: Price, Hurst, Alpha±CI, Cascade |

---

## 📊 Output Visualization

The script generates a 4-panel chart:

| Panel | Metric | Key Features |
|-------|--------|--------------|
| 1 | Price Path | Lévy flight trajectory |
| 2 | Hurst Exponent | Rolling H with 0.5 threshold |
| 3 | Alpha (Hill) | Error bars from bootstrap |
| 4 | Cascade Score | Bar chart of clustering intensity |

---

## 🔴 Known Vulnerabilities

### High Severity

| ID | Issue | Location | Risk | Fix |
|----|-------|----------|------|-----|
| V1 | Division by zero in R/S | Line 129-132 | Crash | Guard `if S == 0` |
| V2 | Hardcoded random seed | Line 34, 181 | Reproducibility lock | Environment variable |
| V3 | Large array in memory | Line 249-283 | OOM for large N | Streaming/chunked output |

### Medium Severity

| ID | Issue | Location | Risk | Fix |
|----|-------|----------|------|-----|
| V4 | Bootstrap threshold edge case | Line 190-191 | Silent skip | Log skipped iterations |
| V5 | No bounds on Lévy clipping | Line 75 | Data loss | Configurable clip range |
| V6 | Hardcoded output path | Line 326 | Write failure | Use `OUTPUT_DIR` env var |

### Low Severity

| ID | Issue | Location | Risk | Fix |
|----|-------|----------|------|-----|
| V7 | Unused `min_chunk_size` param | Line 90, 96 | Dead code | Remove or document |
| V8 | Empty results possible | Line 201-202 | NaN propagation | Explicit handling |

---

### Detailed Fixes

```python
# V1 FIX: Safe division in R/S calculation
if S == 0:
    logger.debug(f"Zero std in chunk {i} at scale {curr_n}")
    rs_val = np.nan  # Explicit NaN instead of 0
else:
    rs_val = R / S

# V2 FIX: Configurable seed
import os
RANDOM_SEED = int(os.environ.get('RANDOM_SEED', 99))

# V3 FIX: Generator-based results
def run_research_streaming():
    """Yield results one at a time to avoid OOM."""
    for i in range(window, len(df), step):
        result = calculate_metrics(i)
        yield result
        
# Save incrementally
with open('results.jsonl', 'a') as f:
    for r in run_research_streaming():
        f.write(json.dumps(r) + '\n')

# V4 FIX: Log skipped bootstrap iterations
if len(valid_sample) < 10:
    logger.debug(f"Bootstrap iteration skipped: only {len(valid_sample)} samples > threshold")
    continue

# V5 FIX: Configurable clipping
LEVY_CLIP_MIN = float(os.environ.get('LEVY_CLIP_MIN', -0.05))
LEVY_CLIP_MAX = float(os.environ.get('LEVY_CLIP_MAX', 0.05))
steps = np.clip(steps, LEVY_CLIP_MIN, LEVY_CLIP_MAX)
```

---

## 📚 Mathematical Background

### Lévy Stable Distributions

The characteristic function of a stable distribution:

$$\phi(t) = \exp\left[-|ct|^\alpha \left(1 - i\beta \text{sgn}(t) \tan\frac{\pi\alpha}{2}\right)\right]$$

For α = 1.7 (our simulation), variance is infinite but mean exists.

### Rescaled Range Statistic

$$\frac{R(n)}{S(n)} = \frac{\max(0, W_1, ..., W_n) - \min(0, W_1, ..., W_n)}{\sqrt{\frac{1}{n}\sum_{i=1}^{n}(X_i - \bar{X})^2}}$$

Where $W_k = \sum_{i=1}^{k}(X_i - \bar{X})$.

### Hawkes Process Intensity

$$\lambda(t) = \mu + \sum_{t_i < t} \alpha e^{-\beta(t - t_i)}$$

Our proxy approximates this with a fixed decay rate.

---

## 📚 References

1. Hurst, H.E. (1951). "Long-term storage capacity of reservoirs"
2. Embrechts, P. et al. (1997). "Modelling Extremal Events for Insurance and Finance"
3. Hawkes, A.G. (1971). "Spectra of some self-exciting and mutually exciting point processes"
4. Clauset, A., Shalizi, C.R., Newman, M.E.J. (2009). "Power-Law Distributions in Empirical Data"

---

## ⚠️ Disclaimer

**FOR RESEARCH AND EDUCATIONAL PURPOSES ONLY**

This code:
- Is NOT suitable for live trading
- Provides NO guarantees of accuracy
- Should NOT be used for financial decisions
- Is provided "as-is" without warranty

---

*Last Updated: January 2026*
