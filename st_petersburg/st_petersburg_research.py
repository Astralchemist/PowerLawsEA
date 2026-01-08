"""
st_petersburg_research.py

RESEARCH ONLY — NOT SUITABLE FOR LIVE TRADING.

This script explores the St. Petersburg Paradox through Monte Carlo simulation.
The St. Petersburg Paradox describes a game with infinite expected value but
finite utility for any rational player (due to bankroll constraints and
logarithmic utility of wealth).

Game Rules:
- A fair coin is flipped until it comes up Tails.
- The payoff is 2^k, where k is the number of heads.
- Rules: H -> 2, HH -> 4, HHH -> 8, etc.

Research Goal:
- Demonstrate that while Expected Value (EV) approaches infinity as games -> inf,
  the "Time Average" growth rate (Geometric Mean) converges to a small constant.
- Verify the Kelly Criterion logic: betting a fixed fraction of bankroll on a
  positive expectation game with infinite variance leads to ruin.
"""

import sys
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
import logging

# ==============================================================================
# CONFIGURATION
# ==============================================================================
LOG_LEVEL = logging.INFO
RANDOM_SEED = 123

SIM_NUM_GAMES = 10000
SIM_START_BANKROLL = 1000.0
SIM_GAME_COST = 10.0 # Cost to enter the game
# If strictly St Petersburg, usually considered "fair" if cost is high,
# but here we simulate a Repeated Game scenario.

# Strategies to Test
STRATEGIES = [
    {'name': 'Fixed Cost', 'type': 'fixed', 'amt': 10.0},
    {'name': 'Kelly Fraction', 'type': 'percent', 'pct': 0.01}, # 1% of bankroll
    {'name': 'Martingale', 'type': 'martingale', 'base': 1.0}   # Doubling on loss? (Not standard St Pete, but check compatibility)
    # Actually St Pete is the payout structure alone. 
    # Let's sim: Player pays C to play. Receives 2^k.
    # What is the max C a player should pay?
]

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

def play_st_petersburg_game(num_games: int) -> np.ndarray:
    """
    Simulates N St. Petersburg games.
    Returns array of payoffs.
    """
    np.random.seed(RANDOM_SEED)
    payoffs = np.zeros(num_games)
    
    # We can simulate flips geometrically.
    # Probability of k heads is (1/2)^(k+1)
    # Payout is 2^k (or 2^(k+1) depending on variant. MQL5 said 2^N).
    # MQL5 variant: Payout multiplier 2.0.
    # Standard variant: Payoff = 2^k.
    
    # Geometric distribution in numpy: p = 0.5
    # geometric(p) gives number of trials to get success.
    # If k = trials - 1 (heads before tail)
    trials = np.random.geometric(p=0.5, size=num_games)
    heads = trials - 1
    
    # Payoff = 2^heads
    # Careful with overflow for huge runs?
    # Max heads ~ 30 for 1B sims. 2^30 fits in float/int.
    payoffs = np.power(2.0, heads)
    
    return payoffs

def simulate_wealth_path(payoffs: np.ndarray, 
                         start_bankroll: float, 
                         cost_per_game: float) -> np.ndarray:
    """
    Simulates wealth trajectory for fixed cost.
    """
    wealth = np.zeros(len(payoffs) + 1)
    wealth[0] = start_bankroll
    
    current = start_bankroll
    for i, p in enumerate(payoffs):
        current = current - cost_per_game + p
        wealth[i+1] = current
        if current <= 0:
            # Ruin
            wealth[i+1:] = 0
            break
            
    return wealth

def run_simulation():
    logger.info("Initializing St. Petersburg Paradox Simulation...")
    
    # 1. Generate Games
    logger.info(f"Simulating {SIM_NUM_GAMES} games...")
    payoffs = play_st_petersburg_game(SIM_NUM_GAMES)
    
    logger.info(f"Max Payoff Observed: {np.max(payoffs)}")
    logger.info(f"Average Payoff (Monte Carlo): {np.mean(payoffs):.2f}")
    # Theoretical EV is infinite: sum( (1/2)^(k+1) * 2^k ) = sum(1/2 * 1) = sum(0.5) = inf?
    # Actually: sum_{k=1 to inf} (1/2^k * 2^k) = sum(1)? No.
    # Prob(k heads) = 1/2^(k+1). Payoff = 2^k. Product = 1/2. Sum (1/2) infinite times = Inf.
    
    # 2. Analyze Wealth Paths
    # Scenario A: Cost = 2.0 (Fair?)
    # Scenario B: Cost = 10.0
    # Scenario C: Cost = 25.0
    
    costs = [2.0, 5.0, 10.0, 25.0, 100.0]
    results = {}
    
    for c in costs:
        path = simulate_wealth_path(payoffs, SIM_START_BANKROLL, c)
        results[c] = path
        end_wealth = path[-1]
        logger.info(f"Cost {c}: Final Wealth {end_wealth:.2f} | Ruin Step: {np.argmax(path==0) if 0 in path else 'None'}")

    # analysis of logarithmic utility
    # Expected Utility = sum ( prob * log(wealth) )
    # This converges.
    
    plot_simulation(results)

def plot_simulation(results):
    plt.figure(figsize=(10, 6))
    
    for cost, path in results.items():
        plt.plot(path, label=f"Cost per Game: {cost}")
        
    plt.title(f"St. Petersburg Game: Wealth Trajectories (Start={SIM_START_BANKROLL})")
    plt.xlabel("Games Played")
    plt.ylabel("Bankroll")
    plt.legend()
    plt.yscale('symlog') # Handle potential large growth or negative (if debt allowed)
    plt.grid(True, alpha=0.3)
    
    plt.savefig('st_petersburg_results.png')
    logger.info("Saved st_petersburg_results.png")

if __name__ == "__main__":
    print("---------------------------------------------------------")
    print("      ST PETERSBURG PARADOX RESEARCH                     ")
    print("---------------------------------------------------------")
    run_simulation()
