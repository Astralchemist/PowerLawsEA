# Contributing to Power Laws Research Suite

First off, thank you for considering contributing to this project! 🎉

## 📋 Table of Contents

- [Code of Conduct](#code-of-conduct)
- [How Can I Contribute?](#how-can-i-contribute)
- [Development Setup](#development-setup)
- [Style Guidelines](#style-guidelines)
- [Commit Messages](#commit-messages)
- [Pull Request Process](#pull-request-process)

---

## Code of Conduct

This project adheres to a [Code of Conduct](CODE_OF_CONDUCT.md). By participating, you are expected to uphold this code.

---

## How Can I Contribute?

### 🐛 Reporting Bugs

Before creating bug reports, please check the existing issues. When creating a bug report, include:

- **Clear title** describing the issue
- **Steps to reproduce** the behavior
- **Expected behavior** vs actual behavior
- **Python version** and OS
- **Relevant log output** or error messages
- **Sample data** (if applicable)

### 💡 Suggesting Enhancements

Enhancement suggestions are tracked as GitHub issues. Include:

- **Clear title** and description
- **Use case** explaining why this would be useful
- **Possible implementation** approach (if you have ideas)

### 🔧 Fixing Vulnerabilities

Check [SECURITY.md](SECURITY.md) for documented vulnerabilities. These are great first issues!

Priority fixes:
1. HIGH severity issues (V-001 through V-005)
2. MEDIUM severity issues (V-006 through V-012)
3. LOW severity issues (V-013 through V-018)

### 📚 Improving Documentation

- Fix typos or unclear explanations
- Add examples or use cases
- Translate documentation
- Add mathematical explanations

---

## Development Setup

### Prerequisites

- Python 3.8+
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/Astralchemist/Expert-Advisor-v0.5.1.git
cd Expert-Advisor-v0.5.1

# Create virtual environment
python -m venv venv
source venv/bin/activate  # Windows: venv\Scripts\activate

# Install dependencies
pip install -r requirements.txt

# Install dev dependencies (when available)
pip install -r requirements-dev.txt
```

### Running Tests

```bash
# Run all modules to verify they work
python powerlaw_criticality/powerlaw_criticality.py
python powerlaw_extremes/powerlaw_extremes.py
python st_petersburg/st_petersburg_research.py

# Check version
python version.py
```

---

## Style Guidelines

### Python Code Style

- Follow [PEP 8](https://pep8.org/)
- Use type hints where practical
- Maximum line length: 100 characters
- Use descriptive variable names

```python
# Good
def calculate_hurst_exponent(time_series: np.ndarray, min_chunk: int = 8) -> float:
    """Calculate the Hurst exponent using R/S analysis."""
    pass

# Avoid
def calc_h(ts, m=8):
    pass
```

### Docstrings

Use Google-style docstrings:

```python
def hill_estimator(data: np.ndarray, tail_fraction: float = 0.05) -> float:
    """
    Calculate the Hill estimator for tail index.
    
    Args:
        data: Array of positive values (typically absolute returns).
        tail_fraction: Fraction of data to consider as tail (0-1).
        
    Returns:
        The estimated tail index alpha. Returns NaN if insufficient data.
        
    Raises:
        ValueError: If tail_fraction is not in (0, 1).
        
    Example:
        >>> returns = np.abs(np.random.standard_t(3, 1000))
        >>> alpha = hill_estimator(returns, 0.05)
        >>> print(f"Alpha: {alpha:.2f}")
    """
    pass
```

### Comments

- Explain *why*, not *what*
- Reference papers or formulas where applicable

```python
# Hill Estimator: α = 1 / mean(log(X_i / X_{k+1}))
# Reference: Hill, B.M. (1975)
```

---

## Commit Messages

Follow [Conventional Commits](https://www.conventionalcommits.org/):

```
<type>(<scope>): <description>

[optional body]

[optional footer]
```

### Types

| Type | Description |
|------|-------------|
| `feat` | New feature |
| `fix` | Bug fix |
| `docs` | Documentation only |
| `style` | Formatting, no code change |
| `refactor` | Code restructuring |
| `test` | Adding tests |
| `chore` | Maintenance tasks |
| `security` | Security fixes |

### Examples

```bash
feat(extremes): add bootstrap confidence intervals for Hurst

fix(criticality): guard against division by zero in imbalance calc

docs(readme): update installation instructions

security(st-petersburg): cap maximum heads to prevent overflow
```

---

## Pull Request Process

### Before Submitting

1. ✅ Ensure code runs without errors
2. ✅ Update documentation if needed
3. ✅ Add yourself to contributors (optional)
4. ✅ Reference any related issues

### PR Template

Your PR should include:

```markdown
## Description
Brief description of changes.

## Type of Change
- [ ] Bug fix (non-breaking)
- [ ] New feature (non-breaking)
- [ ] Breaking change
- [ ] Documentation update

## Related Issues
Fixes #123

## Testing
Describe how you tested the changes.

## Checklist
- [ ] Code follows style guidelines
- [ ] Self-review completed
- [ ] Documentation updated
- [ ] No new warnings
```

### Review Process

1. Maintainer will review within 1-2 weeks
2. Address any feedback
3. Once approved, PR will be squash-merged
4. Your contribution will be credited in CHANGELOG

---

## Questions?

Feel free to open an issue with the `question` label!

---

*Thank you for contributing! 🚀*
