"""Run Cadence's complete synthetic suite, including optional local integrations."""

import argparse
import json
import os
import sys
import unittest


def run_suite():
    suite = unittest.defaultTestLoader.discover("tests")
    return unittest.TextTestRunner(verbosity=2).run(suite)


def outcome(result):
    if not result.wasSuccessful():
        return "failed"
    if not result.testsRun or result.skipped or result.expectedFailures:
        return "incomplete"
    return "passed"


def summary_exit_code():
    # Reserve one non-inheritable stream for the result. Silence both file
    # descriptors through interpreter shutdown, including discovery and children.
    with os.fdopen(os.dup(sys.stdout.fileno()), "w", encoding="utf-8") as output:
        with open(os.devnull, "w") as sink:
            os.dup2(sink.fileno(), 1)
            os.dup2(sink.fileno(), 2)
        result = run_suite()
        status = outcome(result)
        print(json.dumps({
            "version": 1,
            "outcome": status,
            "tests_run": result.testsRun,
            "failures": len(result.failures) + len(result.unexpectedSuccesses),
            "errors": len(result.errors),
            # Expected failures ran, but did not establish a passing assertion.
            "skipped": len(result.skipped) + len(result.expectedFailures),
        }), file=output)
        return 0 if status == "passed" else 1


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--summary-json", action="store_true",
                        help="Print only a versioned JSON outcome and test counts.")
    if parser.parse_args().summary_json:
        raise SystemExit(summary_exit_code())

    result = run_suite()
    if not result.testsRun:
        raise SystemExit("No Cadence tests discovered.")
    if result.skipped or result.expectedFailures:
        raise SystemExit("CI requires every test, including the Bridge integration.")
    if not result.wasSuccessful():
        raise SystemExit(1)
