# Common-PowerShell

Shared PowerShell functions and reusable PowerShell centric GitHub composite actions and workflows.

## Index

- [Requirements](#requirements)
- [Overview](#overview)
- [Installation](#installation)
- [Publishing](#publishing)
  - [Shipping a module release (PSGallery)](#shipping-a-module-release-psgallery)
  - [Shipping an action / workflow release (for `@vN` consumers)](#shipping-an-action--workflow-release-for-vn-consumers)
- [API reference](#api-reference)
  - Top-level utilities
    - [Assert-RequiredProperties](#assert-requiredproperties)
    - [ConvertTo-Array](#convertto-array)
    - [Invoke-ModuleInstall](#invoke-moduleinstall)
  - Retry (`Public/Retry/`)
    - Loop
      - [Invoke-WithExitCodeRetry](#invoke-withexitcoderetry)
      - [Invoke-WithRetry](#invoke-withretry)
    - Transient-error strategies (`Public/Retry/TransientErrorStrategies/`)
      - [New-TransientNetworkRetryStrategy](#new-transientnetworkretrystrategy)
      - [New-FileLockRetryStrategy](#new-filelockretrystrategy)
      - [New-TransientPowerShellModuleInstallRetryStrategy](#new-transientpowershellmoduleinstallretrystrategy)
    - Backoff strategies (`Public/Retry/BackoffStrategies/`)
      - [New-ExponentialBackoffStrategy](#new-exponentialbackoffstrategy)
      - [New-LinearBackoffStrategy](#new-linearbackoffstrategy)
      - [New-ConstantBackoffStrategy](#new-constantbackoffstrategy)
      - [New-CustomBackoffStrategy](#new-custombackoffstrategy)
  - Timing tree (`Public/Timing/`)
    - [New-TimingSpanTree](#new-timingspantree)
    - [Initialize-TimingSpanTree](#initialize-timingspantree)
    - [Measure-TimingSpan](#measure-timingspan)
    - [Add-TimingSpanDuration](#add-timingspanduration)
    - [Export-TimingSpanTree](#export-timingspantree)
    - [Import-TimingSpanTree](#import-timingspantree)
    - [Write-TimingSpanReport](#write-timingspanreport)
    - [2-level compat shims](#2-level-compat-shims)
- [Reusable CI](#reusable-ci)
  - [What a test run reports](#what-a-test-run-reports)
- [Repo structure](#repo-structure)

---

## Requirements

PowerShell 7+ (`pwsh`).

---

## Overview

Provides cross-cutting utilities used by all infrastructure repos so the logic
does not need to be duplicated and tested in each one independently. Functions
are grouped on disk by concern; the retry family lives under
`Public/Retry/`.

**Top-level utilities**

- **`Assert-RequiredProperties`** - validates that a PSCustomObject has all
  required properties present and non-empty; collects every violation before
  throwing so the consumer sees the full picture in one run.
- **`ConvertTo-Array`** - ensures a value is always an array regardless of
  whether PowerShell unrolled a single-item collection.

**Module installation (`Public/ModuleInstallation/`)**

- **`Invoke-ModuleInstall`** - installs a module from PSGallery if absent or below the required minimum version,
  then loads it into the caller's scope.

**Retry (`Public/Retry/`)** - subdivided by strategy category so each
folder stays small as more factories land:

- *Loop (root of `Public/Retry/`)*
  - **`Invoke-WithExitCodeRetry`** - exit-code counterpart for native
    commands (`netsh`, `git`, `docker`, `wsl`, ...) that fail via
    `$LASTEXITCODE` rather than a thrown exception. Reuses the same backoff
    strategies; retries any non-zero exit by default, or only a
    caller-supplied `-RetryableExitCode` set. For predicate-based
    classification, throw and use `Invoke-WithRetry` instead.
  - **`Invoke-WithRetry`** - generic retry loop. Consumes hashtable-shaped
    retry strategies (`ShouldRetry` classifiers) and a backoff strategy
    (`GetDelay` provider). Multiple retry strategies are OR-composed so a
    single call can cover several legitimately-transient failure classes
    (e.g. network + file-lock). Defaults to exponential backoff when none
    is supplied.
- *Transient-error strategies (`Public/Retry/TransientErrorStrategies/`)* - factories that
  return `@{ Name; ShouldRetry }` classifiers consumed by
  `Invoke-WithRetry`. Compose multiple via `-RetryStrategy`
  when a single call legitimately touches several transient-failure
  classes (e.g. network + file-lock).
  - **`New-TransientNetworkRetryStrategy`** - matches DNS/socket/5xx.
  - **`New-FileLockRetryStrategy`** - matches `System.IO.IOException`
    (Hyper-V VMMS handle-release case).
  - **`New-TransientPowerShellModuleInstallRetryStrategy`** - matches
    PSGallery source-resolution flakes from `Install-Module` /
    `Install-Package`. OR-compose with the network strategy for the
    full transient surface.
- *Backoff strategies (`Public/Retry/BackoffStrategies/`)* - factories
  that return `@{ Name; GetDelay }` providers consumed by
  `Invoke-WithRetry` via `-BackoffStrategy`. Pick the curve that
  matches the underlying failure; reach for `New-CustomBackoffStrategy`
  when the built-ins do not (HTTP 429 `Retry-After`, jittered
  exponential, deadline-aware backoff, ...).
  - **`New-ExponentialBackoffStrategy`** - doubles each attempt up to a
    cap. Sensible default for most call sites.
  - **`New-LinearBackoffStrategy`** - grows linearly per attempt up to
    a cap. Predictable spacing when exponential ramps up too fast.
  - **`New-ConstantBackoffStrategy`** - same delay every attempt. Use
    when the failure has a known fixed recovery window.
  - **`New-CustomBackoffStrategy`** - wraps a caller-supplied
    `GetDelay` script block in the standard hashtable shape.

**Timing tree (`Public/Timing/`)** - an arbitrary-depth instrumentation
framework: a context object owns a nested span tree so timings can nest to
any depth and cross a process boundary as JSON. A context, rather
than a module-scoped global, lets two trees (e.g. an orchestrator's own tree
and one imported from a child process) coexist in one process.

- **`New-TimingSpanTree`** - creates the root node and returns the context
  that owns the tree and its current-node stack.
- **`Initialize-TimingSpanTree`** - optionally pre-declares a nested skeleton
  so branches that never run still render (as `SKIPPED`) instead of vanishing.
- **`Measure-TimingSpan`** - times a script block as a span under the current
  node; accumulates by name-within-parent, marks terminal status
  (`OK`/`Failed`, sticky-Failed), and lets exceptions propagate unchanged.
- **`Add-TimingSpanDuration`** - the measure-less counterpart for callers that
  already have an elapsed value to fold in.
- **`Export-TimingSpanTree`** / **`Import-TimingSpanTree`** - the cross-process
  handoff: Export serialises a tree to the versioned nested-JSON schema
  (`e2e-timing/v1`); Import rebuilds it defensively (missing/malformed ->
  `$null` + warning, never throws) so a parent can graft a child's timings.
- **`Write-TimingSpanReport`** - renders a context (or a bare node subtree) as
  a depth-indented, single-colour console block: per span a fixed-width
  `[OK]`/`[FAILED]`/`[SKIPPED]`/`[RUNNING]` tag, invariant-culture `F2`
  seconds, and its percent of the parent's elapsed, closed by a
  `total observed` line for the root. The arbitrary-depth, merge-aware
  counterpart of the provisioner's 2-level phase-timing report.
- **2-level compat shims** (`Initialize-PhaseTimings`, `Invoke-WithPhaseTimer`,
  `Invoke-WithSubStepTimer`, `Add-SubStepDuration`, `Write-PhaseTimingReport`,
  `Export-PhaseTimingTree`, `Export-PhaseTimingTreeIfRequested`) - the
  pre-generalisation phase/sub-step surface, re-expressed as thin wrappers over
  the core and one module-scoped default context so existing call sites keep
  their exact signatures (no `-Tree`). Behaviour-preserving: same
  throw-on-undeclared-phase contract and a byte-identical legacy console report.
  `Export-PhaseTimingTree` is the export counterpart of `Write-PhaseTimingReport`
  - it serialises that default context to the cross-process JSON schema so a
  shim consumer can hand its timings to a parent process;
  `Export-PhaseTimingTreeIfRequested` is its self-guarding opt-in wrapper,
  reading the `TIMING_TREE_OUTPUT_PATH` env var so each child emitter makes one
  call instead of hand-writing the guard.

This repo is also the canonical home of the reusable CI workflows and composite
actions that every infrastructure module shares - see
[Reusable CI](#reusable-ci).

### Bootstrap note

`Invoke-ModuleInstall` cannot install itself. Each consumer script that needs
this module must include a short inline guard to install `Common.PowerShell`
first - this is a one-time cost per script, and all other module installs then
flow through `Invoke-ModuleInstall`.

```powershell
# Inline bootstrap - cannot use Invoke-ModuleInstall to install itself.
$_common = Get-Module `
    -ListAvailable `
    -Name Common.PowerShell |
    Sort-Object Version -Descending |
    Select-Object -First 1

if (-not $_common `
        -or $_common.Version -lt [Version]'9.3.0') {

    Install-Module Common.PowerShell `
        -Scope CurrentUser `
        -Force

    # Re-query so the comparison below uses the freshly installed version.
    $_common = Get-Module `
        -ListAvailable `
        -Name Common.PowerShell |
        Sort-Object Version -Descending |
        Select-Object -First 1
}

# Reload only when several versions are loaded, or the loaded one is not the newest installed.
$_loaded = @(Get-Module -Name Common.PowerShell)
if ($_loaded.Count -ne 1 `
        -or $_loaded[0].Version -ne $_common.Version) {

    if ($_loaded) {
        $_loaded |
            Remove-Module -Force
    }
    Import-Module Common.PowerShell `
        -Force `
        -ErrorAction Stop
}
```

---

## Installation

Consuming repos install automatically from PSGallery via the bootstrap block
above - no manual step needed.

To install manually:

```powershell
Install-Module Common.PowerShell -Scope CurrentUser
```

To update an existing installation:

```powershell
Update-Module Common.PowerShell
```

**For local development of this module:** use `scripts\Install.ps1` to install
from source instead of PSGallery.

---

## Publishing

This repo carries **two independent tag streams** that share the git repo
but not the version numbering. Each has its own release flow.

| Stream | Tag shape | Driven by | Consumed by |
|---|---|---|---|
| Module | `X.Y.Z` (e.g. `6.0.0`) | Automated: `tag-from-manifest` on `.psd1` bump | `Install-Module Common.PowerShell` from PSGallery |
| Actions | `vX.Y.Z` + rolling `vX` (e.g. `v7.0.0`, `v7`) | Manual: [scripts/Publish-VersionTags.ps1](scripts/Publish-VersionTags.ps1) | Other repos pinning `uses: Klark-Morrigan/Common-PowerShell/.github/.../<name>@vN` |

The two namespaces never collide (`7.0.0` and `v7.0.0` are different tag
names), so each stream can advance on its own cadence. Numbers across
streams may drift; they are not required to align.

### Shipping a module release (PSGallery)

1. Bump `ModuleVersion` in [Common.PowerShell/Common.PowerShell.psd1](Common.PowerShell/Common.PowerShell.psd1)
2. Promote the `## [Unreleased]` section in [CHANGELOG.md](CHANGELOG.md) to
   `## [X.Y.Z] - <date>` (matching the new version), open a fresh empty
   `[Unreleased]` above it, and add the footer compare link
3. Run [scripts/Get-ModuleVersionStatus.ps1](scripts/Get-ModuleVersionStatus.ps1):
   `ReadyToRelease` reads `True` once both release gates below would pass.
   It runs those gates' own functions locally and writes nothing.
   Any module repo can be checked with `-RepoPath <repo root>`.
4. Open a PR, get it reviewed and merged

On merge, [.github/workflows/release.yml](.github/workflows/release.yml)
checks the version is **not yet on PSGallery** (the gallery, not the git tag,
is the source of truth for "already released"), **asserts the manifest and
changelog agree on `X.Y.Z`** (the `assert-changelog-version` action - the
release fails here if you forgot to promote the changelog), runs the unit +
integration tests, then creates a matching `X.Y.Z` git tag, publishes to
PSGallery, and creates a **GitHub Release** whose body is the `X.Y.Z`
CHANGELOG.md section (Common-Automation's `create-github-release`). No manual
tagging or release-notes step required.

Each tail step is idempotent against its real artifact, so the pipeline is
**self-healing**: if publish fails, the tag stays but the version is still
absent from the gallery, so simply re-running the release (or
`Re-run failed jobs`) re-publishes instead of skipping. Publish self-skips a
version already on the gallery, and the GitHub Release is skipped if it already
exists - so a retry never double-publishes or errors on a duplicate, and a
stuck tag can no longer block a release.

Add entries under `[Unreleased]` as you merge feature work, so step 2 at
release time is only the rename. GitHub Releases attach to this module
(`X.Y.Z`) stream; the `vN` actions stream below stays release-free - those
tags are ref pins, not published artifacts.

**One-time setup:** add your PSGallery API key as a repository secret named
`PSGALLERY_API_KEY` under Settings -> Secrets and variables -> Actions.
Generate a key at [powershellgallery.com/account/apikeys](https://www.powershellgallery.com/account/apikeys).

### Shipping an action / workflow release (for `@vN` consumers)

When you change a reusable workflow under `.github/workflows/` or a
composite action under `.github/actions/`, downstream repos pinning
`uses: …@vN` will not see the change until you publish new action tags.
Run from any branch:

```powershell
.\scripts\Publish-VersionTags.ps1 -Version vX.Y.Z
```

It resolves `origin/master` to an explicit commit SHA, creates the
immutable `vX.Y.Z` tag (refuses to re-point), and force-moves the rolling
`vX` tag to that SHA. Consumers on `@vX` automatically get the new release
on their next workflow run; consumers can pin to `@vX.Y.Z` for an
immutable reference.

Triggering is intentionally manual so PSGallery does not receive a module
release for what is purely a CI / workflow change.

---

## API reference

Functions are grouped on disk by concern. Top-level utilities sit at the
root of `Public/`; the retry family lives under `Public/Retry/` and is
further subdivided into `TransientErrorStrategies/` and (in a later
step) `BackoffStrategies/`.

### Top-level utilities

### `Assert-RequiredProperties`

Validates that a PSCustomObject has all required properties present and
non-empty. All violations are collected before throwing so the consumer
sees the full picture in one run rather than fixing one field at a time.

| Parameter      | Type          | Required | Description                                              |
|----------------|---------------|----------|----------------------------------------------------------|
| `-Object`      | object        | Yes      | The PSCustomObject to validate (e.g. a config entry)     |
| `-Properties`  | string[]      | Yes      | Property names that must be present and non-empty        |
| `-Context`     | string        | Yes      | Identifies the object in error messages, e.g. `"VM 'ubuntu-01'"` |

```powershell
Assert-RequiredProperties `
    -Object $vm `
    -Properties @('vmName', 'ipAddress') `
    -Context "VM '$($vm.vmName)'"
```

---

### `ConvertTo-Array`

Wraps a value in a single-element array if PowerShell unrolled it down to a
scalar, and returns an existing array unchanged. Use after any pipeline or
`ConvertFrom-Json` call where a one-item result must still be enumerable.

| Parameter   | Type   | Required | Description                          |
|-------------|--------|----------|--------------------------------------|
| `-Value`    | object | Yes      | The value to normalise to an array   |

```powershell
$entries = ConvertTo-Array ($json | ConvertFrom-Json)

foreach ($entry in $entries) { # safe even when $json had one element
    ...
}
```

---

### `Invoke-ModuleInstall`

Installs a module from PSGallery if absent or below the minimum required version,
then loads the highest installed version into the global scope,
so the calling script's commands resolve to that version.

- The install is for the current user, and rides out the gallery's transient failures for about 5 min.
  A permanent failure, such as a misspelt name, fails at once.
- Loaded copies of other versions are unloaded first.
- A copy of that version already loaded is reused, not run again,
  including one another module loaded through `RequiredModules`.

| Parameter        | Type    | Required | Description                                                     |
|------------------|---------|----------|-----------------------------------------------------------------|
| `-ModuleName`    | string  | Yes      | The module to install and import                                 |
| `-MinimumVersion`| Version | No       | Minimum acceptable version; any installed version accepted if omitted |

```powershell
# Install with a minimum version constraint
Invoke-ModuleInstall `
    -ModuleName 'Pester' `
    -MinimumVersion '5.0'

# Install if absent, accept any version
Invoke-ModuleInstall `
    -ModuleName 'Posh-SSH'
```

---

### Retry (`Public/Retry/`)

#### Loop

### `Invoke-WithExitCodeRetry`

Exit-code counterpart to `Invoke-WithRetry`. Native commands (`netsh`,
`git`, `docker`, `wsl`, ...) signal failure through `$LASTEXITCODE`, not
exceptions, so `Invoke-WithRetry`'s `ShouldRetry` predicates cannot
classify them. This loop reads `$LASTEXITCODE` after each attempt and
reuses the same backoff strategies.

Contract: the script block's final statement must be the native command
whose exit code matters - `$LASTEXITCODE` is read immediately after the
block returns. Thrown exceptions are not retried here; use
`Invoke-WithRetry` for exception-classified retry.

Retriability is intentionally limited to a data-driven exit-code set
(`-RetryableExitCode`), keeping the function true to "retry on the exit
code". For anything a set cannot express - "retry all except these
permanent codes", ranges, classifying on stderr - throw inside the
script block and use `Invoke-WithRetry`, whose `ShouldRetry` strategies
are the home for predicate-based classification.

| Parameter            | Type        | Required | Description                                                                                                                |
|----------------------|-------------|----------|----------------------------------------------------------------------------------------------------------------------------|
| `-ScriptBlock`       | scriptblock | Yes      | The work to attempt. Its pipeline output is the return value on success (exit 0).                                          |
| `-BackoffStrategy`   | hashtable   | No       | A `@{ Name; GetDelay }` strategy. `GetDelay` receives `(attempt, $null)` - exit-code failures carry no `ErrorRecord`, so the same strategies that pair with `Invoke-WithRetry` work unchanged. Defaults to `New-ExponentialBackoffStrategy`. |
| `-MaxAttempts`       | int         | No       | Total attempts including the first. Defaults to `3`. Pass `1` to disable retry.                                            |
| `-RetryableExitCode` | int[]       | No       | Exit codes that count as retryable. Empty (default) means any non-zero. Pass a set to retry only those, fail fast on the rest. |
| `-OperationName`     | string      | No       | Label surfaced in the per-retry warning and failure message. Defaults to `native command`.                                |

```powershell
# Refresh a netsh portproxy rule, absorbing a transient iphlpsvc hiccup.
Invoke-WithExitCodeRetry `
    -OperationName 'netsh portproxy add' `
    -ScriptBlock {
        & netsh interface portproxy add v4tov4 `
            listenaddress=0.0.0.0 `
            listenport=2222 `
            connectaddress=192.168.137.10 `
            connectport=22 |
            Out-Null
    }
```

---

### `Invoke-WithRetry`

Generic retry loop. The classification of "what counts as retryable" is
supplied by hashtable-shaped retry strategies (`ShouldRetry`
predicates); the inter-attempt pacing comes from a backoff strategy
(`GetDelay` provider). Multiple retry strategies are OR-composed: if
any predicate returns `$true`, the loop retries; if none match, the
failure propagates immediately. The matched strategy's `Name` is
surfaced in the per-retry warning so operators can tell which policy
fired when several are composed.

`-BackoffStrategy` defaults to `New-ExponentialBackoffStrategy`
(2s -> 4s -> 8s, capped at 30s) because that policy fits both currently
known call sites (HTTP + file-lock); callers wanting a different curve
pass one explicitly.

| Parameter         | Type          | Required | Description                                                                                  |
|-------------------|---------------|----------|----------------------------------------------------------------------------------------------|
| `-ScriptBlock`    | scriptblock   | Yes      | The work to attempt. Its return value is the function's return value on success.             |
| `-RetryStrategy`  | hashtable[]   | Yes      | One or more `@{ Name; ShouldRetry }` strategies. Mandatory so "never retries" cannot happen silently. |
| `-BackoffStrategy`| hashtable     | No       | A `@{ Name; GetDelay }` strategy. Defaults to `New-ExponentialBackoffStrategy`.              |
| `-MaxAttempts`    | int           | No       | Total attempts including the first. Defaults to `3`. Pass `1` to disable retry.              |
| `-OperationName`  | string        | No       | Label surfaced in the per-retry warning. Defaults to `operation`.                            |

```powershell
# Network call with default exponential backoff.
$json = Invoke-WithRetry `
    -OperationName 'Adoptium release lookup' `
    -RetryStrategy (New-TransientNetworkRetryStrategy) `
    -ScriptBlock { Invoke-RestMethod $uri }

# File-lock with a tighter attempt budget.
Invoke-WithRetry `
    -OperationName 'delete VHDX' `
    -RetryStrategy (New-FileLockRetryStrategy) `
    -MaxAttempts 5 `
    -ScriptBlock { Remove-Item $vhdxPath `
        -Force `
        -ErrorAction Stop }
```

---

#### Transient-error strategies (`Public/Retry/TransientErrorStrategies/`)

### `New-TransientNetworkRetryStrategy`

Builds a retry-strategy hashtable matching transient network failures
(DNS hiccups, connection drops, 5xx responses, HttpClient timeouts) for
use with `Invoke-WithRetry`. 4xx HttpResponseExceptions and non-network
errors are treated as permanent so failures stay fast.

Takes no parameters. Returns:

```powershell
@{
    Name = 'TransientNetwork'
    ShouldRetry = { param($ErrorRecord) <bool> }
}
```

```powershell
Invoke-WithRetry `
    -ScriptBlock { Invoke-RestMethod $uri } `
    -RetryStrategy (New-TransientNetworkRetryStrategy)
```

---

### `New-FileLockRetryStrategy`

Builds a retry-strategy hashtable matching `System.IO.IOException`
anywhere in the exception chain - the canonical Hyper-V VMMS
handle-release case where `Remove-Item` briefly fails after `Remove-VM`.
`UnauthorizedAccessException` is intentionally **not** matched: ACL
problems will not resolve on their own, and retrying just stalls the
caller before the real error surfaces.

Takes no parameters. Returns:

```powershell
@{
    Name = 'FileLock'
    ShouldRetry = { param($ErrorRecord) <bool> }
}
```

```powershell
Invoke-WithRetry `
    -ScriptBlock { Remove-Item `
        -Path $vhdxPath `
        -Force `
        -ErrorAction Stop } `
    -RetryStrategy (New-FileLockRetryStrategy) `
    -MaxAttempts 5
```

---

### `New-TransientPowerShellModuleInstallRetryStrategy`

Builds a retry-strategy hashtable matching transient PSGallery
source-resolution failures emitted by `Install-Module` /
`Install-Package` (e.g. `Unable to resolve package source`). Generic
network failures (DNS, timeout, 5xx) are intentionally out of scope -
OR-compose with `New-TransientNetworkRetryStrategy` to cover both.
Permanent errors (typos, signature mismatches, auth) propagate
immediately so misconfiguration fails fast instead of burning the
full attempt budget.

Takes no parameters. Returns:

```powershell
@{
    Name = 'TransientPowerShellModuleInstall'
    ShouldRetry = { param($ErrorRecord) <bool> }
}
```

```powershell
Invoke-WithRetry `
    -ScriptBlock { Install-Module Foo -ErrorAction Stop } `
    -RetryStrategy @(
        (New-TransientPowerShellModuleInstallRetryStrategy),
        (New-TransientNetworkRetryStrategy)
    ) `
    -MaxAttempts   6
```

---

#### Backoff strategies (`Public/Retry/BackoffStrategies/`)

All four factories return the same hashtable shape consumed by
`Invoke-WithRetry` via `-BackoffStrategy`:

```powershell
@{
    Name = '<curve name>'
    GetDelay = { param($Attempt, $LastError) <seconds> }
}
```

`GetDelay` receives the current attempt number (1-based) and the most
recent `ErrorRecord` so custom providers can adapt the delay to the
failure (HTTP 429 `Retry-After`, deadline-aware backoff, ...).

### `New-ExponentialBackoffStrategy`

Doubles the delay each attempt, capped at a configurable ceiling.
Formula: `delay = min(InitialDelaySeconds * 2^(Attempt - 1), MaxIntervalSeconds)`.
Defaults (2s initial, 30s cap) suit the currently known call sites
(HTTP + file-lock).

| Parameter              | Type | Required | Description                                  |
|------------------------|------|----------|----------------------------------------------|
| `-InitialDelaySeconds` | int  | No       | Seconds before the first retry. Default `2`. |
| `-MaxIntervalSeconds`  | int  | No       | Upper bound per attempt. Default `30`.       |

```powershell
$backoff = New-ExponentialBackoffStrategy `
    -InitialDelaySeconds 1 `
    -MaxIntervalSeconds 10
```

---

### `New-LinearBackoffStrategy`

Grows the delay linearly per attempt up to a cap.
Formula: `delay = min(StepSeconds * Attempt, MaxIntervalSeconds)`.

| Parameter             | Type | Required | Description                                  |
|-----------------------|------|----------|----------------------------------------------|
| `-StepSeconds`        | int  | No       | Increment per attempt. Default `2`.          |
| `-MaxIntervalSeconds` | int  | No       | Upper bound per attempt. Default `30`.       |

```powershell
$backoff = New-LinearBackoffStrategy `
    -StepSeconds 2 `
    -MaxIntervalSeconds 10

# Delays: 2, 4, 6, 8, 10, 10, ...
```

---

### `New-ConstantBackoffStrategy`

Returns the same delay on every attempt. Use when the failure has a
known fixed recovery window (service restart cycle, fixed lease
renewal, ...) and exponential growth would just oversleep.

| Parameter       | Type | Required | Description                          |
|-----------------|------|----------|--------------------------------------|
| `-DelaySeconds` | int  | No       | Delay returned every call. Default `2`. |

```powershell
$backoff = New-ConstantBackoffStrategy -DelaySeconds 5
```

---

### `New-CustomBackoffStrategy`

Wraps a caller-supplied `GetDelay` script block in the standard
backoff-strategy hashtable shape. Escape hatch for cases the built-ins
do not cover (HTTP 429 `Retry-After`, jittered exponential,
deadline-aware backoff).

| Parameter        | Type        | Required | Description                                                                |
|------------------|-------------|----------|----------------------------------------------------------------------------|
| `-DelayProvider` | scriptblock | Yes      | Called as `& $DelayProvider $Attempt $LastError`; must return seconds.     |
| `-Name`          | string      | No       | Label surfaced by `Invoke-WithRetry` in the per-retry warning. Default `Custom`. |

```powershell
$jittered = New-CustomBackoffStrategy `
    -Name 'JitteredExponential' `
    -DelayProvider {
        param($Attempt, $LastError)

        $base = [Math]::Min(
            2 * [Math]::Pow(2, $Attempt - 1),
            30)

        $base + (Get-Random -Minimum 0 -Maximum 2)
    }
```

---

### Timing tree (`Public/Timing/`)

An arbitrary-depth timing framework. Every span is a node
`{ Order; Name; Status; ElapsedMs; Source; Children }`; a *context* object
owns the root node plus a current-node stack, so spans nest simply by running
one `Measure-TimingSpan` inside another. Accumulation is by name-within-parent
(a span run once per VM sums into one node), and `Failed` is sticky (a later
success does not clear an earlier failure). The framework only observes:
exceptions propagate unchanged, so wrapping existing control flow never alters
it.

#### `New-TimingSpanTree`

Creates the root node and returns the context every other timing verb
operates on. The context is `{ Root; Stack; NextOrder }`, with the stack
seeded by the root so the first span attaches as a top-level child.

| Parameter    | Type   | Required | Description                                                     |
|--------------|--------|----------|-----------------------------------------------------------------|
| `-RootName`  | string | Yes      | Display name of the root node; the report's total line.         |
| `-Source`    | string | No       | Optional provenance tag for the root, carried through the merge.|

```powershell
$tree = New-TimingSpanTree -RootName 'runner-lifecycle'
```

---

#### `Initialize-TimingSpanTree`

Optionally pre-declares a nested skeleton under the root so conditionally-run
branches are visibly accounted for (rendered `SKIPPED`) instead of being
absent. Pre-declaration is optional - any span first seen via
`Measure-TimingSpan` / `Add-TimingSpanDuration` is created lazily anyway.

| Parameter   | Type       | Required | Description                                                              |
|-------------|------------|----------|--------------------------------------------------------------------------|
| `-Tree`     | context    | Yes      | The context from `New-TimingSpanTree`.                                    |
| `-Skeleton` | object[]   | Yes      | Nested declaration: plain strings and/or `@{ Name; Children; Source }`.  |

```powershell
Initialize-TimingSpanTree `
    -Tree $tree `
    -Skeleton @(
        'Setup',
        @{
            Name = 'Phase 1';
            Children = @(
                'boot VM',
                'wait for SSH') },
        'Teardown'
    )
```

---

#### `Measure-TimingSpan`

Times `-Action` as a span under the current node: finds-or-creates the node,
pushes it (so anything the action itself times nests beneath), accumulates the
elapsed, sets terminal status, and pops on both the success and failure paths.
The action's output streams back to the caller.

| Parameter | Type        | Required | Description                                              |
|-----------|-------------|----------|----------------------------------------------------------|
| `-Tree`   | context     | Yes      | The context from `New-TimingSpanTree`.                   |
| `-Name`   | string      | Yes      | Span name; unique within the current node's children.    |
| `-Action` | scriptblock | Yes      | Work to time. Runs as-is; exceptions propagate.          |
| `-Source` | string      | No       | Provenance tag applied on first creation of the node.    |

```powershell
Measure-TimingSpan `
    -Tree $tree `
    -Name 'Phase 1' `
    -Action {
        Measure-TimingSpan `
            -Tree $tree `
            -Name 'boot VM' `
            -Action { Start-Vm }
    }
```

---

#### `Add-TimingSpanDuration`

The measure-less primitive: folds a pre-measured elapsed value into a span
under the current node (no scriptblock, so the span is a leaf contribution).
Same accumulation and sticky-`Failed` semantics as `Measure-TimingSpan`.

| Parameter    | Type    | Required | Description                                             |
|--------------|---------|----------|---------------------------------------------------------|
| `-Tree`      | context | Yes      | The context from `New-TimingSpanTree`.                  |
| `-Name`      | string  | Yes      | Span name; unique within the current node's children.   |
| `-ElapsedMs` | int64   | Yes      | Milliseconds to add to the span's running total.        |
| `-Failed`    | switch  | No       | Mark the span `Failed` (sticky) - the work threw.       |
| `-Source`    | string  | No       | Provenance tag applied on first creation of the node.   |

```powershell
Add-TimingSpanDuration `
    -Tree $tree `
    -Name 'provider: files' `
    -ElapsedMs 1200
```

---

#### `Export-TimingSpanTree`

Serialises a context's whole tree to the versioned nested-JSON schema so
another process can import and graft it. The document is
`{ "schema": "e2e-timing/v1", "root": { ...node... } }` with camelCase keys,
explicit `children[]`, first-class `status`, and invariant-culture numbers
(a subtree graft, not a timestamp trace). The caller owns `-Path`; its parent
directory must exist.

| Parameter | Type    | Required | Description                                             |
|-----------|---------|----------|---------------------------------------------------------|
| `-Tree`   | context | Yes      | The context from `New-TimingSpanTree`.                  |
| `-Path`   | string  | Yes      | Destination JSON file (typically a per-invocation temp).|

```powershell
Export-TimingSpanTree `
    -Tree $tree `
    -Path $env:TIMING_TREE_OUTPUT_PATH
```

---

#### `Import-TimingSpanTree`

Rebuilds a child's export into an in-memory subtree (the same
`List[object]`-backed node shape the live framework mints) for grafting under
a part span. Defensive by contract: a missing, empty, malformed, or root-less
file yields `$null` with a warning and never throws, so a crashed child never
fails the parent's own end-of-run report.

| Parameter | Type   | Required | Description                                            |
|-----------|--------|----------|--------------------------------------------------------|
| `-Path`   | string | Yes      | The JSON file written by `Export-TimingSpanTree`.      |

```powershell
$subtree = Import-TimingSpanTree -Path $childTempPath
if ($null -ne $subtree) {
    <graft $subtree.Children under the part span>
}
```

---

#### `Write-TimingSpanReport`

Renders a timing tree as a depth-indented, single-colour console block: one row per span under the root, with its
fixed-width status tag, its own elapsed seconds (a dash for a span that never ran) and its percent of its parent,
closed by a `total observed` line for the root. Seconds are invariant-culture `F2` on every host.
Percents and the total use a span's effective elapsed, the larger of its own and its children's sum,
so a root with no elapsed of its own still totals its top-level spans,
and a grafted subtree reporting more than its parent keeps the parent's children at or below 100%.

| Parameter | Type             | Required | Description                                                                   |
|-----------|------------------|----------|-------------------------------------------------------------------------------|
| `-Tree`   | context or node  | Yes      | A context from `New-TimingSpanTree`, or a bare node such as an imported subtree, rendered as its own root. |

```powershell
Write-TimingSpanReport -Tree $tree

# Render just an imported child subtree.
Write-TimingSpanReport -Tree (
    Import-TimingSpanTree -Path $childJson)
```

---

#### 2-level compat shims

The pre-generalisation phase/sub-step verbs, re-expressed as thin wrappers over
the core above. They share one module-scoped default context (created by
`Initialize-PhaseTimings`), so callers keep the exact 2-level signatures - no
`-Tree` argument to thread. Prefer the context-explicit core verbs for new
code; these exist to migrate existing call sites to one framework without a
rewrite, and their behaviour is byte-for-byte the pre-generalisation surface.

| Shim | Maps to | Notes |
|---|---|---|
| `Initialize-PhaseTimings -Phases` | `New-TimingSpanTree` + `Initialize-TimingSpanTree` | Re-declares the default context. `-Phases` items are a phase name string or `@{ Name; SubSteps }`; a fresh call clears prior state. |
| `Invoke-WithPhaseTimer -Name -Action` | `Measure-TimingSpan` (depth-1) | Throws if the phase was not declared via `Initialize-PhaseTimings` (a typo fails loudly rather than lazily appearing). |
| `Invoke-WithSubStepTimer -Parent -Name -Action` | `Add-SubStepDuration` (stopwatch wrapper) | Times a sub-step under the named parent phase; accumulates across calls (per-VM loop), sticky-`Failed`. |
| `Add-SubStepDuration -Parent -Name -ElapsedMs [-Failed]` | `Resolve-TimingSpanChildNode` + accumulate | Measure-less: folds a pre-measured elapsed under a sub-step of the named parent phase. Throws if the parent was not declared. |
| `Write-PhaseTimingReport` | (legacy renderer over the default context) | Emits the byte-identical 2-level report: fixed banner, sub-steps indented two spaces, top-level-only total. Use `Write-TimingSpanReport` for the arbitrary-depth, percent-aware report. |
| `Export-PhaseTimingTree -Path` | `Export-TimingSpanTree` (default context) | The export counterpart of `Write-PhaseTimingReport`: serialises the default context to the cross-process JSON schema (`e2e-timing/v1`). No-op (no throw) when the context was never initialised, so it is safe in the same outer finally. Lets a shim consumer hand its tree to a parent process without a `-Tree` handle. |
| `Export-PhaseTimingTreeIfRequested [-EnvVariableName]` | `Export-PhaseTimingTree` (guarded) | Self-guarding opt-in wrapper: reads the output-path env var (default `TIMING_TREE_OUTPUT_PATH`) and exports only when it is set; unset/empty or a never-initialised context is a no-op. Single-sources the env-var name so a child emitter makes one call instead of hand-writing `if ($env:...) { Export-PhaseTimingTree ... }`. |

```powershell
Initialize-PhaseTimings -Phases @(
    'Acquire',
    @{
        Name = 'Post-provisioning';
        SubSteps = @(
            'cloud-init wait',
            'files') }
)

Invoke-WithPhaseTimer `
    -Name 'Acquire' `
    -Action { Start-VmAcquisition }

Invoke-WithPhaseTimer `
    -Name 'Post-provisioning' `
    -Action {
        Invoke-WithSubStepTimer `
            -Parent 'Post-provisioning' `
            -Name 'cloud-init wait' `
            -Action { Wait-CloudInit }
    }

# called from an outer finally so it prints on failure too
Write-PhaseTimingReport

# opt-in cross-process handoff: exports only when
# TIMING_TREE_OUTPUT_PATH is set (a parent E2E process
# then imports and grafts it); unset = console report only
Export-PhaseTimingTreeIfRequested
```

---

## Reusable CI

The composite actions under `.github/actions/` and the reusable workflows
under `.github/workflows/` are consumed by sibling repos
(`Infrastructure-GitHub`, `Infrastructure-HyperV`, `Infrastructure-Secrets`,
`Infrastructure-GitHubRunners`, ...). They are the canonical implementation;
sibling repos call them via `workflow_call` and `uses:` references to
`@master` rather than duplicating the logic.

| Reusable workflow | Purpose |
|---|---|
| `ci-powershell.yml` | `unit` job (static lints - parse gate, bare-`return @()`, PSScriptAnalyzer - then Pester unit tests on Windows) plus an `integration` job gated behind it (`needs: unit`) that runs Docker-host and SSH-target Pester integration tests on Ubuntu; each integration shape is scanned first and skipped when the repo has no tests for it |
| `tag.yml` | Creates a git tag from the manifest version |
| `publish.yml` | Publishes a module directory to PSGallery |
| `release-tail.yml` | Tags the manifest version, publishes to PSGallery and cuts a GitHub Release, in one job |

### What a test run reports

The unit, Docker-host and SSH-target runners all run Pester through one function,
so they report alike and judge a run alike:

- Pester is pinned to one exact version, installed only when missing.
- A run fails on a failed test, on a `BeforeAll` or `AfterAll` that throws,
  and on a test file that does not load.
  A test file that loads and holds no test passes, with a "No tests ran" line.
- The log ends with every failure: its kind, name, file and line, and error.
  On GitHub each one is also an error annotation on that line of the pull request.
  GitHub shows 10 error annotations per step;
  past that, a line says how many more are in the log alone.
- The Docker-host runner names, apart from test files with failures,
  the test files whose run could not happen at all:
  a container that did not start, or a run that broke before any result.
  Either kind fails the run.
- Every runner needs `-TestsRoot`, the repo under test.

One composite is consumed **outside** those workflows and is worth calling
out, because its audience is wider than this repo's own domain:

| Composite | Purpose |
|---|---|
| `assert-pwsh` | Fails fast with an actionable message when `pwsh` is not on PATH. The bootstrap check for any workflow in this family whose steps run `shell: pwsh` |

`assert-pwsh` is the one bash-shelled action here, and deliberately so: when
the missing thing *is* the interpreter, no PowerShell-written preflight can
run to report it, and the operator sees only a bare `pwsh: command not
found` from whichever composite executed first. It runs as the first step of
both `ci-powershell.yml` jobs, and Common-DotNet's `ci-dotnet.yml` stages
this repo to call it too - every step in that workflow is `shell: pwsh`, so
it has the same prerequisite despite not being a PowerShell repo. The check
lives here rather than in each consumer because the prerequisite is
identical everywhere and the value is in the message, not the test.

This repo also *consumes* Common-Automation's reusable lint workflows for its
own YAML and bash surfaces, the same way sibling repos consume the table above:

| Consumer workflow | Delegates to (in `Common-Automation`) |
|---|---|
| `ci-yaml.yml` | `ci-yaml.yml` - actionlint, action-validator, yamllint, ansible-lint (each auto-skips when its surface is absent) |
| `ci-bash.yml` | `ci-bash.yml` - shellcheck on the `scripts/` shims, check-sh-executable, bats |

Run the same checks locally via three sibling shims (Docker required; each shims to
Common-Automation's engine - pointed at this repo through
`CONSUMER_REPO_PATH` - so local and CI cannot drift). `Common-Automation`
must be a sibling checkout (`..\Common-Automation`):

- `scripts/run-ci-yaml-and-bash.sh` (+ `.bat`) - PRIMARY local entry: runs the full
  lint suite AND the bats tests (local equivalent of this repo's `ci-yaml.yml` +
  `ci-bash.yml`).
- `scripts/run-lint-yaml-and-bash.sh` (+ `.bat`) - run a single half: the LINT half
  only (shellcheck, actionlint, action-validator, yamllint, ansible-lint).
- `scripts/run-tests-bash.sh` (+ `.bat`) - run a single half: the bats TEST half only.

---

## Repo structure

```text
Common-PowerShell/
|- Common.PowerShell/
|  |- Private/                          # Module-internal helpers (not exported); mirrors Public\ layout
|  |  |- ModuleInstallation/            # The steps of Invoke-ModuleInstall
|  |  |  |- Get-HighestInstalledModule.ps1
|  |  |  |- Import-ModuleIntoGlobalScope.ps1
|  |  |  `- Install-GalleryModule.ps1
|  |  |- Retry/
|  |  |  `- Assert-RetryStrategyShape.ps1
|  |  `- Timing/                        # Timing-tree internals (node factory / mint / accumulate / skeleton walk / JSON map)
|  |     |- New-TimingSpanNode.ps1
|  |     |- Resolve-TimingSpanChildNode.ps1
|  |     |- Add-TimingSpanNodeElapsed.ps1
|  |     |- Add-TimingSpanSkeletonBranch.ps1
|  |     |- ConvertTo-TimingSpanExportNode.ps1
|  |     |- ConvertFrom-TimingSpanImportNode.ps1
|  |     |- Format-TimingSpanElapsed.ps1        # shared elapsed-column authority (both renderers)
|  |     `- Get-TimingSpanStatusTag.ps1         # shared status -> tag authority (both renderers)
|  |- Public/
|  |  |- Assert-RequiredProperties.ps1
|  |  |- ConvertTo-Array.ps1
|  |  |- ModuleInstallation/
|  |  |  `- Invoke-ModuleInstall.ps1
|  |  |- Retry/                         # Retry family (loop + strategies)
|  |  |  |- Invoke-WithRetry.ps1             # generic retry loop
|  |  |  |- TransientErrorStrategies/       # ShouldRetry classifiers
|  |  |  |  |- New-FileLockRetryStrategy.ps1
|  |  |  |  |- New-TransientNetworkRetryStrategy.ps1
|  |  |  |  `- New-TransientPowerShellModuleInstallRetryStrategy.ps1
|  |  |  `- BackoffStrategies/              # GetDelay providers
|  |  |     |- New-ConstantBackoffStrategy.ps1
|  |  |     |- New-CustomBackoffStrategy.ps1
|  |  |     |- New-ExponentialBackoffStrategy.ps1
|  |  |     `- New-LinearBackoffStrategy.ps1
|  |  `- Timing/                        # Arbitrary-depth timing framework (model + accumulation + JSON handoff + renderer + 2-level compat shims)
|  |     |- New-TimingSpanTree.ps1
|  |     |- Initialize-TimingSpanTree.ps1
|  |     |- Measure-TimingSpan.ps1
|  |     |- Add-TimingSpanDuration.ps1
|  |     |- Export-TimingSpanTree.ps1
|  |     |- Import-TimingSpanTree.ps1
|  |     |- Write-TimingSpanReport.ps1
|  |     |- Initialize-PhaseTimings.ps1      # 2-level compat shim (default context)
|  |     |- Invoke-WithPhaseTimer.ps1        # 2-level compat shim
|  |     |- Invoke-WithSubStepTimer.ps1      # 2-level compat shim
|  |     |- Add-SubStepDuration.ps1          # 2-level compat shim
|  |     |- Write-PhaseTimingReport.ps1      # 2-level compat shim (legacy report)
|  |     |- Export-PhaseTimingTree.ps1       # 2-level compat shim (default-context JSON export)
|  |     `- Export-PhaseTimingTreeIfRequested.ps1  # 2-level compat shim (self-guarding opt-in export)
|  |- Common.PowerShell.psm1        # Dot-sources Public\ (recursively); exports Public functions
|  `- Common.PowerShell.psd1        # Module manifest (version, GUID, exports)
|- Tests/                               # One .Tests.ps1 per function, in a tree that mirrors the code's
|  |- *.Tests.ps1, ModuleInstallation/, Retry/, Timing/  #   Mirrors Common.PowerShell\Public\
|  |- actions/                          #   Mirrors .github\actions\: one folder per action, lib\ for shared functions
|  |  `- Fixtures/                      #     What several of those suites share
|  |- scripts/                          #   Mirrors scripts\
|  `- Integration.DockerHost/           # Integration tests - run in Docker only
|- .github/
|  |- actions/                          # Reusable composite actions (canonical)
|  |  |- assert-pwsh/                      # Bash preflight: fails fast when pwsh is absent (also consumed by Common-DotNet's ci-dotnet.yml)
|  |  |- check-version-is-new/
|  |  |- lint-no-bare-return-empty-array/  # Regex lint: bans bare `return @()` (invoked by ci-powershell.yml)
|  |  |- lint-powershell-parses/           # Syntax gate: parses every .ps1/.psm1/.psd1 via the PS parser
|  |  |- lint-powershell-psscriptanalyzer/ # PSScriptAnalyzer gate: full rule set (settings .psd1 = rule SSOT)
|  |  |- publish/
|  |  |- run-unit-tests/                   # Unit test runner (canonical)
|  |  |  |- Run-Tests.ps1                     #   Entry point: dispatch + optional self-logging
|  |  |  |- ModuleRegistration.Tests.ps1      #   Shared module-registration test (injected)
|  |  |  `- lib/                              #   Helpers, one per file, dot-sourced
|  |  |     |- Get-UnitTestFiles.ps1             #     Discovers unit test files (excludes Docker dirs)
|  |  |     |- Invoke-UnitTestRun.ps1            #     Picks the unit tests of a repo and runs them
|  |  |     `- Limit-TestLogRetention.ps1        #     Prunes old logs via Limit-RetainedItem
|  |  |- run-integration-tests/            # Docker integration test runner (canonical): one container per test file
|  |  |  |- Run-IntegrationTests.ps1          #   Entry point: lists the runs, mounts what they read, closes on the summary
|  |  |  |- ModuleExports.Tests.ps1           #   Shared module-exports test (injected)
|  |  |  `- lib/                              #   Helpers, one per file, dot-sourced
|  |  |     |- ConvertTo-TestFileInfos.ps1       #     Test files the workflow's scan step already found
|  |  |     |- Get-ContainerRelativePath.ps1     #     A host path as the container sees it
|  |  |     |- Get-ContainerRunContract.ps1      #     Mount paths and exit codes the host and the container agree on
|  |  |     |- Get-ContainerTestRuns.ps1         #     One run per test file, then the shared test
|  |  |     |- Install-ManifestRequiredModule.ps1 #    A manifest's required module, at the version it declares, with retries
|  |  |     |- Invoke-ContainerTestRun.ps1       #     Runs one test file in a container, returns its exit code
|  |  |     |- New-ContainerMounts.ps1           #     What every container mounts, Pester included
|  |  |     |- New-ContainerPesterScript.ps1     #     The script that container runs
|  |  |     `- Write-ContainerRunSummary.ps1     #     Names failed files apart from files that could not run
|  |  |- run-ssh-integration-tests/        # SSH integration test runner (canonical): Pester on the host, target in a container
|  |  |  `- Run-SshIntegrationTests.ps1       #   Entry point
|  |  |- scan-integration-tests/
|  |  |- tag-from-manifest/
|  |  `- lib/                             # Functions several actions share, one per file, dot-sourced
|  |     |- Find-ModuleDirectory.ps1        #   The module root: the subdirectory named like its .psd1
|  |     |- Format-GitHubErrorAnnotation.ps1 #  One GitHub error annotation, escaped, for a lint hit or a test failure
|  |     |- Get-LatestChangelogVersion.ps1  #   The topmost released version in CHANGELOG.md
|  |     |- Get-LintExcludePatterns.ps1     #   Paths no lint scans (the staged .powershell-common/)
|  |     |- Get-LintFiles.ps1               #   Files to lint, by extension, exclusions applied
|  |     |- Import-PesterRunnerFunctions.ps1 #  Script, not a function: dot-sourced, loads pester\ and the annotation functions
|  |     |- Test-LintPathExcluded.ps1       #   Whether a path falls under an exclusion
|  |     |- Test-ModuleVersionPublished.ps1 #   Whether a module version is already on PSGallery
|  |     |- Write-AnnotationLimitNotice.ps1 #   Says when a step writes more error annotations than GitHub shows (10)
|  |     |- Write-LintReport.ps1            #   Prints the verdict and each annotation with its file and line, returns the exit code
|  |     `- pester/                         #   How every test runner runs Pester; loaded through Import-PesterRunnerFunctions
|  |        |- ConvertTo-ReportPath.ps1        #     A path as a run in a container saw it, as the host knows it
|  |        |- Find-RequiredPester.ps1         #     The installed copy of the pinned Pester version, if any
|  |        |- Get-PesterFailureLocation.ps1   #     The file and line a failure's error points at
|  |        |- Get-PesterFailures.ps1          #     Everything that failed: tests, setup or teardown, test files that did not load
|  |        |- Get-RequiredPesterVersion.ps1   #     The one pinned Pester version
|  |        |- Install-RequiredPester.ps1      #     Installs that version when it is missing
|  |        |- Invoke-PesterRun.ps1            #     Runs Pester, reports the failures, returns how many there were
|  |        |- Write-PesterFailureAnnotations.ps1 #  One GitHub error annotation per failure
|  |        `- Write-PesterFailureRecap.ps1    #     Lists the failures at the end of the run
|  `- workflows/                       # Reusable workflows (canonical)
|     |- ci-powershell.yml                # unit + integration (Docker) jobs; integration needs unit
|     |- tag.yml
|     |- publish.yml
|     |- release.yml
|     |- release-tail.yml                 #   Tag, publish and GitHub Release in one job, for every module repo's release.yml
|     |- ci-bash.yml                      #   Consumer wrapper -> Common-Automation ci-bash (shellchecks scripts\ shims)
|     `- ci-yaml.yml                      #   Consumer wrapper -> Common-Automation ci-yaml (actionlint/yamllint/...)
|- docs/
|  `- work/
|     |- planned/                       # One plan per feature, in build order in its README.md
|     `- landed/                        # Plans whose every step has landed, indexed in its README.md
|- scripts/                  # User-facing entry-point scripts
|  |- Install.ps1            # Installs from source for local development
|  |- Publish.ps1            # Local publish to PSGallery for any module repo; asks for the API key masked
|  |- Publish-VersionTags.ps1 # Publishes GitHub Actions vX.Y.Z + rolling vX tags
|  |- Find-GitBashExecutable.ps1     # Helper dot-sourced by Publish-VersionTags
|  |- Get-SshTestImageName.ps1       # Helper dot-sourced by Run-IntegrationTests-AgainstDockerTarget: the image name CI builds
|  |- Get-ModuleVersionStatus.ps1  # Reports a module's manifest, changelog and PSGallery versions against the release gates
|  |- Run-Tests.ps1          # Runs Pester unit tests locally (thin wrapper)
|  |- Run-IntegrationTests-InDocker.ps1  # Integration tests in Docker (thin wrapper)
|  |- Run-IntegrationTests-AgainstDockerTarget.ps1  # Builds the SSH test image when missing, then runs the SSH integration tests
|  |- run-ci-yaml-and-bash.sh / .bat     # PRIMARY local entry: full lint suite + bats tests -> Common-Automation
|  |- run-lint-yaml-and-bash.sh / .bat   # Lint half only (shellcheck/actionlint/action-validator/yamllint/ansible-lint)
|  |- run-tests-bash.sh / .bat           # Bats test half only -> Common-Automation
|  `- fix-permissions.sh / .bat  # Re-stages +x on tracked *.sh via the Common-Automation engine
|- .gitattributes           # Pins *.sh -> LF, *.bat -> CRLF (Linux runners reject CRLF shebangs)
`- README.md
```
