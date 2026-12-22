#!/usr/bin/env bash
# Runs the static analysis and the Pester unit tests for Project 1, and saves the output
# in tests/results/. Needs PowerShell 7+, Pester 5 and PSScriptAnalyzer.
#   Install-Module Pester -MinimumVersion 5.5 -Scope CurrentUser
#   Install-Module PSScriptAnalyzer -Scope CurrentUser
# shellcheck disable=SC2016  # the single-quoted blocks are PowerShell code, expanded by pwsh
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p tests/results

echo "== PSScriptAnalyzer (reconstructed scripts, all severities) =="
pwsh -NoProfile -Command '
  $r = Invoke-ScriptAnalyzer -Path ./scripts
  $r | Format-Table ScriptName, Line, Severity, RuleName -AutoSize | Out-String -Width 200
  "PSScriptAnalyzer findings: $($r.Count)"
  if ($r | Where-Object Severity -in "Error","Warning") { exit 1 }' | tee tests/results/psscriptanalyzer.log

echo "== PSScriptAnalyzer (integration test script) =="
pwsh -NoProfile -Command '
  $r = Invoke-ScriptAnalyzer -Path ./tests/integration -ExcludeRule PSAvoidUsingWriteHost
  $r | Format-Table ScriptName, Line, Severity, RuleName -AutoSize | Out-String -Width 200
  "PSScriptAnalyzer findings: $($r.Count)"
  if ($r | Where-Object Severity -in "Error","Warning") { exit 1 }' | tee tests/results/psscriptanalyzer-integration.log

echo "== PSScriptAnalyzer (transcribed originals, for information only) =="
pwsh -NoProfile -Command '
  $r = Invoke-ScriptAnalyzer -Path ./scripts/original
  $r | Sort-Object RuleName | Group-Object RuleName | Format-Table Count, Name -AutoSize | Out-String -Width 200
  "Findings in originals (not fixed on purpose): $($r.Count)"' | tee tests/results/psscriptanalyzer-original.log

echo "== Pester =="
pwsh -NoProfile -Command '
  $c = New-PesterConfiguration
  $c.Run.Path = "./tests"; $c.Run.Exit = $true
  $c.Output.Verbosity = "Detailed"; $c.Output.RenderMode = "Plaintext"
  Invoke-Pester -Configuration $c' | grep -v '^What if:' | tee tests/results/pester.log
