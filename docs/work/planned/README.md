# Planned Features

The order the plans in this folder are built in, and how far each has got.

- [Order](#order)

## Order

Plans are built from the top down, so a plan's row says when it runs.
A plan that builds on another sits below it.
Steps land in order, so Landed names the last step carrying a `**Landed:**` line,
and Steps the plan's last step, both as the plan writes them, such as `R15` or `10B`.
Hits counts how often sessions ran into the plan's problem, as the plan's Problem section counts them, at least 1.
Depends on names the plans that must land first, with the repository for a plan kept elsewhere,
and Why says what the plan fixes.
A plan whose steps have all landed moves, file and row, to [landed](../landed/README.md).

| Landed | Steps | Hits | Plan | Depends on | Why |
| -----: | ----: | ---: | --- | --- | --- |
|      0 |     4 |    1 | [PowerShell Complexity Gate](116-powershell-complexity-gate.md) | none | The shared CI measures no function's complexity |
