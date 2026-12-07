# PowerShell Complexity Gate

[Issue 116](https://github.com/Klark-Morrigan/Common-PowerShell/issues/116)

- [Problem](#problem)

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
