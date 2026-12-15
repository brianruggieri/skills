# trigger-eval

Measures skill trigger reliability: does a skill's frontmatter description
fire on the prompts it should, and stay silent on the ones it shouldn't?
The one failure mode a ~100-skill library can't see by eye (adopted from
Chase AI's skill-evals post, rebuilt on our headless-claude-hygiene rules).

## Run

```bash
./run.sh brain-sleep                 # uses prompts/brain-sleep.txt, haiku
./run.sh my-skill --model claude-sonnet-5
./run.sh curling-research --cwd ~/git/curling   # project-scoped skills need an in-scope cwd
                                                 # --cwd runs --permission-mode default (prompts) so
                                                 # prompt text can't mutate the repo; TRIGGER_EVAL_UNSAFE_CWD=1 forces dontAsk
```

Exit 0 = perfect matrix; nonzero = at least one MISS or ERR (or quota gate refused).

## Prompt sets

`prompts/<skill>.txt`, one prompt per line:
- `+ ` prefix — realistic user ask that MUST load the skill
- `- ` prefix — adjacent-sounding ask that must NOT load it

Negative prompts are the valuable half: write them as near-misses
(same vocabulary, different intent), not obviously-unrelated asks.

## Mechanics & caveats

- Each prompt is one headless `claude -p` capped at `--max-turns 2` on
  haiku by default — we're testing the trigger, not the task. ~6 prompts
  ≈ pennies and a couple of minutes.
- Detection = a `Skill` tool invocation for the target skill in the run's
  session JSONL. Sessions persist deliberately (the transcript is the
  artifact) under neutral `/tmp/te-w<cksum>` project dirs — the name is
  deliberately skill-agnostic so it doesn't leak the answer into the
  model's cwd; known junk, session-archaeology filters them.
- Quota gate at 85% runs first; the nested-session hang is avoided with
  `env -u CLAUDECODE -u CLAUDE_CODE_ENTRYPOINT`.
- **Skill-listing budget.** Claude Code fits the skill listing into ~1%
  of the model's context. Past that it lists user and plugin skills by
  name only; only built-ins keep their descriptions. With ~130 skills
  installed, a 200k-context model (Haiku) on stock settings sees no user
  or plugin descriptions at all. Measured 2026-12-15 on Claude Code
  2.1.334: the run's `skill_listing` attachment had descriptions on 15 of
  130 lines, none of them user or plugin skills, and the `codex-imagegen`
  matrix scored 3/6. With `SLASH_COMMAND_TOOL_CHAR_BUDGET=100000`, all
  130 lines had descriptions and the same matrix scored 5/6. So `run.sh`
  exports `SLASH_COMMAND_TOOL_CHAR_BUDGET=100000` unless the environment
  already sets it, and prints the budget in effect. The default matrix
  therefore measures the description itself, which no stock session on
  a machine this full is guaranteed to see. 1M-context models (Fable,
  Opus 5.5, Sonnet 5.5, Haiku 5.5) get about 30,000 chars, and with ~130
  skills (~57,000 chars in full) about 55 user and plugin skills are
  still listed by name only. The descriptions dropped are those of the
  skills invoked least (per the docs; 2.1.334 ranks by `skillUsage` in
  `~/.claude.json`, undocumented), which makes a
  new or rarely used skill under test the likeliest to lose its
  description. A stock Haiku 4.5 session sees none. To measure the stock,
  name-only behavior, pass `--stock-budget`; to keep every description
  in normal sessions, raise `skillListingBudgetFraction` in settings.
- The matrix loads the INSTALLED skill (`~/.claude/skills/<skill>`, often
  a symlink to a checkout), not a copy in the `--cwd` project: a
  project-scope `.claude/skills/<skill>` with the same name does not
  shadow it (probe-verified). Test a candidate description where the
  installed link points.
- `claude -p` runs with `</dev/null`: it reads inherited stdin, which in
  the loop is the prompts file, and appends it to every prompt. A call
  that writes no transcript or hits an API error (401, quota) scores
  `ERR`, not a pass.
- Trigger behavior is model-dependent: a matrix that passes on haiku is
  a floor, not a ceiling. Re-run with your daily-driver model before
  trusting a borderline skill description.
- When shipping a NEW skill: write the prompt set first, run the matrix,
  then iterate the frontmatter description until clean — cheaper than
  discovering a never-fires skill months later.
