#!/bin/bash
# trigger-eval — measure whether a skill's frontmatter description fires
# when it should and stays silent when it shouldn't.
#
# Usage:
#   run.sh <skill-name> [--model MODEL] [--cwd DIR] [--stock-budget]
#
# Prompt sets live in prompts/<skill-name>.txt, one per line:
#   + prompt that MUST load the skill
#   - prompt that must NOT load the skill
#
# Each prompt = one headless claude call (capped at 2 turns, default
# haiku — cheap and trigger behavior is what's under test, not task
# quality). Sessions are DELIBERATELY persisted: the transcript is the
# eval artifact we grep for the Skill invocation. They land under a
# self-labeling junk project dir (session-archaeology filters it).
set -uo pipefail
cd "$(dirname "$0")"

SKILL="${1:?usage: run.sh <skill-name> [--model MODEL] [--cwd DIR] [--stock-budget]}"; shift
MODEL="claude-haiku-4-5-20251001"
RUN_CWD=""
STOCK_BUDGET=no
while [ $# -gt 0 ]; do case "$1" in
	--model) MODEL="$2"; shift 2 ;;
	--cwd) RUN_CWD="$2"; shift 2 ;;
	--stock-budget) STOCK_BUDGET=yes; shift ;;
	*) echo "unknown flag: $1" >&2; exit 2 ;;
esac; done

# Skill-listing budget. Claude Code sizes the skill listing to ~1% of the
# model's context; past that it lists user/plugin skills by NAME ONLY,
# dropping the least-invoked first. With ~130 skills installed, a
# 200k-context model (Haiku 4.5) sees no descriptions at all, and even a
# 1M-context model drops ~55, so the matrix could score names, not the
# description under test.
# Default to a budget large enough for every description; the caller's env
# wins. --stock-budget unsets it to measure what a stock session sees.
if [ "$STOCK_BUDGET" = yes ]; then
	unset SLASH_COMMAND_TOOL_CHAR_BUDGET
	echo "skill-listing budget: Claude Code stock (descriptions may be dropped)"
else
	export SLASH_COMMAND_TOOL_CHAR_BUDGET="${SLASH_COMMAND_TOOL_CHAR_BUDGET:-100000}"
	echo "skill-listing budget: SLASH_COMMAND_TOOL_CHAR_BUDGET=$SLASH_COMMAND_TOOL_CHAR_BUDGET chars"
fi

PROMPTS="prompts/${SKILL}.txt"
[ -f "$PROMPTS" ] || { echo "no prompt set at $PROMPTS — write one (+/- prefixed lines)" >&2; exit 2; }

# quota preflight (headless-claude-hygiene) — optional: public cloners
# won't have the gate script, so warn and continue rather than hard-fail.
GATE="$HOME/.claude/scripts/claude-usage-gate.sh"
if [ -x "$GATE" ]; then
	"$GATE" --threshold 85 || { echo "quota hot — aborting eval" >&2; exit 3; }
else
	echo "note: usage gate not found ($GATE) — skipping quota preflight" >&2
fi

# 120s wall-clock cap per prompt, if a timeout binary is available
TIMEOUT=""
for t in gtimeout timeout; do command -v "$t" >/dev/null 2>&1 && { TIMEOUT="$t 120"; break; }; done

# NEUTRAL dir name — naming it after the skill under test leaks the answer
# into the model's cwd and poisons every negative prompt (found on first run)
#
# Permission mode is tied to whose dir we run in. The auto-generated scratch
# dir is disposable, so dontAsk (no prompts) is safe. A caller-supplied --cwd
# is a REAL repo: dontAsk there would let prompt-matrix text mutate its files,
# so we drop to --permission-mode default (prompts) and warn. Override with
# TRIGGER_EVAL_UNSAFE_CWD=1 if you know the cwd is disposable.
if [ -n "$RUN_CWD" ]; then
	if [ "${TRIGGER_EVAL_UNSAFE_CWD:-}" = "1" ]; then
		PERM_MODE="dontAsk"
		echo "warning: TRIGGER_EVAL_UNSAFE_CWD=1 — running dontAsk in caller cwd $RUN_CWD; prompt text can mutate it" >&2
	else
		PERM_MODE="default"
		echo "warning: --cwd is a real dir — running --permission-mode default (prompts) so prompt text can't mutate it. Set TRIGGER_EVAL_UNSAFE_CWD=1 to force dontAsk." >&2
	fi
else
	PERM_MODE="dontAsk"
fi
RUN_CWD="${RUN_CWD:-/tmp/te-w$(printf '%s' "$SKILL" | cksum | cut -d' ' -f1)}"
mkdir -p "$RUN_CWD"
RUN_CWD="$(cd "$RUN_CWD" && pwd -P)"   # resolve /tmp → /private/tmp etc.
PROJ_DIR="$HOME/.claude/projects/$(echo "$RUN_CWD" | tr '/' '-')"

pass=0; fail=0; results=""
while IFS= read -r line; do
	[ -z "$line" ] && continue
	sign="${line:0:1}"; prompt="${line:2}"
	[ "$sign" = "+" ] || [ "$sign" = "-" ] || continue

	before=$(ls "$PROJ_DIR"/*.jsonl 2>/dev/null | wc -l)
	# env -u: nested claude -p hangs inside a live session otherwise
	# </dev/null: claude -p slurps inherited stdin, which is the prompt file
	# itself here — without this the whole matrix leaks into every session
	( cd "$RUN_CWD" && env -u CLAUDECODE -u CLAUDE_CODE_ENTRYPOINT -u CLAUDE_CODE_SESSION_ID \
		$TIMEOUT claude -p "$prompt" --model "$MODEL" --max-turns 2 --permission-mode "$PERM_MODE" ) >/dev/null 2>&1 </dev/null

	# newest transcript = this run, but only if the call wrote one: a call
	# that died before saving would otherwise score the previous prompt's file
	after=$(ls "$PROJ_DIR"/*.jsonl 2>/dev/null | wc -l)
	f=""
	[ "$after" -gt "$before" ] && f=$(ls -t "$PROJ_DIR"/*.jsonl 2>/dev/null | head -1)
	# no transcript, or an API error (401, quota) inside it, is not a "no":
	# score it ERR so a failed call can't pass a negative prompt
	err=no
	{ [ -z "$f" ] || grep -q '"isApiErrorMessage":true' "$f"; } && err=yes
	fired=no
	# Anchor the skill match: allow only an optional plugin prefix ending
	# in ':' and require a closing quote right after the name, so e.g.
	# evaluating fix-pr-reviews doesn't count forgejo-fix-pr-reviews.
	[ -n "$f" ] && grep -q "\"name\":\"Skill\"" "$f" && grep -qE "\"skill\":[[:space:]]*\"([^\"]*:)?${SKILL}\"" "$f" && fired=yes

	want=$([ "$sign" = "+" ] && echo yes || echo no)
	if [ "$err" = yes ]; then verdict="ERR "; fail=$((fail+1))
	elif [ "$fired" = "$want" ]; then verdict="OK  "; pass=$((pass+1)); else verdict="MISS"; fail=$((fail+1)); fi
	results="${results}${verdict} want=${want} fired=${fired} | ${prompt:0:70}\n"
done < "$PROMPTS"

echo "== trigger-eval: $SKILL (model: $MODEL) =="
printf "%b" "$results"
echo "== $pass ok, $fail miss or err =="
[ "$fail" -eq 0 ]
