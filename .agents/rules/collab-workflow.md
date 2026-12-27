---
trigger: model_decision
description: "Consult whenever collaborating across multiple people or AI agents, creating/merging work branches, using ./collab.sh, or merging JSON workspaces in state/workspaces/."
---

# Multi-Person & AI-Friendly Collaboration Workflow

## 1. Never Work Directly on `main`
- Code & scene changes: start an isolated branch with `./collab.sh start <name>` (or add `--worktree` for parallel AI agents working simultaneously in separate folders).
- World / entity / trigger / story edits inside Godot: save your work as a named layer in **`F7`** (`state/workspaces/<name>.json`) instead of overwriting `state/region.json` directly.

## 2. Standard Human / AI Loop
1. `./collab.sh start <task-name>` — branch `work/<task-name>` off latest `main`.
2. Make focused changes. Run `./verify.sh` (must print `GREEN LIGHT`).
3. `./collab.sh save "concise summary"` — verifies, commits, and pushes `work/<task-name>`.
4. `./collab.sh sync` — pulls latest `main` into your branch; inspect `./collab.sh json-status` if any merge conflicts appear.
5. `./collab.sh merge <task-name>` — safely merges `work/<task-name>` into `main` with `--no-ff`, runs `./verify.sh`, **auto-rolls back** on failure, and pushes `main`.
6. `./collab.sh done <task-name>` — cleans up the merged branch/worktree.

## 3. JSON Workspace 3-Way Merge (`F7` / `CommandBus`)
- Commands: `save_workspace`, `load_workspace`, `merge_workspace` (`strategy`: `"abort_on_conflict" | "theirs" | "ours" | "keep_both"`).
- Non-conflicting additions and modifications across teammates auto-merge cleanly by entity/trigger/story node ID.
- Every merge creates a pre-merge safety backup in `state/snapshots/pre_merge_*.json` and writes a machine-readable report to `bridge/collab_report.json`.
- Click **`Export AI Brief`** in `F7` to dump all pending workspace diffs into `bridge/collab_report.json` so an AI assistant can inspect and refine them cleanly.
