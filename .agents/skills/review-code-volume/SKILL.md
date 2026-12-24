---
name: review-code-volume
description: Report how much code the user committed per day across their repositories, without changing anything. Use when the user asks how much code they wrote or generated, how many lines of code per day, or for that review again.
---

Report how much code the user committed over time, and what explains the large numbers. This skill only reads and reports.

## Count

Run `scripts/count-lines.rb` from the repository root instead of writing a new counter. `--help` explains what it counts and its options.

Find when the previous review was asked for in `~/.claude/history.jsonl`. Each line has the message in `display` and its time in `timestamp`, in milliseconds. Use the last request for a review of the whole period before the current one, not a question about a day or two. Report both the whole period and the days since that review, for example with a second run with `--since`. If there is no earlier review, report the whole period and say so.

## Explain

Explain the spikes from the largest commits and from new repositories. Look at a commit when its subject does not say what made it large, such as a port, reformatting, moved code, generated files, or a new project from a template.

## Report

- Totals and daily averages for the whole period and since the previous review.
- The daily numbers, as a chart when a chart tool is available.
- The spikes and their causes.
- What is counted, that only repositories on this machine are included, that today is partial, and that lines measure volume, not value.
