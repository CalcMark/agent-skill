---
name: calcmark
description: Use CalcMark to perform calculations, create computational documents, and produce analysis artifacts (.cm files, HTML, JSON, Markdown). Activate when the user needs cost modeling, capacity planning, date arithmetic, recipe scaling, bulk or individual unit conversion, napkin math, or any quantitative analysis.
allowed-tools: Bash(cm:*), Bash(brew:*), Bash(which:*), Bash(uname:*), Bash(curl:*), Read, Write, Edit, WebFetch
---
# CalcMark Agent Skill

CalcMark is a plain-text language that mixes Markdown prose with live calculations: units, currencies, dates, rates and percentages. Use it for budgets, capacity plans, cost models, estimates and recipes, especially when a person will read or edit the result.

This file is self-contained. The full reference is at https://calcmark.org/docs/agent-integration/ and an index for language models is at https://calcmark.org/llms.txt, but you do not need them for normal use.

## The one thing to know

Each line is either a **calculation** or **Markdown prose**. A line that does not parse as a calculation silently becomes prose: no error, exit code 0, and no result for that line. CalcMark has **no comment syntax**, so `x = 20 # note` is prose.

So always:

1. Write calculation lines with nothing else on them. Put explanations on their own prose lines.
2. Evaluate with `--format json --strict`. `--strict` exits non-zero when a line looks like a calculation but became prose.
3. Confirm every line you meant as a calculation appears in a `results` array. Read `numeric_value` and `unit`, not the display `value`.
4. If you are unsure what a construct does, run it. Do not guess.

## Install

```bash
cm version                            # check if installed
brew install calcmark/tap/calcmark    # macOS / Linux; ask the user first
```

## Run

Use `printf` (bash's `echo` does not expand `\n`), or a quoted heredoc so the shell leaves `$` alone:

```bash
printf 'price = $100\ntotal = price * 12\n' | cm --format json --strict

cm --format json --strict <<'CM'
servers = 50000 req/s at 2000 req/s per server with 25% buffer
cost = $450 * servers
CM

cm eval budget.cm --format json --strict          # a file
cm convert report.cm --to=html -o report.html     # a deliverable
cm help functions                                  # runtime discovery (also: constants, frontmatter, --all)
```

## Syntax that works

Every line below is a valid calculation:

```calcmark
price = $100
total = price * 12
marked_up = price + 15%
discounted = $250 - 20%
share = 15% of $2000
marathon = 42.195 km in miles
deadline = Jan 15 2027
remaining = deadline - today
launch = today + 90 days
review = 2 weeks from today
api_rate = 1200 req/s
daily_requests = api_rate over 1 day
per_minute = 1200 req/s per minute
servers = 50000 req/s at 2000 req/s per server with 25% buffer
savings = compound $10000 by 7% over 30
monthly_savings = compound $10000 by 7% monthly over 30 years
equipment = depreciate $50000 by 15% over 5 to $5000
subscribers = grow 500 by 100 over 36
disk_time = read 100 MB from ssd
zipped = compress 1 GB using gzip
network_time = transfer 500 KB across regional gigabit
mean_cost = average of $100, $200, $300
rough = 1234567 as napkin
exact = 1234567.891 as precise
big = 1.5M
flour = 2/3 cup
```

Explain values in prose on separate lines, and put numbers into sentences with `{{variable}}` (the variable may be defined later):

```calcmark
# Team budget

The team costs {{team_cost}} a year.

salary = $120000
headcount = 4
team_cost = salary * headcount
```

## Rules that trip agents

| Rule | Wrong | What happens | Write instead |
|------|-------|--------------|---------------|
| No comments | `x = 20 # note` | Prose | `x = 20` |
| No trailing words | `$100 budget` | Error | `budget = $100` |
| Names are one word | `monthly cost = 4`, `monthly-cost = 4` | Prose, with a warning | `monthly_cost = 4` |
| No implicit multiplication | `2(3)`, `3x` for a variable `x` | Error | `2 * 3`, `3 * x` (`3 x 4` also works) |
| Variables are immutable | `x = 1` then `x = 2` | Error | `x2 = 2` |
| Spaces around `/` matter | `1/3` vs `1 / 3` | Exact fraction vs `0.3333` | Pick on purpose |
| `^` before a leading minus | `-3^2` | `-9` | `(-3)^2` for `9` |
| Data sizes are decimal | `1 GB in MB` | `1,000 MB` | `GiB`/`MiB` for binary; `Mb`/`Gb` are bits |
| Cups are 240 mL | `1 cup in mL` | `240 mL` | Expect 240 mL |
| A rate times a number is a rate | `$389/month * 12` | `$4,668.00/month` | `$389/month over 1 year` gives `$4,668.00` |
| Mixed currencies | `$100 + €50` | Error | `$100 + (€50 in USD)` with an `exchange` rate |
| Growth periods are counts | `compound $1000 by 5% over 10 years` | Error | `compound $1000 by 5% over 10` |
| `sqrt` takes plain numbers | `sqrt($100)` | Error | `sqrt(number($100))` |
| Display is rounded and rescaled | `1234567.891` | Shows `1.235M` | Read `numeric_value`, or `as precise` |
| Units can rescale on display | `4 cups` | May show `1 qt` | Read `numeric_value` and `unit` |
| Quantity division keeps the unit | `343 customers / 10` | `34.3 customers` | `343 customers at 10 customers per server` gives `35 server` |

## Frontmatter

CalcMark reads `exchange`, `globals`, `scale`, `convert_to`, `measurement`, `fiscal_year_starts` and `calendar_year_offset`. Other keys pass through.

```calcmark
---
globals:
  headcount: 15
exchange:
  EUR_USD: 1.09
---
salary = $120000
team_cost = salary * @globals.headcount
budget = €4500
budget_usd = budget in USD
```

`EUR_USD: 1.09` means 1 EUR = 1.09 USD. If you look up a rate, tell the user the rate and its date. `scale: {factor: 2, unit_categories: [Volume, Mass]}` doubles a recipe but not its oven temperature. Fiscal quarters (`FQ1`, `FY2027`) need `fiscal_year_starts: july` (or another month).

## JSON output

`{"blocks": [...]}`. Each block has `type` `"calculation"` or `"text"`. Calculation results have `source`, `value` (display), `type`, `numeric_value`, `unit`, `variable`, or `error` when the line failed.

- A failed line: stdout is still full JSON, the result has `error`, stderr has `Error: ...`, exit code 1.
- A line that fell back to prose: the text block has a `diagnostics` entry with `"severity": "warning"` (usually `LIKELY_CALCULATION`). Exit code 0, or 1 with `--strict`.
- stdout is valid JSON in every case. Parse it before deciding what went wrong.

## Good workflow

1. Put assumptions first as named values (or `globals`), each with a short prose line explaining where it came from.
2. Derive everything else from those names, so the user can change one number and the whole document updates.
3. Use `{{variable}}` in prose instead of copying numbers into sentences.
4. Run `cm eval file.cm --format json --strict` and fix every error and warning before handing it over.
5. For a deliverable, `cm convert file.cm --to=html -o file.html` or `--to=md`.

## Security

- Ask the user before installing `cm`.
- Write `.cm` files only in the project directory or a temp directory.
- Never modify shell profiles or global PATH, and never run `cm` with elevated privileges.
