"""Turns an xcodebuild log into GitHub annotations: one per error (first few) plus one summary
that lists every error, so the whole list can be read from the check run.

usage: report_build.py <build.log> <xcodebuild exit status> [Xcode version label]
"""

import os
import re
import sys


def escape_data(text):
    return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def escape_property(text):
    return escape_data(text).replace(":", "%3A").replace(",", "%2C")


def main():
    log_path = sys.argv[1]
    status = sys.argv[2] if len(sys.argv) > 2 and sys.argv[2] else "1"
    label = sys.argv[3] if len(sys.argv) > 3 and sys.argv[3] else "Xcode"
    workspace = os.environ.get("GITHUB_WORKSPACE", "")

    try:
        with open(log_path, errors="replace") as handle:
            lines = handle.read().splitlines()
    except OSError:
        print("::error title=Build log missing (%s)::xcodebuild wrote no log." % escape_property(label))
        return 1

    pattern = re.compile(r"^(/.+?):(\d+):(\d+): (error|warning): (.*)$")
    errors = []
    warnings = []
    seen = set()
    for line in lines:
        match = pattern.match(line)
        if not match:
            continue
        path, row, column, kind, message = match.groups()
        if workspace and path.startswith(workspace):
            path = path[len(workspace):].lstrip("/")
        key = (path, row, column, kind, message)
        if key in seen:
            continue
        seen.add(key)
        (errors if kind == "error" else warnings).append((path, row, column, message))

    other_errors = []
    for line in lines:
        if pattern.match(line):
            continue
        if re.match(r"^(error|ld|clang|xcodebuild): ", line) or " error: " in line:
            if line not in other_errors:
                other_errors.append(line)

    for path, row, column, message in errors[:8]:
        print(
            "::error file=%s,line=%s,col=%s,title=%s::%s"
            % (escape_property(path), row, column, escape_property(label), escape_data(message))
        )

    if errors or other_errors or status != "0":
        body = ["%s: %d compile errors, %d warnings, xcodebuild exit %s" % (label, len(errors), len(warnings), status)]
        body += ["%s:%s:%s %s" % item for item in errors]
        body += other_errors[:40]
        if not errors and not other_errors:
            body += lines[-60:]
        print("::error title=Build failed (%s)::%s" % (escape_property(label), escape_data("\n".join(body)[:60000])))
    else:
        print("::notice title=Build succeeded (%s)::0 errors, %d warnings" % (escape_property(label), len(warnings)))

    if warnings:
        body = ["%s:%s:%s %s" % item for item in warnings]
        print("::warning title=Compiler warnings (%s)::%s" % (escape_property(label), escape_data("\n".join(body)[:60000])))

    return 0 if status == "0" else 1


if __name__ == "__main__":
    sys.exit(main())
