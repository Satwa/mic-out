# Working on Mic Out

Read `README.md`, then `Sources/Core`: it is the contract between folders. Then `gh board guide`.

## Rules for agents
- One task per agent, claimed with `gh board claim <n> <name>`. Work on branch `t/<n>-<slug>`, in your own worktree.
- Only change the paths under the task's "Touches". If you need something else, comment on the issue and stop.
- Open a pull request with the template once `scripts/check.sh` passes, and move the task to `in-review`. Never merge it.
- Another agent than the author reviews. The coordinator then merges.
- Satwa delegated the whole build: the coordinator also approves `contract` changes and pull requests labelled
  `review:human`. Satwa is only asked about money, accounts, certificates, scope, and what happens to the voice.

## This is someone's Mac
- Never open a real microphone, play a sound or change a default device. The coordinator runs those checks one at a
  time, at low volume. List what they should check under "Not verified".
- Reading the properties of devices is fine: it opens nothing.
- Nothing is recorded, and the app has no network code.

## Code
- Swift 6 with strict concurrency. Prefer Apple frameworks and well-known libraries over your own code.
- Comments explain why. No dead code, no duplicates. Every behaviour has a test.
- Every text exists in English and French.
- Atomic conventional commits.
