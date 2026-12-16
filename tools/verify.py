"""Run Saturday's complete synthetic suite, including optional local integrations."""

import unittest


if __name__ == "__main__":
    suite = unittest.defaultTestLoader.discover("tests")
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    if not result.testsRun:
        raise SystemExit("No Saturday tests discovered.")
    if result.skipped:
        raise SystemExit("CI requires every test, including the Bridge integration.")
    if not result.wasSuccessful():
        raise SystemExit(1)
