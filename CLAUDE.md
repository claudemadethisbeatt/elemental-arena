@AGENTS.md

<!--
All shared rules live in AGENTS.md (imported above) so Claude Code, Gemini and Codex follow the same
instructions. Add notes here only if they apply to Claude Code alone.
-->

## Claude Code notes

- Claude Code is Developer 1's implementation agent. It performs the routine GitHub operations listed
  in AGENTS.md ("Routine GitHub operations") with the GitHub CLI (`gh`), and stays inside the
  boundaries listed there.
- Developer 2 works with Gemini on their own branches. Read their open PRs before touching shared
  files, and never push to or rewrite their branches.
