"""
powerlaw_extremes.py

RESEARCH ONLY — NOT SUITABLE FOR LIVE TRADING.

This script implements Extreme Value Theory (EVT) analysis and long-memory detection.
It focuses on the statistical properties of extreme events rather than regime state.

Key Algorithms:
1. Hurst Exponent (R/S Analysis): Detects persistence (long memory) in time series.
   H = 0.5: Brownian motion (random walk).
   H > 0.5: Persistent (trending/mean-averting).
   H < 0.5: Anti-persistent (mean-reverting).

2. Hill Estimator with Bootstrap: A more robust Alpha calculation that estimates
   confidence intervals to check for convergence.

3. Hawkes Process Proxy: Estimates 'Cascade Probability' by measuring the clustering
   of extreme events in time. If big moves beget big moves, the market is endogenous.
"""

import sys
import numpy as np
import pandas as pd
import scipy.stats as stats
import matplotlib.pyplot as plt
import logging
from typing import Tuple, List, Dict

# ==============================================================================
# CONFIGURATION
# ==============================================================================
LOG_LEVEL = logging.INFO
RANDOM_SEED = 99

# Simulation Settings
SIM_N_BARS = 6000
# Levy flight parameters (alpha < 2 implies infinite variance)
SIM_LEVY_ALPHA = 1.7 

# Analysis Settings
MIN_HURST_WINDOW = 100
BOOTSTRAP_ITERATIONS = 50
HAWKES_DECAY = 0.1     # Decay rate for cascade kernel
EXTREME_QUANTILE = 0.98 # Definition of "Extreme Event"

# ==============================================================================
# LOGGING SETUP
# ==============================================================================
logging.basicConfig(
    level=LOG_LEVEL,
    format='%(asctime)s [%(levelname)s] %(message)s',
    handlers=[logging.StreamHandler(sys.stdout)]
)
logger = logging.getLogger(__name__)

# ==============================================================================
# CORE ALGORITHMS
# ==============================================================================

def generate_levy_flight_data(n: int) -> pd.DataFrame:
    """
    Generates a Levy Flight path (heavy-tailed random walk).
    """
    np.random.seed(RANDOM_SEED)
    
    # Generate steps from a stable distribution (Levy)
    # levy_stable.rvs(alpha, beta, loc, scale, size)
    # Alpha = SIM_LEVY_ALPHA (1.7)
    # Beta = 0 (symmetric)
    steps = stats.levy_stable.rvs(SIM_LEVY_ALPHA, 0, loc=0, scale=0.001, size=n)
    
    # Cap extreme outliers to avoid blowing up floating point logic in simple sims
    # (Real markets have limits, levy flights don't)
    steps = np.clip(steps, -0.05, 0.05)
    
    price = 100 * np.exp(np.cumsum(steps))
    
    # Create simple OHLC
    closes = price
    opens = np.roll(closes, 1)
    opens[0] = closes[0]
    
    df = pd.DataFrame({
        'close': closes,
        'return': steps
    })
    return df

def calculate_hurst_rs(series: np.ndarray, min_chunk_size: int = 8) -> float:
    """
    Calculates the Hurst Exponent using Rescaled Range (R/S) Analysis.
    """
    series = np.array(series)
    N = len(series)
    if N < min_chunk_size * 2:
        return 0.5
        
    # Scales to split data into d chunks
    # We want chunks from length 8 up to N/2
    min_scale = min_chunk_size
    max_scale = N // 2
    
    scales = []
    rs_values = []
    
    # Powers of 2 scale approximation
    curr_n = min_scale
    while curr_n <= max_scale:
        # Number of chunks
        num_chunks = N // curr_n
        
        # Calculate R/S for each chunk
        avg_rs = 0
        for i in range(num_chunks):
            chunk = series[i*curr_n : (i+1)*curr_n]
            mean = np.mean(chunk)
            
            # Cumulative deviation from mean
            y = chunk - mean
            z = np.cumsum(y)
            
            # Range
            R = np.max(z) - np.min(z)
            
            # Standard Deviation
            S = np.std(chunk, ddof=1)
            
            if S == 0:
                rs_val = 0 # Avoid div/0
            else:
                rs_val = R / S
                
            avg_rs += rs_val
            
        avg_rs /= num_chunks
        
        if avg_rs > 0:
            scales.append(curr_n)
            rs_values.append(avg_rs)
            
        curr_n *= 2
        
    if len(scales) < 3:
        return 0.5
        
    # Log-log regression
    # log(R/S) ~ H * log(n) + C
    slope, _, _, _, _ = stats.linregress(np.log(scales), np.log(rs_values))
    
    return slope

def hill_estimator_bootstrap(data: np.ndarray, tail_fraction: float = 0.05) -> Tuple[float, float]:
    """
    Calculates Alpha and its Bootstrap Standard Error.
    Returns (Alpha, StdErr).
    StdErr close to 0 implies stable estimation. High StdErr implies strict power law hypothesis violated.
    """
    data = data[np.isfinite(data) & (data > 0)]
    n = len(data)
    k = int(n * tail_fraction)
    
    if k < 20: return np.nan, np.nan
    
    sorted_data = np.sort(data)[::-1]
    
    # Base Estimate
    def calc_hill(vals):
        threshold = vals[-1]
        if threshold <= 0: return np.nan
        means = np.mean(np.log(vals / threshold))
        if means <= 0: return np.nan
        return 1.0 / means

    tail_data = sorted_data[:k]
    base_alpha = calc_hill(tail_data)
    
    # Bootstrap
    # Resample tail events with replacement
    alpha_samples = []
    rng = np.random.default_rng(RANDOM_SEED)
    
    for _ in range(BOOTSTRAP_ITERATIONS):
        sample = rng.choice(tail_data, size=len(tail_data), replace=True)
        # Re-sort sample? Hill just needs values > threshold. 
        # But for strictly correct bootstrap of the estimator logic, we should treat sample as the tail.
        # However, threshold definition changes if we resample strictly.
        # Here we fix threshold to the original threshold and resample excesses.
        
        threshold = sorted_data[k] # fixed threshold
        if threshold <= 0: continue
        
        # Filter just in case resampling picked weirdly or strictly > threshold
        valid_sample = sample[sample > threshold] 
        if len(valid_sample) < 10: continue
        
        means = np.mean(np.log(sample / threshold)) # Standard Hill on resampled x
        if means > 0:
            alpha_samples.append(1.0 / means)
            
    if len(alpha_samples) < 5:
        return base_alpha, np.nan
        
    std_err = np.std(alpha_samples)
    return base_alpha, std_err

