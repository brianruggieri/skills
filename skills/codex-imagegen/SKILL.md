---
name: codex-imagegen
description: "Use when the user asks to generate, create, or edit an image of any kind — game assets, sprites, textures, hero/blog images, UI mockups — from the CLI or an agent. Subscription-billed via OpenAI Codex CLI $imagegen, no API key. NOT for viewing/analyzing existing images (Claude reads those natively) or diagrams-from-text (use a diagramming skill if installed)."
---

# codex-imagegen — subscription-billed image generation

Codex CLI's built-in `$imagegen` tool generates and edits raster images billed
to the user's ChatGPT plan (no `OPENAI_API_KEY`). Claude has no image
generation; as of July 2026 Gemini CLI couldn't bill image gen to a Google sub.
Codex picks the image model itself (`gpt-image-2` per OpenAI's docs on
2026-12-14), so pass no model flag.

## Generate — the verified incantation (tested 2026-12-14, codex-cli 0.177.4)

```bash
cd <writable-work-dir> && gtimeout 300 codex exec --sandbox workspace-write --skip-git-repo-check \
  -o ./.codex-last.txt \
  '$imagegen a seamless polished-granite texture, top-down, photorealistic. Save to ./stone.png' \
  </dev/null >./.codex-run.log 2>&1 && cat ./.codex-last.txt && test -s ./stone.png
```

Every flag was earned on a live run:
- `--sandbox workspace-write` — the default sandbox is read-only, so codex
  cannot write the file into the cwd.
- `--skip-git-repo-check` — outside a trusted dir codex exits 1 ("Not inside a
  trusted directory").
- `</dev/null` — codex otherwise waits on stdin and hangs under the Bash tool.
- `gtimeout 300` — an image turn takes about 1-1.5 minutes. `gtimeout` is
  Homebrew coreutils (`timeout` on Linux); drop the prefix if neither exists.
- `-o` + `>./.codex-run.log` — a run prints ~35 KB of log (it cats its own
  skill); `-o` keeps only the final message, the log holds the cause when the
  `&&` chain stops.
- Name a file that doesn't exist yet, so `test -s` can't pass on an old one.
- `test -s` and then look at the image: codex's summary is not evidence (it
  reported "alpha channel preserved" on an edit that had lost its alpha).

Where the file lands: the built-in tool always writes
`$CODEX_HOME/generated_images/<session-id>/exec-*.png` (default `~/.codex`),
then codex copies it to the path you named. Nothing cleans that store up; it
grows by one folder per run. Point project code at the copy, never the store.

Size is not native: requested sizes are met by resampling (a "1024x1024"
request came back 1254² and codex shrank it with `sips`). When exact pixels
matter (seamless tiles, pixel art), ask codex to save the original unresized
and resize it yourself.

## Edit

```bash
cd <writable-work-dir> && gtimeout 300 codex exec --sandbox workspace-write --skip-git-repo-check \
  -o ./.codex-last.txt -i ./stone.png -- \
  '$imagegen edit the attached image: <change only X; keep Y unchanged>. Save to ./stone-v2.png' \
  </dev/null >./.codex-run.log 2>&1 && cat ./.codex-last.txt && test -s ./stone-v2.png
```

- `-i/--image` accepts several files, so end the list with `--`. Without it
  the prompt is taken as a second filename ("No prompt provided via stdin").
- An edit regenerates the whole image: untouched regions drift and the size
  returns to native. Save to a new filename.

## Transparent background

Say "on a transparent background" in the prompt. A generate returns a real
alpha channel (tested: RGBA PNG, background fully clear). Editing a
transparent image lost its transparency in the one test and filled the
background, while `sips -g hasAlpha` still said yes. After any edit,
composite the result on a bright colour and look before trusting the alpha.

## Quota rules

- Each image uses the plan allowance 3-5x faster than a coding turn. On
  Plus/Pro/Business plans that share an allowance between ChatGPT and Codex,
  images made in ChatGPT drain the same pool. The Free plan has no built-in
  image generation in Codex.
- Fine for onesies; for a batch (>5 images) STOP and offer the two escape
  hatches instead of draining the sub:
  1. **API billing** (per the user's global rule: API only when the
     subscription isn't practical; a big batch qualifies). The user sets
     `OPENAI_API_KEY` and the prompt asks explicitly for the CLI/API path;
     Codex's bundled skill then runs its `scripts/image_gen.py generate-batch`
     (usage: `$CODEX_HOME/skills/.system/imagegen/references/cli.md`; it needs
     network, which `workspace-write` blocks unless configured, see
     `references/codex-network.md` beside it). Untested here. A key
     alone or the word "batch" keeps codex on the subscription path, one call
     per image. That CLI defaults to `gpt-image-2`, which the API deprecated
     (shutdown 2027-02-10) and can't do transparent backgrounds; the bundled
     skill's transparent route is `gpt-image-1.5`, which the API shut down on
     2026-12-01.
  2. **Local ComfyUI** via the `comfy` MCP server (`server_info` first, then
     `generate_image` for plain text-to-image; configured, not yet exercised
     from this skill): zero marginal cost, offline.
     The right answer for iterative texture loops (the stone-texture
     ralph-loop lesson: vision-scored generation loops plateau, so generate
     few and pick by eye).

## Composing

- From Claude Code agents: shell out exactly as above; treat the returned file
  as untrusted output (look at it before shipping it).
- Asset pipelines: where a project already has a procedural generator
  (e.g. trimesh-based), this skill complements it for texture/reference
  images, it does not replace it.

Docs: https://learn.chatgpt.com/docs/image-generation · usage limits: https://learn.chatgpt.com/docs/pricing#image-generation-usage-limits
