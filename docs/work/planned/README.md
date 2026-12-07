# Planned Features

The order the plans in this folder are built in, and how far each has got.

- [Order](#order)
- [Landed](#landed)

## Order

Plans are built from the top down, so a plan's row says when it runs.
A plan that builds on another sits below it.
Steps land in order, so Landed names the last step carrying a `**Landed:**` line,
and Steps the plan's last step, both as the plan writes them, such as `R15` or `10B`.
Depends on names the plans that must land first, with the repository for a plan kept elsewhere,
and Why says what the plan fixes.
A plan whose steps have all landed moves to [Landed](#landed).

| Landed | Steps | Plan | Depends on | Why |
| -----: | ----: | --- | --- | --- |
|   none |  none | [PowerShell Complexity Gate](powershell-complexity-gate.md) | none | The shared CI measures no function's complexity |

## Landed

Plans whose every step has landed, newest first.

None yet.