def hawkes_cascade_proxy(returns_abs: np.ndarray, 
                         threshold_quantile: float = 0.98, 
                         decay: float = 0.1) -> float:
    """
    Calculates a 'Cascade Score' based on the temporal clustering of extreme events.
    Simple self-exciting proxy:
    Score = Sum( exp(-decay * (t_now - t_event)) ) for all past events
    """
    limit = np.quantile(returns_abs, threshold_quantile)
    
    # Find indices of events
    event_indices = np.where(returns_abs > limit)[0]
    
    if len(event_indices) == 0:
        return 0.0
        
    current_time = len(returns_abs)
    
    # Calculate influence
    # Influence = exp(-decay * age)
    ages = current_time - event_indices
    influences = np.exp(-decay * ages)
    
    total_influence = np.sum(influences)
    return total_influence

# ==============================================================================
# MAIN ENGINE
# ==============================================================================

def run_research():
    logger.info("Initializing Extremes & EVT Research...")
    
    # 1. Generate Data
    logger.info(f"Generating Levy Flight Data (N={SIM_N_BARS}, α={SIM_LEVY_ALPHA})...")
    df = generate_levy_flight_data(SIM_N_BARS)
    
    returns_abs = np.abs(df['return'].values)
    
    # 2. Rolling Analysis
    logger.info("Running Rolling EVT Analysis...")
    
    results = {
        'timestamp': [],
        'hurst': [],
        'alpha_b': [], # Bootstrapped Alpha
        'alpha_err': [],
        'cascade': []
    }
    
    window = 500
    step = 50 # Speed up by skipping
    
    for i in range(window, len(df), step):
        # Slice data
        sub_returns = returns_abs[i-window : i]
        
        # Hurst
        # Use simple returns or log returns? Usually log returns for Hurst
        # But here 'sub_returns' is abs(returns). Hurst needs signed returns for trend detection.
        # Let's get signed returns.
        sub_returns_signed = df['return'].values[i-window : i]
        h_val = calculate_hurst_rs(sub_returns_signed)
        
        # Hill Bootstrap
        alpha, err = hill_estimator_bootstrap(sub_returns, tail_fraction=0.05)
        
        # Hawkes (uses whole history approx in window for locality)
        # Or just clustering within the window?
        # Let's assess "current" cascade potential based on recent window events
        casc = hawkes_cascade_proxy(sub_returns, threshold_quantile=EXTREME_QUANTILE, decay=HAWKES_DECAY)
        
        results['timestamp'].append(i)
        results['hurst'].append(h_val)
        results['alpha_b'].append(alpha)
        results['alpha_err'].append(err)
        results['cascade'].append(casc)
        
        if i % 1000 == 0:
            logger.info(f"Bar {i} | H={h_val:.2f} | α={alpha:.2f}±{err:.2f} | Casc={casc:.2f}")

    # 3. Report
    res_df = pd.DataFrame(results)
    
    logger.info("\n=== EXTREMES SUMMARY ===")
    logger.info(f"Avg Hurst: {res_df['hurst'].mean():.2f}")
    logger.info(f"Avg Alpha: {res_df['alpha_b'].mean():.2f}")
    
    plot_extremes(df, res_df)

def plot_extremes(df, res_df):
    
    fig, axes = plt.subplots(4, 1, figsize=(10, 14), sharex=False)
    
    # Price
    # Map timestamps to price index
    axes[0].plot(df.index, df['close'], color='black')
    axes[0].set_title("Levy Flight Price Path")
    axes[0].grid(True)
    
    # Hurst
    axes[1].plot(res_df['timestamp'], res_df['hurst'], color='blue')
    axes[1].axhline(0.5, color='red', linestyle='--')
    axes[1].set_title("Hurst Exponent (Long Memory)")
    axes[1].set_ylabel("H")
    axes[1].set_ylim(0, 1)
    
    # Alpha
    axes[2].errorbar(res_df['timestamp'], res_df['alpha_b'], 
                     yerr=res_df['alpha_err'], fmt='o', markersize=2, 
                     ecolor='gray', alpha=0.5, color='green')
    axes[2].set_title("Tail Alpha (Hill + Bootstrap Error)")
    axes[2].axhline(2.0, color='red', linestyle='--')
    
    # Cascade
    axes[3].bar(res_df['timestamp'], res_df['cascade'], width=50, color='orange')
    axes[3].set_title("Cascade Potential (Hawkes Proxy)")
    
    plt.tight_layout()
    plt.savefig('powerlaw_extremes_results.png')
    logger.info("Saved powerlaw_extremes_results.png")

if __name__ == "__main__":
    print("---------------------------------------------------------")
    print("      POWER LAW EXTREMES RESEARCH (EVT, HURST)           ")
    print("---------------------------------------------------------")
    run_research()
