# PowerShell Complexity Gate

[Issue 116](https://github.com/Klark-Morrigan/Common-PowerShell/issues/116)

- [Problem](#problem)
- [Solution approach](#solution-approach)
- [Design](#design)
  - [The action](#the-action)
  - [What is gated](#what-is-gated)
  - [The policy](#the-policy)
  - [The report](#the-report)
  - [Invariants](#invariants)

## Problem

The shared PowerShell CI checks that code parses, avoids a bare `return @()` and passes PSScriptAnalyzer's rules,
but nothing measures how complex a function is.
A function that gains one branch at a time passes every gate, until a reviewer has to read it whole to follow it.

`ci-powershell.yml` runs three lint gates before the unit tests, each a composite action under `.github/actions/`:

- `lint-powershell-parses` refuses a file the parser cannot read;
- `lint-no-bare-return-empty-array` refuses a `return @()` that PowerShell unrolls to nothing;
- `lint-powershell-psscriptanalyzer` runs PSScriptAnalyzer's rule set, which has no rule for complexity.

Twelve repositories run that workflow, so a limit set here would hold in all of them at once,
and a limit set in each would drift.

Complexity is not length.
A short function can nest conditions deeply enough to hide a bug,
and a long one can be a flat list of steps a reader follows at a glance.

## Solution approach

Adopt [PSComplexity](https://github.com/Fortigi/PSComplexity), pinned, behind a fourth lint action.

| Option | Source, licence, status | Measures | Gate | Fit |
| --- | --- | --- | --- | --- |
| [PSComplexity](https://www.powershellgallery.com/packages/PSComplexity/) | MIT, 0.7.1 (October 2026), PowerShell 7 | Cyclomatic and cognitive complexity per function, class method and script body, through the parser | `Test-PSComplexity`, with a committed policy file and a changed-lines mode | Drops in beside the three lint actions |
| A custom PSScriptAnalyzer rule | Microsoft engine, the rule ours | What we write | Through the existing gate | One tool, but the complexity counting becomes ours to write and keep right |
| [PSCodeHealth](https://pscodehealth.readthedocs.io/en/latest/Metrics/) | Community, last release 2018 | Cyclomatic complexity and nesting depth | Thresholds | Unmaintained; PowerShell 5 and Pester 3.4 |
| [PSModuleQuantityAnalyzer](https://www.powershellgallery.com/packages/PSModuleQuantityAnalyzer/) | Active, 2026 releases | A per-module complexity report | None | A report, and modules only |

PSComplexity measures both scores the gate needs and gates them, and its changed-lines mode lets the gate start
without first refactoring every function already over the limit.
It is a third-party module installed into the CI of twelve repositories,
so the action pins its exact version and installs nothing else.

## Design

### The action

`.github/actions/lint-powershell-complexity/` holds `action.yml`, `Invoke-PsComplexity.ps1`
and the default policy, in the shape of `lint-powershell-psscriptanalyzer`.
`ci-powershell.yml` runs it after PSScriptAnalyzer, once on this repository and once on a consumer,
as it runs the other three.
The script lists the files to measure with `Get-LintFiles` and `Get-LintExcludePatterns`,
so the staged `.powershell-common/` copy is never measured.

### What is gated

| Run | Gated |
| --- | --- |
| A pull request | The units owning a line the pull request changes, given to `Test-PSComplexity` as `-ChangedDiff`: `git diff --unified=0` from the base branch's merge base |
| A manual run with no base branch | Every unit in the repository |

A function over the limit fails a pull request only once the pull request changes it,
so every repository can take the gate the day it ships.

### The policy

The limits live in a `.pscomplexity.json`, never in the script or the workflow.

| Policy | Used when |
| --- | --- |
| The repository's own `.pscomplexity.json` at its root | The repository has one; PSComplexity finds it itself |
| The action's default `.pscomplexity.json`: cyclomatic 15, cognitive 15 | The repository has none; passed as `-ConfigFile` |

A repository loosens a limit for one file through the policy's `overrides`, and accepts one unit through `accept`,
each with a reason, as PSComplexity defines them.

### The report

`Test-PSComplexity` writes its JSON report to a temporary file.
Each unit over a limit becomes one `Write-LintReport` hit on its file and line:
its name, both scores and both limits.
So a breach shows as an annotation in the pull request's diff, worded as the other lint gates word theirs,
and the script ends with `Write-LintReport`'s exit code.

### Invariants

- The PSComplexity version is one named constant in `Invoke-PsComplexity.ps1`, installed with `-RequiredVersion`.
- The install retries through `Invoke-WithRetry` with the transient module-install and network strategies.
- The gate writes nothing outside its temporary report.
