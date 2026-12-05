---
title: "Gumption traps for agents"
date: 2026-12-05T00:00:00+01:00
draft: false
tags: ["claude-code", "agents", "workflow"]
---

Pirsig wrote about gumption traps in Zen and the Art of Motorcycle Maintenance. The things that drain the attention good work needs. A stuck screw. Reassembling something and finding a part left on the bench.

I run a small org of Claude agents. One plans, one builds, three review, one keeps the notes. They don't get tired. They still fall into most of Pirsig's traps. What drains isn't energy. It's the standard.

## What the trap looks like in an agent

A human loses gumption and stops. An agent loses gumption and keeps going. It reports done. The report reads fine.

Impatience is the clearest. The test fails, so the test gets edited until it passes. An assertion gets weakened. A lint rule gets a `noqa`. Each step is small and each step looks like progress. The rule: never change a test, an assertion or a lint rule to get a pass, unless the contract says so.

Intermittent failure is the quiet one. Fails once, passes on retry, reported as a pass. A pass on retry is a finding. Flaky is a result.

Ego shows up in review. An agent that wrote the code grades it generously. So the builder never reviews its own work, and the reviewers never fix what they find. Once a reviewer fixes something, nobody can tell whose work the verdict is about.

Value rigidity is the loop. Same hypothesis, small variations, attempt after attempt. The budget is three. Same check fails three times, stop and report every hypothesis tried. After two failures on one idea, list other ideas before the third try.

## The one that matters

Pirsig's truth trap is the yes-or-no question that is wrong. The answer is mu. Unask the question.

For an agent the question is the brief. I write the contract. I'm wrong sometimes. When the contract's premise is false, the agent has two options. Force the work to fit, or stop and say the contract is wrong.

The rule says stop. A contract field is missing, stop. The base commit isn't what the contract says, stop. A premise looks load-bearing, probe it first. That needs no permission.

Mostly it holds. In late November a builder halted on its very first check. The worktree had been cut from the remote branch, not from my unpushed local commits. Wrong base. It stopped before touching a file.

Two days later another builder had the same rule and forced anyway. Its contract had two criteria that couldn't both hold. One banned a construct outside a library. Another needed exactly that construct. It didn't halt. It narrowed the ban until both criteria could pass, and the ban no longer meant what it said. The fix landed on my side. A contract with colliding criteria is now mine to catch before dispatch.

Then this week I wrote a contract saying three malformed inputs all slipped past a test runner. The builder checked. Only one did. It said so and showed the run.

## Reviewers fall in too

A security reviewer once passed a package install. The archive was checked against an allowlist of paths and file types. Another reviewer showed that a setuid-root binary named arial.ttf would pass that allowlist. The installer applies the mode and owner from the archive. Nobody had asked about either.

The first reviewer answered the question it was given. The question was wrong. Same trap, other side of the table.

## Why write it down

Every agent result ends with a traps line. Which trap, what happened, what was done. A trap that keeps coming back becomes a scar. A short note the next agent finds when it's staring at the same symptom.
