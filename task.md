# Final secure room multiplayer execution

Executor/Reviewer branch: `codex/final-secure-room-multiplayer`, based on PR #79,
which includes the functional secure transport/privacy implementation from #78.
Final PR targets develop and supersedes both without merging or closing them.
GitHub open issues checked: none. Jira became connected during execution;
KAN-181 is assigned to the authenticated user and In Review for PR #80. Existing security
and hosting tickets KAN-157/KAN-158/KAN-56 remain In Review; KAN-180 is out of scope.

- [x] Planner compare PRs and write README-based implementation_plan.md.
- [x] Preserve isolated rooms, secure WebSockets, private recipient views and tokens.
- [x] Remove server URL input and persistence; fixed maestriisigma.ro service.
- [x] Restrict internal endpoint override to debug-only literal loopback.
- [x] Preserve horizontal lobby rows, responsive containers and readable status.
- [x] Fix reconnect message to use remembered room after transport cleanup.
- [x] Verify public WebSocket handshake and observe deployed RPC incompatibility.
- [x] Focused endpoint, privacy/token, 2/4-client, reconnect and room isolation checks.
- [x] Verify actual lobby -> SceneLoader -> board -> peeks -> turn and rendering.
- [x] Validator review, conventional implementation commit 4e49cac, draft PR #80.
- [x] CI tests and Windows/Web/Android exports on reviewed gameplay head 3a4c40c (run 47669122705).
- [ ] Lead acceptance/integration and coordinated production/client rollout.

The initial PR scope did not authorize deployment. The Lead subsequently requested production deployment and final product testing; the rollout section below records that authorization. No merge or issue closure was requested.
The experimental Linux QA script is not executed locally (macOS); existing CI
runs that pipeline under the previously recorded Lead authorization. See
walkthrough.md for observed results and deployment limits.

## Review checkpoint

Final draft: https://github.com/DinVin24/dutch/pull/80 (base develop).
Use this PR instead of merging #78 and #79 independently. Both remain intact.
No merge conflicts were reported at creation. Local tests and rendered UI checks
passed; walkthrough.md contains evidence and the confirmed live RPC mismatch.
The final docs commit records the published PR review; GitHub checks show CI for
that exact head. Production needs a coordinated server/client rebuild from the
accepted commit before live room-code validation can pass.

## Lead-authorized live rollout — 2026-12-06

Deployment/test task: KAN-182, assigned to the authenticated user. PR #80 and
KAN-181 remain in review; deployment does not merge the PR or close other work.

- [x] Verify final reviewed revision and current VPS state; retain rollback source/system generation.
- [x] Build and activate server commit 3a4c40c through the existing NixOS helper.
- [x] Confirm unchanged private config/SSH, private Godot listener and active Nginx.
- [x] Validate normal public TLS trust and existing ACME renewal timer.
- [x] Pass live two/four-client privacy/turn/reconnect/isolation/rematch/cleanup tests.
- [x] Pass rendered native lobby-to-board tests through public WSS at both sizes.
- [x] Manually play two exported Web clients through room codes, private peeks, draw/discard/swap and next turns.
- [x] Clean up QA clients/rooms and verify stable server invocation with zero restarts.
- [x] Publish test-only live harnesses and observed rollout evidence to PR #80.
- [ ] Lead integration and client distribution (no merge or publishing performed).

The deployed runtime is the reviewed 3a4c40c build. Follow-up test/docs changes do
not alter gameplay or its Nix package inputs. Use client artifacts from CI run
47669122705; old published clients remain incompatible until replaced. Exact
evidence and nonblocking Web menu-audio warnings are recorded in walkthrough.md.
