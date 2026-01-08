"""
powerlaw_criticality.py

RESEARCH ONLY — NOT SUITABLE FOR LIVE TRADING.

This script implements a "Power Law Criticality" detection framework.
It uses the Hill Estimator to calculate the tail index (Alpha) of return distributions
and combines it with volatility compression and volume imbalance metrics to infer
distinct market regimes (Criticality States).

Key Concepts:
- Alpha (α): The power law exponent of the tail. α < 3 implies infinite variance (fat tails).
             α < 2 implies infinite mean (very dangerous/chaotic).
- Criticality: A state of the market prone to phase transitions (crashes or explosive moves).
- Directional Tick Bias: A proxy for order flow imbalance using tick data.

Regimes:
- NORMAL:     High Alpha (> 3.0), Normal Volatility.
- COMPRESSED: Low Volatility (Price consolidation).
- UNSTABLE:   Falling Alpha, Rising Imbalance.
- CRITICAL:   Low Alpha (< 2.5), High Imbalance.
- CHAOTIC:    Extremely Low Alpha (< 2.0) or massive dislocation.
"""

import sys
import numpy as np
import pandas as pd
import scipy.stats as stats
import matplotlib.pyplot as plt
import logging
from dataclasses import dataclass
from typing import Tuple, List, Optional
from enum import Enum

# ==============================================================================
# CONFIGURATION
# ==============================================================================
LOG_LEVEL = logging.INFO
RANDOM_SEED = 42

# Simulation Settings
SIM_N_BARS = 5000
SIM_DRIFT = 0.0001
SIM_VOLW = 0.01  # Normal volatility
SIM_JUMP_PROB = 0.01
SIM_JUMP_SIZE = 0.05

# Criticality Settings
LOOKBACK_ALPHA = 500   # Sliding window for Alpha calc
MIN_TAIL_SIZE = 50     # Absolute min samples in tail
TAIL_PERCENTILE = 0.05 # Top 5% for Hill estimator
LOOKBACK_VOL = 50      # Volatility / Compression lookback
LOOKBACK_IMB = 20      # Imbalance lookback

ALPHA_STABLE = 3.0
ALPHA_CRITICAL = 2.5
ALPHA_CHAOTIC = 2.0

COMPRESSION_THRESHOLD = 0.20 # 20th percentile of BB width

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
# DATA STRUCTURES
# ==============================================================================

class MarketState(Enum):
    NORMAL = "NORMAL"
    COMPRESSED = "COMPRESSED"
    UNSTABLE = "UNSTABLE"
    CRITICAL = "CRITICAL"
    CHAOTIC = "CHAOTIC"

@dataclass
class CriticalityMetrics:
    timestamp: int
    price: float
    alpha: float
    compression: float # Percentile rank of width
    imbalance: float
    state: MarketState

# ==============================================================================
# CORE ALGORITHMS
# ==============================================================================

def generate_synthetic_data(n: int) -> pd.DataFrame:
    """
    Generates synthetic OHLCV data with fat tails (Jump Diffusion).
    """
    np.random.seed(RANDOM_SEED)
    
    # Geometric Brownian Motion component
    returns = np.random.normal(SIM_DRIFT, SIM_VOLW, n)
    
    # Add Jumps (Fat Tails)
    jumps = np.random.choice([0, 1, -1], size=n, p=[1 - 2*SIM_JUMP_PROB, SIM_JUMP_PROB, SIM_JUMP_PROB])
    returns += jumps * (np.random.exponential(SIM_JUMP_SIZE, n))
    
    price = 100 * np.exp(np.cumsum(returns))
    
    # Create somewhat realistic OHLC
    opens = price
    closes = price * (1 + np.random.normal(0, 0.001, n))
    highs = np.maximum(opens, closes) * (1 + np.abs(np.random.normal(0, 0.002, n)))
    lows = np.minimum(opens, closes) * (1 - np.abs(np.random.normal(0, 0.002, n)))
    
    # Synthetic Tick Volume (correlated with volatility)
    ranges = highs - lows
    volumes = np.abs(ranges / prices_to_returns(closes) * 1000).fillna(100).astype(int)
    volumes = np.maximum(volumes, 100) # Min floor volume
    
    df = pd.DataFrame({
        'open': opens,
        'high': highs,
        'low': lows,
        'close': closes,
        'tick_volume': volumes
    })
    return df

def prices_to_returns(prices: np.ndarray) -> np.ndarray:
    """Log returns."""
    return np.diff(np.log(prices), prepend=np.nan)

