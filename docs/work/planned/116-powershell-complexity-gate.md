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
- [Affected files](#affected-files)
- [Steps](#steps)
  - [ ] [1. A repository's functions over the complexity limits fail the complexity lint](#1-a-repositorys-functions-over-the-complexity-limits-fail-the-complexity-lint)
  - [ ] [2. A repository's own .pscomplexity.json sets its limits](#2-a-repositorys-own-pscomplexityjson-sets-its-limits)
  - [ ] [3. A pull request is gated only on the functions it changes](#3-a-pull-request-is-gated-only-on-the-functions-it-changes)
  - [ ] [4. Every repository running ci-powershell.yml runs the complexity gate](#4-every-repository-running-ci-powershellyml-runs-the-complexity-gate)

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

## Affected files

| File | Change |
| --- | --- |
| [ci-powershell.yml](../../../.github/workflows/ci-powershell.yml) | The unit job's checkout fetches two commits, and the complexity gate runs after PSScriptAnalyzer, for this repository and for a consumer |
| [Get-LintFiles.ps1](../../../.github/actions/lib/Get-LintFiles.ps1) | Read only: lists the files to measure |
| [Get-LintExcludePatterns.ps1](../../../.github/actions/lib/Get-LintExcludePatterns.ps1) | Read only: keeps the staged copy out |
| [Write-LintReport.ps1](../../../.github/actions/lib/Write-LintReport.ps1) | Read only: prints the verdict and the annotations |
| [README.md](../../../README.md) | The Reusable CI table's unit job names four lints, and the repository tree lists the new action |

New files:

- `.github/actions/lint-powershell-complexity/`: `action.yml`, `Invoke-PsComplexity.ps1`, `.pscomplexity.json` and `lib/`
- `Tests/Install-PsComplexity.Tests.ps1`, `Tests/ConvertTo-ComplexityLintHits.Tests.ps1`,
  `Tests/Get-ChangedLinesDiff.Tests.ps1` and `Tests/Invoke-PsComplexity.IntegrationTests.Tests.ps1`
- `Tests/CiPowerShellWorkflow.Tests.ps1`

## Steps

Every step carries its own tests and updates the README its change makes untrue.

### 1. A repository's functions over the complexity limits fail the complexity lint

**Problem.**
Nothing in the toolchain measures a function's complexity, as [Problem](#problem) says,
so there is no lint for the workflow to run.

**Solution.**
Add `.github/actions/lint-powershell-complexity/Invoke-PsComplexity.ps1`,
which gates every unit in the repository under `-SourceRoot` against the action's default `.pscomplexity.json`,
as [The action](#the-action), [The report](#the-report) and [Invariants](#invariants) describe.
Its functions sit one per file in the action's `lib/`:

- `Install-PsComplexity.ps1` installs the pinned version for the current user through `Invoke-WithRetry`,
  unless that exact version is already present, and imports it;
- `ConvertTo-ComplexityLintHits.ps1` turns `Test-PSComplexity`'s JSON report into `Write-LintReport` hits.

```mermaid
flowchart LR
    entry[Invoke-PsComplexity.ps1] --> install[Install-PsComplexity]
    install -->|"exact version, retried"| gallery[(PowerShell Gallery)]
    entry --> files["Get-LintFiles, Get-LintExcludePatterns"]
    entry -->|"files, -ConfigFile, -ReportPath"| gate[Test-PSComplexity]
    gate --> json[(JSON report)]
    json --> hits[ConvertTo-ComplexityLintHits]
    hits --> report[Write-LintReport]
    report -->|exit code| entry
```

**Verification** (`Tests/Invoke-PsComplexity.IntegrationTests.Tests.ps1`, new, budget 15 s):
the first run installs PSComplexity once, and the cases run the script against two small fixture folders.

- Given a fixture holding a function with sixteen `if` branches and one with none,
  when the script runs on it, then it exits 1, and the log names the branchy function's file and line,
  its cyclomatic score and the limit 15.

**Test cases** (`Tests/Install-PsComplexity.Tests.ps1`, new, budget 5 s):
the module commands are mocked, so nothing is installed.

- Given the pinned version is not installed, when the install runs,
  then `Install-Module` is asked for that exact version, for the current user.
- Given the pinned version is installed, when the install runs, then nothing is installed.
- Given a newer version is installed but not the pinned one, when the install runs, then the pinned one is installed.
- Given the install fails once with a transient gallery error, when the install runs, then it is retried.

**Test cases** (`Tests/ConvertTo-ComplexityLintHits.Tests.ps1`, new, budget 5 s):
each case converts a small report in memory.

- Given a unit over the cyclomatic limit, when the report is converted,
  then one hit carries its file, its line, its name, its scores and the limits.
- Given a unit over both limits, when the report is converted, then it is still one hit.
- Given a report with no unit over a limit, when it is converted, then there is no hit.

**Test cases** (`Tests/Invoke-PsComplexity.IntegrationTests.Tests.ps1`, integration, within the suite's 15 s):

- Given a fixture with no unit over a limit, when the script runs, then it exits 0 and says so.
- Given a fixture holding the staged `.powershell-common/` folder with a branchy function,
  when the script runs, then that folder is not measured.

### 2. A repository's own .pscomplexity.json sets its limits

**Problem.**
Step 1 always passes the action's default policy, so a repository cannot loosen a limit for one file
or accept one unit with a reason, as [The policy](#the-policy) allows.

**Solution.**
`Invoke-PsComplexity.ps1` passes `-ConfigFile` with the action's default only when `-SourceRoot` holds no
`.pscomplexity.json` of its own; otherwise PSComplexity finds the repository's file itself.

```mermaid
flowchart LR
    entry[Invoke-PsComplexity.ps1] -->|"root has .pscomplexity.json"| own[PSComplexity finds it]
    entry -->|"root has none"| default["-ConfigFile: the action's default"]
```

**Verification** (`Tests/Invoke-PsComplexity.IntegrationTests.Tests.ps1`, one new case, expected cost 2 s):

- Given the step 1 fixture with a `.pscomplexity.json` raising the cyclomatic limit to 20,
  when the script runs on it, then it exits 0.

**Test cases** (`Tests/Invoke-PsComplexity.IntegrationTests.Tests.ps1`, one new case, expected cost 2 s):

- Given a `.pscomplexity.json` accepting the branchy function with a reason, when the script runs, then it exits 0.

### 3. A pull request is gated only on the functions it changes

**Problem.**
Steps 1 and 2 gate every unit, so the first run in a repository with old complex functions fails
before anyone has changed them, and no repository could take the gate on the day it ships.

**Solution.**
Add `lib/Get-ChangedLinesDiff.ps1`.
On a `pull_request` run, it answers `git diff --unified=0 HEAD^1 HEAD`:
the checked-out commit is the pull request's merge commit, whose first parent is the base branch's tip.
`Invoke-PsComplexity.ps1` passes the diff to `Test-PSComplexity` as `-ChangedDiff`,
and on any other event gates every unit, as [What is gated](#what-is-gated) says.
A pull request changing no PowerShell file passes without running the gate,
since PSComplexity refuses an empty diff.

```mermaid
flowchart LR
    entry[Invoke-PsComplexity.ps1] -->|pull_request| diff[Get-ChangedLinesDiff]
    diff -->|"git diff --unified=0 HEAD^1 HEAD"| git[(git)]
    diff -->|"-ChangedDiff"| gate[Test-PSComplexity]
    entry -->|other events| gate
```

**Verification** (`Tests/Invoke-PsComplexity.IntegrationTests.Tests.ps1`, one new case, expected cost 3 s):
the case builds a git repository with two commits.

- Given a repository whose first commit holds the branchy function and whose second changes only another file,
  when the script runs as a pull request, then it exits 0, and the log says the verdict covers the changed lines.

**Test cases** (`Tests/Get-ChangedLinesDiff.Tests.ps1`, new, budget 5 s): git is mocked.

- Given a `pull_request` event, when the diff is asked for, then git is asked for `diff --unified=0 HEAD^1 HEAD`.
- Given a `push` event, when the diff is asked for, then nothing is answered, and git is not asked.
- Given git fails, when the diff is asked for, then it throws with git's message.

**Test cases** (`Tests/Invoke-PsComplexity.IntegrationTests.Tests.ps1`, two new cases, expected cost 3 s each):

- Given a second commit adding a branch to the branchy function, when the script runs as a pull request,
  then it exits 1.
- Given a second commit changing no PowerShell file, when the script runs as a pull request,
  then it exits 0 and says no PowerShell changed.

### 4. Every repository running ci-powershell.yml runs the complexity gate

**Problem.**
Steps 1 to 3 build the gate, and no workflow runs it.

**Solution.**
Add `.github/actions/lint-powershell-complexity/action.yml` in the shape of the PSScriptAnalyzer action's,
running `Invoke-PsComplexity.ps1` on `source-root`.
In `ci-powershell.yml`, the unit job's own checkout fetches two commits (`fetch-depth: 2`),
and the gate runs after PSScriptAnalyzer, once for this repository and once for a consumer,
as the other three lints do.
The README's Reusable CI table and repository tree name the new action.

```mermaid
flowchart LR
    checkout["checkout, fetch-depth 2"] --> parses[lint-powershell-parses]
    parses --> bare[lint-no-bare-return-empty-array]
    bare --> pssa[lint-powershell-psscriptanalyzer]
    pssa --> complexity[lint-powershell-complexity]
    complexity --> unit[run-unit-tests]
```

**Verification** (`Tests/CiPowerShellWorkflow.Tests.ps1`, new, budget 5 s):
each case reads `ci-powershell.yml` as text.

- Given the workflow, when its unit job is read,
  then a `lint-powershell-complexity` step for this repository and one for a consumer
  stand between the PSScriptAnalyzer steps and the unit tests.

**Test cases** (`Tests/CiPowerShellWorkflow.Tests.ps1`, within its budget):

- Given the workflow, when its unit job's own checkout is read, then it fetches two commits.
- Given `action.yml`, when it is read, then it runs `Invoke-PsComplexity.ps1` with its `source-root` input.
