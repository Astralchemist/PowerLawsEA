# 🎯 Power Law Criticality Detector

> **Module**: `powerlaw_criticality.py`  
> **Version**: 0.5.1  
> **Status**: Research Only

---

## 📖 Overview

This module implements a **Power Law Criticality Detection Framework** that identifies distinct market regimes based on the statistical properties of return distributions. It combines three analytical dimensions:

1. **Tail Index (α)** via Hill Estimator
2. **Volatility Compression** via Bollinger Band percentile ranking
3. **Order Flow Imbalance** via Directional Tick Bias

---

## 🧠 Core Concepts

### What is "Criticality"?

In statistical physics, **criticality** refers to a system state near a phase transition—poised between order and chaos. In financial markets:

- **Pre-critical states** exhibit low volatility and normal distributions
- **Critical states** show fat-tailed distributions prone to extreme moves
- **Chaotic states** indicate breakdown of normal market mechanics

### The Power Law Connection

Returns in critical markets follow power law distributions:

$$P(X > x) \sim x^{-\alpha}$$

- **α > 3**: Finite variance (normal market)
- **α < 3**: Infinite variance (unstable)
- **α < 2**: Infinite mean (chaotic, Lévy flights)

---

## 🏗️ Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                    SYNTHETIC DATA GENERATOR                      │
│              (Jump Diffusion with Fat Tails)                    │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                     ROLLING ANALYSIS ENGINE                      │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐          │
│  │    HILL      │  │  VOLATILITY  │  │   VOLUME     │          │
│  │  ESTIMATOR   │  │ COMPRESSION  │  │  IMBALANCE   │          │
│  │   (α calc)   │  │  (BB width)  │  │ (tick bias)  │          │
│  └──────────────┘  └──────────────┘  └──────────────┘          │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│              DETERMINISTIC STATE MACHINE                         │
│  ┌────────┐  ┌────────────┐  ┌──────────┐  ┌──────────┐  ┌─────┐│
│  │ NORMAL │→ │ COMPRESSED │→ │ UNSTABLE │→ │ CRITICAL │→ │CHAOS││
│  └────────┘  └────────────┘  └──────────┘  └──────────┘  └─────┘│
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
                     📊 Visualization
```

---

## 📐 Algorithms

### 1. Hill Estimator

The Hill Estimator calculates the tail index from order statistics:

```python
def hill_estimator(data, tail_fraction=0.05):
    """
    α = 1 / mean(log(X_i / X_{k+1}))  for i = 1..k
    """
    k = int(len(data) * tail_fraction)
    sorted_data = np.sort(data)[::-1]
    threshold = sorted_data[k]
    log_ratios = np.log(sorted_data[:k] / threshold)
    return 1.0 / np.mean(log_ratios)
```

**Parameters**:
| Parameter | Default | Description |
|-----------|---------|-------------|
| `LOOKBACK_ALPHA` | 500 | Window size for α calculation |
| `MIN_TAIL_SIZE` | 50 | Minimum samples required in tail |
| `TAIL_PERCENTILE` | 0.05 | Top 5% considered as "tail" |

---

### 2. Volatility Compression

Measures current Bollinger Band width as a percentile of recent history:

```python
def calculate_volatility_compression(closes, period=20, lookback=100):
    """
    BB Width = 4 * σ / μ
    Compression = percentile_rank(current_width, historical_widths)
    """
    rolling_std = closes.rolling(period).std()
    rolling_mean = closes.rolling(period).mean()
    bb_width = (4 * rolling_std) / rolling_mean
    return bb_width.rolling(lookback).apply(percentile_rank)
```

**Interpretation**:
- Low percentile (< 20%) = Compressed = Potential breakout imminent
- High percentile = Extended = Normal volatility

---

### 3. Directional Tick Bias (Volume Imbalance)

Proxies order flow without bid/ask data:

```python
def calculate_imbalance(df, period):
    """
    Imbalance = (BuyVol - SellVol) / TotalVol
    Where: BuyVol = volume when close > open
    """
    buy_vol = np.where(df['close'] > df['open'], df['tick_volume'], 0)
    sell_vol = np.where(df['close'] < df['open'], df['tick_volume'], 0)
    return rolling_sum(buy_vol - sell_vol) / rolling_sum(total_vol)
```

---

### 4. Regime State Machine

Deterministic logic for regime classification:

```python
def determine_regime(alpha, compression, imbalance):
    if alpha < 2.0:  return CHAOTIC      # Lévy flight territory
    if alpha < 2.5:  return CRITICAL     # Fat tails dominant
    if alpha < 3.0 or abs(imbalance) > 0.6: return UNSTABLE
    if compression < 0.20: return COMPRESSED  # Volatility squeeze
    return NORMAL
