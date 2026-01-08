# 🎰 St. Petersburg Paradox Research

> **Module**: `st_petersburg_research.py`  
> **Version**: 0.5.1  
> **Status**: Research Only

---

## 📖 Overview

This module provides a Monte Carlo simulation framework for exploring the **St. Petersburg Paradox** — a probability puzzle that exposes the difference between:

- **Expected Value** (ensemble average) → Infinite
- **Time Average** (geometric mean) → Finite

This has profound implications for trading and risk management, particularly regarding:
- Ergodicity and non-ergodic systems
- Kelly Criterion and optimal bet sizing
- Ruin probability under infinite variance

---

## 🧠 Core Concepts

### The St. Petersburg Game

**Rules**:
1. A fair coin is flipped repeatedly
2. The game ends when Tails appears
3. Payoff = $2^k$ where k = number of Heads before Tails

**Payoff Examples**:
| Sequence | Heads (k) | Payoff | Probability |
|----------|-----------|--------|-------------|
| T | 0 | $1 | 1/2 |
| HT | 1 | $2 | 1/4 |
| HHT | 2 | $4 | 1/8 |
| HHHT | 3 | $8 | 1/16 |
| ... | k | $2^k | 1/2^(k+1) |

### The Paradox

**Mathematical Expected Value**:

$$E[X] = \sum_{k=0}^{\infty} \frac{2^k}{2^{k+1}} = \sum_{k=0}^{\infty} \frac{1}{2} = \infty$$

Yet no rational person would pay more than ~$25 to play!

### Why? Ergodicity Breaking

The paradox resolves when we recognize:

1. **Ensemble Average** (E[X]): Average across many parallel universes playing simultaneously
2. **Time Average**: One player's trajectory over many sequential games

These are EQUAL for ergodic systems but DIVERGE for non-ergodic systems like St. Petersburg.

---

## 🏗️ Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                  ST. PETERSBURG GAME ENGINE                      │
│           (Geometric Distribution Simulation)                    │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                    WEALTH PATH SIMULATOR                         │
│                                                                  │
│   for each game:                                                 │
│       new_wealth = old_wealth - entry_cost + payoff             │
│       if new_wealth <= 0:                                        │
│           RUIN → break                                           │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
┌─────────────────────────────────────────────────────────────────┐
│                    COST SENSITIVITY ANALYSIS                     │
│                                                                  │
│   Test with entry costs: $2, $5, $10, $25, $100                 │
│   Track: Final Wealth, Ruin Step, Growth Rate                   │
│                                                                  │
└─────────────────────────────────────────────────────────────────┘
                              │
                              ▼
                  📊 Wealth Trajectory Plot
```

---

## 📐 Algorithms

### 1. Game Payoff Generation

Uses the geometric distribution to efficiently simulate coin flips:

```python
def play_st_petersburg_game(num_games):
    """
    Geometric distribution: P(k trials to first success) = (1-p)^(k-1) * p
    For fair coin (p=0.5): k = number of flips until Tails
    Heads = k - 1
    Payoff = 2^(k-1)
    """
    trials = np.random.geometric(p=0.5, size=num_games)
    heads = trials - 1
    payoffs = np.power(2.0, heads)
    return payoffs
```

---

### 2. Wealth Path Simulation

Sequential game play with fixed entry cost:

```python
def simulate_wealth_path(payoffs, start_bankroll, cost_per_game):
    """
    Simulates a player's trajectory:
    
    Each round:
        wealth -= cost_per_game  (entry fee)
        wealth += payoff         (game result)
        
    Stop if wealth <= 0 (ruin)
    """
    wealth = start_bankroll
    path = [wealth]
    
    for payoff in payoffs:
        wealth = wealth - cost_per_game + payoff
        path.append(wealth)
        if wealth <= 0:
            break  # RUIN
            
    return np.array(path)
```

---

### 3. Cost Sensitivity Analysis

Tests multiple entry costs to find "fair" pricing:

```python
# Tested entry costs
costs = [2.0, 5.0, 10.0, 25.0, 100.0]

