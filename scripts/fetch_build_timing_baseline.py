#!/usr/bin/env python3
import json
import os
import sys
import urllib.error
import urllib.request
import zipfile
from io import BytesIO
from pathlib import Path


def api_get(url, token):
    request = urllib.request.Request(
        url,
        headers={
            "Accept": "application/vnd.github+json",
            "Authorization": f"Bearer {token}",
            "X-GitHub-Api-Version": "2022-11-28",
        },
    )
    with urllib.request.urlopen(request, timeout=30) as response:
        return response.read()


def main():
    if len(sys.argv) != 3:
        raise SystemExit(
            "Usage: fetch_build_timing_baseline.py <stages-output> <status-output>"
        )

    stages_output, status_output = map(Path, sys.argv[1:])
    token = os.environ.get("GITHUB_TOKEN", "")
    repository = os.environ.get("GITHUB_REPOSITORY", "")
    api_url = os.environ.get("GITHUB_API_URL", "https://api.github.com").rstrip("/")
    branch = os.environ.get("GITHUB_REF_NAME", "")
    kernel_source = os.environ.get("KERNEL_SOURCE", "")
    root_manager = os.environ.get("ROOT_MANAGER", "")
    workflow_run_id = os.environ.get("GITHUB_RUN_ID", "")
    artifact_prefix = (
        f"SM-A146P-{kernel_source}-{root_manager}-TIMING-"
    )
    status_output.parent.mkdir(parents=True, exist_ok=True)

    if not all((token, repository, branch, kernel_source, root_manager)):
        status_output.write_text(
            "Timing baseline unavailable: required GitHub Actions context is missing.\n"
        )
        return

    runs_url = (
        f"{api_url}/repos/{repository}/actions/workflows/build-kernel.yml/runs"
        "?status=success&per_page=100"
    )
    try:
        runs = json.loads(api_get(runs_url, token)).get("workflow_runs", [])
        runs = [
            run
            for run in runs
            if run.get("head_branch") == branch
            and str(run.get("id")) != workflow_run_id
            and run.get("conclusion") == "success"
        ]
        for run in runs:
            run_id = run["id"]
            artifacts_url = (
                f"{api_url}/repos/{repository}/actions/runs/{run_id}/artifacts"
                "?per_page=100"
            )
            artifacts = json.loads(api_get(artifacts_url, token)).get("artifacts", [])
            matches = [
                artifact
                for artifact in artifacts
                if artifact.get("name", "").startswith(artifact_prefix)
                and not artifact.get("expired", False)
            ]
            for artifact in matches:
                archive_url = (
                    f"{api_url}/repos/{repository}/actions/artifacts/"
                    f"{artifact['id']}/zip"
                )
                archive = zipfile.ZipFile(BytesIO(api_get(archive_url, token)))
                names = archive.namelist()
                report_name = next(
                    (name for name in names if name.endswith("build-timing-report.txt")),
                    None,
                )
                stages_name = next(
                    (name for name in names if name.endswith("build-stages.tsv")),
                    None,
                )
                if not report_name or not stages_name:
                    continue
                report = archive.read(report_name).decode("utf-8")
                if "Build mode: full build" not in report:
                    continue
                stages_output.parent.mkdir(parents=True, exist_ok=True)
                stages_output.write_bytes(archive.read(stages_name))
                status_output.write_text(
                    f"Baseline run: {run_id}\n"
                    f"Baseline artifact: {artifact['name']}\n"
                    f"Baseline source branch: {branch}\n"
                )
                return
        status_output.write_text(
            "No prior successful full-build timing artifact for this target, "
            "manager, and branch. If this run succeeds, it establishes the initial baseline.\n"
        )
    except (urllib.error.URLError, TimeoutError, ValueError, KeyError, zipfile.BadZipFile) as error:
        status_output.write_text(
            f"Timing baseline unavailable: GitHub API/artifact lookup failed: {error}\n"
        )


if __name__ == "__main__":
    main()
