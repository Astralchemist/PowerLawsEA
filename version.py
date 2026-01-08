"""
Power Laws Research Suite - Version Information
"""

__version__ = "0.5.1"
__version_info__ = (0, 5, 1)
__release_date__ = "2026-01-08"
__author__ = "Astralchemist"
__status__ = "Research"

# Semantic Versioning: MAJOR.MINOR.PATCH
# MAJOR: Breaking changes to algorithms or output formats
# MINOR: New features, new analysis modules
# PATCH: Bug fixes, documentation updates

VERSION_HISTORY = {
    "0.5.1": {
        "date": "2026-01-08",
        "changes": [
            "Added comprehensive README documentation for all modules",
            "Created SECURITY.md with vulnerability audit",
            "Reorganized project into module subfolders",
            "Added requirements.txt with pinned dependencies",
            "Added version tracking infrastructure"
        ]
    },
    "0.5.0": {
        "date": "2026-01-08",
        "changes": [
            "Initial Python port from MQL5",
            "Implemented Hill Estimator for alpha calculation",
            "Added Hurst Exponent (R/S Analysis)",
            "Added Hawkes Process cascade proxy",
            "Added St. Petersburg paradox simulation"
        ]
    }
}


def get_version() -> str:
    """Returns the current version string."""
    return __version__


def get_version_info() -> tuple:
    """Returns version as a tuple (major, minor, patch)."""
    return __version_info__


def print_version():
    """Prints formatted version information."""
    print(f"Power Laws Research Suite v{__version__}")
    print(f"Release Date: {__release_date__}")
    print(f"Author: {__author__}")
    print(f"Status: {__status__}")


if __name__ == "__main__":
    print_version()