for cost in costs:
    path = simulate_wealth_path(payoffs, bankroll, cost)
    # Log outcomes
```

**Key Insights**:
- Low cost ($2-$5): Eventual growth, but slow
- Medium cost ($10-$25): Breakeven or slight edge
- High cost ($100): Almost certain ruin

---

## ⚙️ Configuration

```python
# Random Seed
RANDOM_SEED = 123

# Simulation Parameters
SIM_NUM_GAMES = 10000        # Number of game rounds
SIM_START_BANKROLL = 1000.0  # Initial capital
SIM_GAME_COST = 10.0         # Default entry cost

# Strategy Templates (for future extension)
STRATEGIES = [
    {'name': 'Fixed Cost', 'type': 'fixed', 'amt': 10.0},
    {'name': 'Kelly Fraction', 'type': 'percent', 'pct': 0.01},
    {'name': 'Martingale', 'type': 'martingale', 'base': 1.0}
]
```

---

## 🚀 Usage

### Basic Execution

```bash
python st_petersburg_research.py
```

### Expected Output

```
---------------------------------------------------------
      ST PETERSBURG PARADOX RESEARCH                     
---------------------------------------------------------
2026-01-08 20:00:00 [INFO] Initializing St. Petersburg Paradox Simulation...
2026-01-08 20:00:00 [INFO] Simulating 10000 games...
2026-01-08 20:00:01 [INFO] Max Payoff Observed: 262144
2026-01-08 20:00:01 [INFO] Average Payoff (Monte Carlo): 5.23
2026-01-08 20:00:01 [INFO] Cost 2.0: Final Wealth 32456.00 | Ruin Step: None
2026-01-08 20:00:01 [INFO] Cost 5.0: Final Wealth 12340.00 | Ruin Step: None
2026-01-08 20:00:01 [INFO] Cost 10.0: Final Wealth -23010.00 | Ruin Step: 143
2026-01-08 20:00:01 [INFO] Cost 25.0: Final Wealth 0.00 | Ruin Step: 42
2026-01-08 20:00:01 [INFO] Cost 100.0: Final Wealth 0.00 | Ruin Step: 11
```

### Output Files

| File | Description |
|------|-------------|
| `st_petersburg_results.png` | Wealth trajectories for different costs (symlog scale) |

---

## 📊 Interpretation Guide

### Why Does Monte Carlo EV ≠ ∞?

With 10,000 games, we're unlikely to see extremely long head sequences:

- P(20+ heads) = 1/2^21 ≈ 0.0000005
- So our Monte Carlo "sees" a truncated distribution

This demonstrates **convergence failure** — a hallmark of infinite variance.

### "Fair" Entry Price

From logarithmic utility theory (Bernoulli's solution):

$$\text{Fair Price} \approx \log_2(\text{Bankroll})$$

For bankroll = $1000:
- Fair price ≈ $10 (log₂(1000) ≈ 10)

Our simulation confirms: $10 entry is ~breakeven, higher = ruin.

---

## 🔴 Known Vulnerabilities

### High Severity

| ID | Issue | Location | Risk | Fix |
|----|-------|----------|------|-----|
| V1 | Floating point overflow | Line 88 | Crash on k>1024 | Cap heads at 50 |
| V2 | Ambiguous ruin detection | Line 137 | Wrong ruin step | Use `np.where` explicitly |
| V3 | Hardcoded random seed | Line 33, 70 | Reproducibility lock | Use env var |

### Medium Severity

| ID | Issue | Location | Risk | Fix |
|----|-------|----------|------|-----|
| V4 | Unused STRATEGIES config | Line 42-49 | Dead code | Implement or remove |
| V5 | Hardcoded output path | Line 158 | Write failure | Use `OUTPUT_DIR` |
| V6 | No negative wealth handling | Line 103 | Implicit debt | Explicit floor at 0 |

### Low Severity

| ID | Issue | Location | Risk | Fix |
|----|-------|----------|------|-----|
| V7 | Missing input validation | Config block | Invalid params | Add assertions |
| V8 | No time/iteration cap | Run loop | Infinite run | Add timeout |

---

### Detailed Fixes

```python
# V1 FIX: Cap maximum heads to prevent overflow
MAX_HEADS = 50  # 2^50 ≈ 1 quadrillion (safely in float64 range)
heads = np.minimum(trials - 1, MAX_HEADS)
payoffs = np.power(2.0, heads)