```

---

## ⚙️ Configuration

```python
# Simulation Parameters
SIM_N_BARS = 5000        # Number of synthetic bars
SIM_DRIFT = 0.0001       # Mean return per bar
SIM_VOLW = 0.01          # Base volatility
SIM_JUMP_PROB = 0.01     # Probability of jump per bar
SIM_JUMP_SIZE = 0.05     # Mean jump magnitude

# Analysis Parameters
LOOKBACK_ALPHA = 500     # Hill estimator window
MIN_TAIL_SIZE = 50       # Minimum tail samples
TAIL_PERCENTILE = 0.05   # Top 5% as tail
LOOKBACK_VOL = 50        # Volatility lookback
LOOKBACK_IMB = 20        # Imbalance lookback

# Threshold Parameters
ALPHA_STABLE = 3.0       # Above = thin tails
ALPHA_CRITICAL = 2.5     # Below = fat tails
ALPHA_CHAOTIC = 2.0      # Below = infinite variance
COMPRESSION_THRESHOLD = 0.20  # 20th percentile = compressed
```

---

## 🚀 Usage

### Basic Execution

```bash
python powerlaw_criticality.py
```

### Expected Output

```
---------------------------------------------------------
   POWER LAW CRITICALITY DETECTOR (RESEARCH PROTOTYPE)   
---------------------------------------------------------
2026-01-08 20:00:00 [INFO] Initializing Power Law Criticality Research...
2026-01-08 20:00:00 [INFO] Generating synthetic data (N=5000)...
2026-01-08 20:00:01 [INFO] Starting Rolling Analysis...
2026-01-08 20:00:01 [INFO] Processed bar 1000/5000 | Alpha: 2.87 | State: UNSTABLE
2026-01-08 20:00:02 [INFO] Processed bar 2000/5000 | Alpha: 3.12 | State: NORMAL
...
2026-01-08 20:00:05 [INFO] Analysis Complete. Generating Report...

=== REGIME STATISTICS ===
NORMAL       2847
UNSTABLE      891
CRITICAL      412
COMPRESSED    234
CHAOTIC       116

=== ALPHA STATS ===
Mean Alpha: 2.9432
Min Alpha:  1.6721
```

### Output Files

| File | Description |
|------|-------------|
| `powerlaw_criticality_results.png` | Multi-panel chart: Price by regime, Alpha trace, Imbalance |

---

## 📊 Output Visualization

The script generates a 3-panel chart:

1. **Panel 1**: Price colored by regime state (scatter overlay)
2. **Panel 2**: Rolling Alpha with critical thresholds
3. **Panel 3**: Imbalance & Volatility compression metrics

---

## 🔴 Known Vulnerabilities

### Critical
| ID | Issue | Location | Fix |
|----|-------|----------|-----|
| V1 | Hardcoded seed | Line 39 | Use `os.environ.get('RANDOM_SEED')` |
| V2 | Division by zero | Line 211 | Guard with `np.errstate` |
| V3 | Unbounded list growth | Line 256 | Pre-allocate results array |

### Medium
| ID | Issue | Location | Fix |
|----|-------|----------|-----|
| V4 | Silent NaN default | Line 219-220 | Add `UNKNOWN` state + logging |
| V5 | Hardcoded file path | Line 361 | Use configurable `OUTPUT_DIR` |
| V6 | No config validation | Config block | Add `validate_config()` |

### Detailed Fixes

```python
# V1 FIX: Configurable seed
import os
RANDOM_SEED = int(os.environ.get('RANDOM_SEED', 42))

# V2 FIX: Safe division
with np.errstate(divide='ignore', invalid='ignore'):
    imbalance = np.divide(
        (buy_vol_s - sell_vol_s), 
        total_vol,
        where=total_vol != 0,
        out=np.zeros_like(buy_vol_s)
    )

# V3 FIX: Pre-allocation
n_results = len(df) - start_idx
results = np.empty(n_results, dtype=object)

# V4 FIX: Explicit unknown state
class MarketState(Enum):
    UNKNOWN = "UNKNOWN"  # Add this
    NORMAL = "NORMAL"
    ...

def determine_regime(alpha, compression, imbalance):
    if np.isnan(alpha):
        logger.warning("Insufficient data for alpha calculation")
        return MarketState.UNKNOWN
    ...
```

---

## 📚 References

1. Hill, B.M. (1975). "A Simple General Approach to Inference About the Tail of a Distribution"
2. Sornette, D. (2003). "Why Stock Markets Crash: Critical Events in Complex Financial Systems"
3. Mandelbrot, B. (1963). "The Variation of Certain Speculative Prices"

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