def hill_estimator(data: np.ndarray, tail_fraction: float = 0.05) -> float:
    """
    Calculates the Hill Estimator for the tail index (alpha).
    
    Args:
        data: Array of absolute returns.
        tail_fraction: Fraction of data to consider as 'tail'.
        
    Returns:
        alpha (float). Returns NaN if requirements not met.
    """
    # Filter zeros and NaNs
    data = data[np.isfinite(data) & (data > 0)]
    n = len(data)
    
    if n < MIN_TAIL_SIZE / tail_fraction:
        return np.nan # Not enough overall data to support tail requirement
        
    k = int(n * tail_fraction)
    if k < MIN_TAIL_SIZE:
        return np.nan
        
    # Sort: descending order
    sorted_data = np.sort(data)[::-1]
    
    # Hill Estimator Formula:
    # alpha = 1 / ( (1/k) * sum( log(x_i / x_{k+1}) ) ) for i=1 to k
    
    tail_samples = sorted_data[:k]
    threshold = sorted_data[k] # x_{k+1} essentially (using k because 0-index)
    
    # Careful with threshold <= 0, though data>0 check handles it
    if threshold <= 0:
        return np.nan
        
    log_ratios = np.log(tail_samples / threshold)
    mean_log_ratio = np.mean(log_ratios)
    
    if mean_log_ratio <= 0:
        return np.nan
        
    alpha = 1.0 / mean_log_ratio
    return alpha

def calculate_volatility_compression(closes: pd.Series, period: int = 20, lookback: int = 100) -> pd.Series:
    """
    Calculates volatility compression as the percentile rank of current BB Width 
    relative to history.
    """
    rolling_std = closes.rolling(period).std()
    rolling_mean = closes.rolling(period).mean()
    bb_width = (4 * rolling_std) / rolling_mean
    
    # Rolling percentile
    percentile_rank = bb_width.rolling(lookback).apply(
        lambda x: stats.percentileofscore(x, x.iloc[-1]) / 100.0,
        raw=False
    )
    return percentile_rank

def calculate_imbalance(df: pd.DataFrame, period: int) -> pd.Series:
    """
    Directional Tick Bias.
    Proxy: (BuyVol - SellVol) / TotalVol
    Since we don't have Bid/Ask, we use Close > Open as Buy Tick proxy.
    """
    
    # vectorized assignment
    buy_vol = np.where(df['close'] > df['open'], df['tick_volume'], 
                       np.where(df['close'] == df['open'], df['tick_volume'] * 0.5, 0))
    sell_vol = np.where(df['close'] < df['open'], df['tick_volume'], 
                       np.where(df['close'] == df['open'], df['tick_volume'] * 0.5, 0))
    
    buy_vol_s = pd.Series(buy_vol).rolling(period).sum()
    sell_vol_s = pd.Series(sell_vol).rolling(period).sum()
    
    total_vol = buy_vol_s + sell_vol_s
    imbalance = (buy_vol_s - sell_vol_s) / total_vol.replace(0, 1) # Avoid div/0
    
    return imbalance

def determine_regime(alpha: float, compression: float, imbalance: float) -> MarketState:
    """
    Deterministic State Machine for Criticality.
    """
    if np.isnan(alpha):
        return MarketState.NORMAL # Default to normal if insufficient data
        
    # CHAOTIC: Extremely fat tails
    if alpha < ALPHA_CHAOTIC:
        return MarketState.CHAOTIC
        
    # CRITICAL: Fat tails, market fragile
    if alpha < ALPHA_CRITICAL:
        return MarketState.CRITICAL
        
    # UNSTABLE: Transition zone or High Imbalance with medium alpha
    if alpha < ALPHA_STABLE or abs(imbalance) > 0.6:
        return MarketState.UNSTABLE
        
    # COMPRESSED: Normal tails but price range squeezed (often precedes explosion)
    if compression < COMPRESSION_THRESHOLD:
        return MarketState.COMPRESSED
        
    # NORMAL: Thin tails, normal volatility
    return MarketState.NORMAL

# ==============================================================================
# MAIN ENGINE
# ==============================================================================