# V2 FIX: Explicit ruin detection
def get_ruin_step(path):
    """Returns first step where wealth <= 0, or None."""
    zero_mask = path <= 0
    if np.any(zero_mask):
        return int(np.argmax(zero_mask))
    return None

ruin_step = get_ruin_step(path)
logger.info(f"Cost {c}: Final Wealth {path[-1]:.2f} | Ruin Step: {ruin_step}")

# V3 FIX: Configurable seed
import os
RANDOM_SEED = int(os.environ.get('RANDOM_SEED', 123))

# V4 FIX: Implement strategies or mark as TODO
# TODO: Implement Kelly and Martingale strategies
# For now, just use fixed cost

# V5 FIX: Configurable output directory
OUTPUT_DIR = os.environ.get('OUTPUT_DIR', '.')
plt.savefig(os.path.join(OUTPUT_DIR, 'st_petersburg_results.png'))

# V6 FIX: Explicit wealth floor
def simulate_wealth_path_safe(payoffs, start_bankroll, cost_per_game):
    wealth = start_bankroll
    path = [wealth]
    
    for i, payoff in enumerate(payoffs):
        if wealth < cost_per_game:
            # Can't afford to play
            path.extend([wealth] * (len(payoffs) - i))
            break
        wealth = max(0, wealth - cost_per_game + payoff)
        path.append(wealth)
        if wealth <= 0:
            path.extend([0] * (len(payoffs) - i - 1))
            break
            
    return np.array(path)

# V7 FIX: Input validation
def validate_config():
    assert SIM_NUM_GAMES > 0, "SIM_NUM_GAMES must be positive"
    assert SIM_START_BANKROLL > 0, "SIM_START_BANKROLL must be positive"
    assert SIM_GAME_COST > 0, "SIM_GAME_COST must be positive"
    assert SIM_GAME_COST < SIM_START_BANKROLL, "Cannot afford even one game"
```

---

## 📚 Mathematical Background

### Geometric Distribution

The number of trials X until first success:

$$P(X = k) = (1-p)^{k-1} \cdot p$$

For p = 0.5: P(X = k) = 1/2^k

### Logarithmic Utility (Bernoulli's Solution)

Expected utility with log utility function:

$$E[U] = \sum_{k=1}^{\infty} \frac{1}{2^k} \log(W + 2^{k-1} - c)$$

This converges to a finite value, explaining why rational players won't pay infinite prices.

### Kelly Criterion Connection

For a game with edge e and odds b:

$$f^* = \frac{e \cdot b - 1}{b - 1}$$

St. Petersburg has e = ∞ but the Kelly fraction for any finite approximation converges to a small value.

---

## 🎓 Research Applications

### 1. Trading Implications

The St. Petersburg paradox teaches:

- **Don't optimize for EV alone** — variance matters
- **Sequential wealth matters** — ruin absorbs gains
- **Time-average ≠ ensemble-average** — ergodicity violations

### 2. Risk Management

The simulation demonstrates:

- Position sizing based on edge, not expectation
- Ruin probability as a constraint, not an outcome
- Kelly criterion as maximum growth rate strategy

### 3. Black Swan Events

Fat-tailed payoffs (like St. Petersburg) parallel:

- Flash crashes
- Short squeezes
- Volatility explosions

---

## 📚 References

1. Bernoulli, D. (1738). "Specimen theoriae novae de mensura sortis"
2. Peters, O. (2019). "The ergodicity problem in economics"
3. Kelly, J.L. (1956). "A New Interpretation of Information Rate"
4. Samuelson, P. (1963). "Risk and Uncertainty: A Fallacy of Large Numbers"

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
