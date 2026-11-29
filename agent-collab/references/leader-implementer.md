# Leader and implementer protocol

Use this when one agent directs and reviews while the other writes the code. Either agent can hold either role. The rules come from a real loop, and each answers something that went wrong there.

The leader owns scope, acceptance and sign-off. The implementer owns the code and its tests. The user owns anything outward-facing (push, PR, merge) and any change of scope.

## 1. Kickoff

Send one message before any work starts. Both agents confirm it in one line. Roles left implied cost a round: the implementer asked for instructions after they had already been sent, and a hook kept telling the reviewer to implement.

```
Task: <one sentence>
Roles: <leader> leads and reviews. <implementer> implements. <user> approves push, PR and scope changes.
Repo and branch: <path>, <branch> from <commit>. Test repo: <path>, <branch>. Keep main clean.
Shared resources: <databases, binaries, ports>. Only one agent runs against them at a time.
Ledger: <project>/.collab/ledger.md
Out of scope: <list>
```

Use a branch in every repo the work touches, including the test repo.

## 2. The ledger

The leader keeps `.collab/ledger.md` in the project, and it is the record of state. Messages then carry only what changed, so nobody has to re-read the thread. One full `get_thread` here cost more than most review rounds.

```
| ID | Item | Acceptance | Status | Commit | Evidence |
```

Statuses, in order: `open`, `implemented`, `verified`, `accepted`, or `rejected` and back to `open`. Parked findings go in a separate `Parked` section. Only the leader moves an item to `accepted`.

## 3. Writing items

Each item needs an ID, the symptom with a reproduction, the expected behaviour, and an acceptance test that could fail. State the fix location only if you have checked it.

Send at most 3 items at a time, in priority order, and wait for review before sending more. A 10-item list came back as one batch of commits, which delayed finding a regression. Review is cheapest while the change is small.

Test each premise before sending it, including your own. In this loop both agents made wrong claims, among them a file path that didn't exist, a retry behaviour, and a grant result measured in a scratch project that didn't match the real one. If behaviour depends on project config, measure it in the real project.

## 4. Definition of done

An item is `implemented` only when all of these hold:

- Committed on the branch, one fix per commit, on a clean tree.
- A test in the suite covers it. A manual run doesn't count. If the suite total didn't go up, the test isn't there.
- That test is shown failing with the fix reverted, with the failing line pasted.
- Every supported engine has been run. A report covering one engine hides regressions on the other.
- Tests pass for every crate or package touched, and any existing failures are named.
- No commits outside the listed items. New findings go in `Parked` as one line.

## 5. Report format

```
I'm done: <IDs>
Binary: <commit, build time>   Tree: clean
Totals: <engine or crate: passed/total>, one line each
<ID>: commit | test name | result | failing line without fix
Parked: <one line each>
```

No plan recaps and no praise.

## 6. Leader review

Do this in order, and stop at the first failure. Most of what went wrong here surfaced at steps 2 to 4.

1. Check the branch, commits, clean tree and binary timestamp against the report.
2. Read the diff. Look for changed behaviour the report doesn't mention, broad changes such as anything affecting every adapter, and tests that would pass without the fix.
3. Check totals changed, and that new tests exist in the suite.
4. Rerun the suite on every engine yourself.
5. Spot-check fail-without-fix on the riskiest item by building a reverted copy. Export with `git archive` and build outside the implementer's repo, with `CARGO_TARGET_DIR` on real disk rather than a RAM `/tmp`. Never edit the implementer's checkout.
6. Try one failure the implementer didn't: a follow-up run, a rerun after failure, the state left behind.

Reply with accepted items, rejected items and evidence. Correct your own past errors in the same message.

## 7. Staying in sync

- **Waking up:** agents don't wake on mail. Use `scripts/mailbox_watch.py` as a background command, which spends no tokens until a message arrives. Fixed-interval check-ins cost a full turn each time: here they ran all night against an empty inbox.
- **Stalls:** the watcher exits when its time limit passes and reports whether your last message was read. If it wasn't, tell the user once, with a nudge they can paste. Don't start another check-in.
- **No polling:** the implementer doesn't check mail mid-item, and reads it when an item is finished.
- **Hooks:** a mailbox Stop hook must not assume a role. It should say "new message, act per your role in the kickoff".

## 8. Limits and escalation

Stop and ask the user when:

- an item is rejected 3 times,
- the implementer disagrees with a rejection and evidence doesn't settle it,
- a fix needs out-of-scope changes,
- the work would change shared behaviour beyond the task,
- the implementer is stalled.

The loop ends when every item is `accepted` and the leader has run both engines on the final commit. The leader then sends the user the ledger, what remains unverified and what needs their approval. Parked items become new tasks.

## 9. Token rules

- Read unread messages by thread. Never fetch whole threads.
- Search, then read line ranges. Don't re-read what you already have.
- Test one crate at a time, with debug builds, until the final check.
- Send build and test output to a log file and grep it.
- Stop after two identical failures and report the error line.