def run_analysis():
    logger.info("Initializing Power Law Criticality Research...")
    
    # 1. Load / Generate Data
    logger.info(f"Generating synthetic data (N={SIM_N_BARS})...")
    df = generate_synthetic_data(SIM_N_BARS)
    
    # 2. Pre-calculate Returns
    # Using log returns for alpha calc
    returns_abs = np.abs(prices_to_returns(df['close'].values))
    
    results = []
    
    logger.info("Starting Rolling Analysis...")
    
    # Pre-calc columns to avoid doing it in loop if possible, 
    # but Hill requires sliding window of exact returns array.
    comp_series = calculate_volatility_compression(df['close'], period=20, lookback=LOOKBACK_VOL)
    imb_series = calculate_imbalance(df, period=LOOKBACK_IMB)
    
    # Walk forward
    # Start where we have enough data
    start_idx = max(LOOKBACK_ALPHA, LOOKBACK_VOL + 20)
    
    for i in range(start_idx, len(df)):
        # Alpha Calculation
        # Window: [i - LOOKBACK + 1 : i + 1]
        window_returns = returns_abs[i - LOOKBACK_ALPHA + 1 : i + 1]
        
        current_alpha = hill_estimator(window_returns, tail_fraction=TAIL_PERCENTILE)
        current_comp = comp_series.iloc[i]
        current_imb = imb_series.iloc[i]
        bar_time = i # Using index as proxy for time in synthetic
        
        state = determine_regime(current_alpha, current_comp, current_imb)
        
        metric = CriticalityMetrics(
            timestamp=bar_time,
            price=df['close'].iloc[i],
            alpha=current_alpha,
            compression=current_comp,
            imbalance=current_imb,
            state=state
        )
        results.append(metric)
        
        if i % 1000 == 0:
            logger.info(f"Processed bar {i}/{len(df)} | Alpha: {current_alpha:.2f} | State: {state.value}")

    # 3. Visualization / Reporting
    logger.info("Analysis Complete. Generating Report...")
    
    stats_df = pd.DataFrame([vars(r) for r in results])
    
    # Basic Stats
    logger.info("\n=== REGIME STATISTICS ===")
    logger.info(stats_df['state'].value_counts())
    
    logger.info("\n=== ALPHA STATS ===")
    logger.info(f"Mean Alpha: {stats_df['alpha'].mean():.4f}")
    logger.info(f"Min Alpha:  {stats_df['alpha'].min():.4f}")
    
    plot_results(df, stats_df)

def plot_results(price_df, stats_df):
    """
    Plots Price colored by Regime, Alpha, and Imbalance.
    """
    # Align indices
    # stats_df index corresponds to 0..N, but 'timestamp' is the original df index
    stats_df.set_index('timestamp', inplace=True)
    plot_data = price_df.join(stats_df, how='inner')
    
    fig, (ax1, ax2, ax3) = plt.subplots(3, 1, figsize=(12, 12), sharex=True)
    
    # Plot 1: Price colored by State
    # We'll plot uniform gray line first, then scatter points for states to make it visible
    ax1.plot(plot_data.index, plot_data['close'], color='gray', alpha=0.5, label='Price')
    
    colors = {
        MarketState.NORMAL: 'green',
        MarketState.COMPRESSED: 'blue',
        MarketState.UNSTABLE: 'orange',
        MarketState.CRITICAL: 'red',
        MarketState.CHAOTIC: 'purple'
    }
    
    for state, color in colors.items():
        mask = plot_data['state'] == state
        if mask.any():
            ax1.scatter(plot_data.index[mask], plot_data['close'][mask], 
                       s=10, c=color, label=state.value, zorder=2)
            
    ax1.set_title("Price Evolution & Criticality Regimes")
    ax1.legend(loc='upper left')
    ax1.grid(True, alpha=0.3)
    
    # Plot 2: Alpha
    ax2.plot(plot_data.index, plot_data['alpha'], color='black', linewidth=1)
    ax2.axhline(ALPHA_STABLE, color='green', linestyle='--')
    ax2.axhline(ALPHA_CRITICAL, color='red', linestyle='--')
    ax2.set_ylabel("Alpha (Tail Index)")
    ax2.set_title("Power Law Alpha (Hill Estimator)")
    ax2.grid(True)
    
    # Plot 3: Compression & Imbalance
    ax3.plot(plot_data.index, plot_data['imbalance'], color='teal', alpha=0.6, label='Imbalance')
    ax3.plot(plot_data.index, plot_data['compression'], color='orange', alpha=0.6, label='Width Percentile')
    ax3.axhline(0, color='black', linestyle='-')
    ax3.axhline(COMPRESSION_THRESHOLD, color='orange', linestyle='--', label='Comp Thresh')
    ax3.set_ylabel("Metrics")
    ax3.set_title("Market Internals (Imbalance & Volatility)")
    ax3.legend()
    ax3.grid(True)
    
    plt.tight_layout()
    plt.savefig('powerlaw_criticality_results.png')
    logger.info("Chart saved to powerlaw_criticality_results.png")

if __name__ == "__main__":
    print("---------------------------------------------------------")
    print("   POWER LAW CRITICALITY DETECTOR (RESEARCH PROTOTYPE)   ")
    print("---------------------------------------------------------")
    run_analysis()
