# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

---

## [0.5.1] - 2026-01-08

### Added
- 📚 Comprehensive `README.md` documentation for the entire research suite
- 📖 Individual README files for each module:
  - `powerlaw_criticality/README.md` - Criticality detector documentation
  - `powerlaw_extremes/README.md` - EVT & Hurst analysis documentation
  - `st_petersburg/README.md` - St. Petersburg paradox documentation
- 🔒 `SECURITY.md` with detailed vulnerability audit (18 issues identified)
- 📦 `requirements.txt` with pinned dependency versions
- 🏷️ Version tracking infrastructure:
  - `VERSION` file
  - `version.py` module
  - `CHANGELOG.md` (this file)

### Changed
- 📁 Reorganized project structure into module subfolders:
  ```
  Expert-Advisor-v0.5.1/
  ├── powerlaw_criticality/
  │   ├── powerlaw_criticality.py
  │   └── README.md
  ├── powerlaw_extremes/
  │   ├── powerlaw_extremes.py
  │   └── README.md
  ├── st_petersburg/
  │   ├── st_petersburg_research.py
  │   └── README.md
  ├── README.md
  ├── SECURITY.md
  ├── CHANGELOG.md
  ├── VERSION
  ├── version.py
  └── requirements.txt
  ```

### Security
- Documented 5 HIGH severity vulnerabilities requiring fixes
- Documented 7 MEDIUM severity vulnerabilities
- Documented 6 LOW severity vulnerabilities
- Provided detailed fix implementations in SECURITY.md

---

## [0.5.0] - 2026-01-08

### Added
- 🎯 `powerlaw_criticality.py` - Market criticality detection framework
  - Hill Estimator for tail index (α) calculation
  - Volatility compression detection via Bollinger Band percentile
  - Directional Tick Bias as order flow proxy
  - Deterministic regime state machine (NORMAL → CHAOTIC)
  
- 📈 `powerlaw_extremes.py` - Extreme Value Theory analysis
  - Hurst Exponent via Rescaled Range (R/S) Analysis
  - Hill Estimator with Bootstrap confidence intervals
  - Hawkes Process cascade probability proxy
  - Lévy Flight data generator

- 🎰 `st_petersburg_research.py` - St. Petersburg Paradox simulation
  - Geometric distribution-based game simulation
  - Wealth trajectory tracking with ruin detection
  - Multi-cost sensitivity analysis
  - Ergodicity and time-average demonstration

### Notes
- Initial Python port from MQL5 Expert Advisor series
- Research-only, not suitable for live trading
- Synthetic data generation for testing

---

## Versioning Scheme

This project uses **Semantic Versioning**:

```
MAJOR.MINOR.PATCH

MAJOR - Breaking changes to algorithms or output formats
MINOR - New features, new analysis modules  
PATCH - Bug fixes, documentation updates
```

### Pre-1.0 Status

While the version is below 1.0.0, the API is considered unstable:
- Algorithm parameters may change
- Output formats may be modified
- New required dependencies may be added

---

## Roadmap

### v0.6.0 (Planned)
- [ ] Fix all HIGH severity vulnerabilities
- [ ] Add unit tests for core algorithms
- [ ] Implement CLI interface with argparse
- [ ] Add JSON output option for results

### v0.7.0 (Planned)
- [ ] Add real data loading (CSV, API integration)
- [ ] Implement Clauset-Shalizi-Newman MLE for α
- [ ] Add confidence interval visualization
- [ ] Multi-asset correlation analysis

### v1.0.0 (Planned)
- [ ] All security vulnerabilities fixed
- [ ] Full test coverage (>80%)
- [ ] Stable API with documentation
- [ ] PyPI package publication

---

*See [SECURITY.md](SECURITY.md) for vulnerability details and fixes.*
