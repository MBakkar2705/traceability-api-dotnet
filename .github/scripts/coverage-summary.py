"""Lot 17b: turns the Cobertura files written by coverlet into a Markdown table for the job summary.

Usage: python3 coverage-summary.py <folder>
The folder holds one sub-folder per test project (UnitTests, IntegrationTests); each one holds the
coverage.cobertura.xml file that dotnet test wrote there. Only C# lines are counted: the SQL stored
procedures are not measured (the SQL scripts check them). No threshold: the table only shows the numbers.
"""
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

TEST_PROJECTS = ["UnitTests", "IntegrationTests"]


def read_lines(folder):
    """Returns {code project: {(file, line number): hits}} for one test project."""
    files = sorted(folder.rglob("coverage.cobertura.xml"))
    if not files:
        sys.exit(f"::error::No coverage file in {folder}")
    projects = {}
    for xml_file in files:
        for package in ET.parse(xml_file).getroot().iter("package"):
            lines = projects.setdefault(package.get("name"), {})
            for cls in package.iter("class"):
                # A line is listed under the class and again under its method: counted once.
                for line in cls.iter("line"):
                    key = (cls.get("filename"), line.get("number"))
                    lines[key] = max(lines.get(key, 0), int(line.get("hits")))
    return projects


def row(test_project, code, lines):
    total = len(lines)
    run = sum(1 for hits in lines.values() if hits > 0)
    share = 100 * run / total if total else 0
    return f"| {test_project} | {code} | {run} | {total} | {share:.1f} % |"


def main(folder):
    print("### C# coverage (lines run by the tests)")
    print()
    print("| Test project | Code | Lines run | Lines | Share |")
    print("|---|---|---|---|---|")
    for test_project in TEST_PROJECTS:
        projects = read_lines(Path(folder) / test_project)
        everything = {}
        for code, lines in sorted(projects.items()):
            print(row(test_project, code, lines))
            everything.update(lines)
        print(row(test_project, "**all**", everything))
    print()
    print("C# lines only: the SQL stored procedures are not measured (the SQL scripts check them). No threshold.")


if len(sys.argv) != 2:
    sys.exit("Usage: python3 coverage-summary.py <folder>")
main(sys.argv[1])
