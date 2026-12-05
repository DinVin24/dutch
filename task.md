# Dedicated authoritative NixOS server

Executor: implementation follows `implementation_plan.md`, baseline `890f83b`.
Lead authorized proceeding without Jira synchronization on 2026-12-05.

- [x] Inspect README rules, WebRTC signaling/RPC contract, and VPS live-installer state.
- [x] Check GitHub issues and recent PRs; no open issues were returned.
- [x] Create `codex/nixos-authority` without changing Git identity.
- [x] Add dedicated lifecycle FSM, automatic room/start/deal handling, and no authority seat.
- [x] Derive registration identities from transport and reject unmapped gameplay requests.
- [x] Preserve RPC declarations, snapshot version, and monotonically increasing room sequences.
- [x] Add a real WebRTC smoke client for baseline scripts.
- [x] Recover rooms after disconnect grace ends the match; prune rematch votes to connected mapped humans.
- [x] Reject network gameplay requests received before the lobby initializes a mapped multiplayer match.
- [x] Package the minimal Godot project and exact runtime for NixOS.
- [x] Validate parsing, extension loading, baseline-client registration and authoritative actions.
- [x] Record independent validation and remaining limitations in `walkthrough.md`.
- [x] Prepare the reusable configuration and persistent deployment instructions for handoff.

Application evidence: the Linux Nix package built successfully, module evaluation
returned `failedAssertions = []`, and two clients with exact baseline `890f83b`
core scripts completed the real Render/WebRTC smoke test, both exiting with
status zero. Checks included invalid lobby requests, unchanged opening state
after invalid actions, four-card deals without an authority seat, normal turns,
and conservation of all 52 cards.

## Permanent hosting

- [x] Inspect the existing disk read-only for Dutch data; none found.
- [x] Record the Lead's declined backup and explicit approval to replace Debian.
- [x] Confirm provider boot controls and recovery console are available.
- [x] Save the current SSH access material permanently outside the repository and test it.
- [x] Add a separate NixOS 26.11 VM policy with bounded logs, resources and maintenance.
- [x] Format only the approved root and boot partitions, mount the target and generate hardware configuration.
- [x] Evaluate the actual target configuration against the official NixOS 26.11 source with no failed assertions.
- [x] Install the system and game package into the disk-backed target store; GRUB completed successfully.
- [x] Boot the installed system from disk and verify SSH, storage and automatic service startup.
- [x] Exercise failure recovery and automatic fresh-room creation.
- [x] Verify two and four original clients after reboot and measure service memory.
- [x] Finish privacy-safe maintainer PDF and agent Markdown, then inspect every PDF page.

Additional release verification remains unexecuted:

- [ ] Visually verify Queen, Jack, matching/mismatching Jump-In, and Dutch scoring with the actual board UI.
- [ ] Exercise reconnect and elimination on either side of the 15-second disconnect grace period.
- [ ] Exercise rematch voting after a voter leaves and inspect consecutive-round results with rebuilt clients.

Do not execute `run_experimental_qa.sh` without the separate explicit Lead permission required by AGENTS.md.

## Version control handoff

The Lead requested a Conventional Commit on `codex/nixos-authority` and
explicitly excluded merging. The server implementation, Nix configuration,
validation record and public report artifacts form this commit's scope.

## Follow-up: reproducible new-VPS instructions

Executor follows the documentation-only plan appended to `implementation_plan.md`,
based on `ff451fa`. The existing Jira waiver continues for this slice.

- [x] Read the current application, host-policy and packaging files; preserve the QEMU guest-agent removal.
- [x] Add `nix/DEPLOYMENT.md` with a committed Git-bundle transfer, verified Nixpkgs archive pin and private-host integration path.
- [x] Label commands by machine and explain evaluation, build, boot/test/switch, readiness, client checks, recovery and rollback.
- [x] Link the guide from the main and Nix README files.
- [x] Check guide links, pinned metadata and shell/Nix snippets; independent read-only documentation review passed.
- [x] Record the scoped verification and hand off for the Lead-authorized documentation commit without merging.

Scoped verification passed: 18 terminal blocks and two quoted inner shell bodies
parse in Bash; 75 local Markdown links/anchors resolve; explicit Nixpkgs pins,
classic-host guards, fail-closed checksum/boot steps, root-owned bundle updates,
client exit/PASS collection and provider-neutral privacy were reviewed. Root
verified the official archive checksum/metadata and Git-bundle clone/update
identity. The Validator recorded the evidence and its limits in `walkthrough.md`.
No complete fresh-VPS deployment or new Nix/gameplay run was performed for this
documentation follow-up.

This follow-up does not provision another VPS or change the running server,
game code, modules or report artifacts. The earlier real-host tests
remain the runtime evidence. Leave unrelated texture-import changes and Jira
reconstruction files outside this documentation slice. Do not execute the
separately opt-in experimental QA pipeline.

## Refinement: maintainer workstation independence

- [x] Replace the deployment guide's device-specific local setup with a generic maintainer workstation and required artifact formats.
- [x] Leave tool installation, executable paths, shell syntax, transfers and client process management to each maintainer.
- [x] Keep concrete Bash commands scoped to the NixOS VPS and preserve pins, verification gates and provider-neutral boot guidance.
- [x] Review the revised guide's links, 13 remaining VPS shell blocks and platform-support claims before the documentation commit; independent review and privacy checks passed.

## Follow-up: small deployment scripts

The Lead requested university-project simplicity. The manual playbook is replaced
by one import into the existing private NixOS configuration and one upload command.

- [x] Add a small committed-source uploader and a VPS script calling normal `nixos-rebuild switch`.
- [x] Share the verified Nixpkgs pin across package builds, checks and setup; keep hardware and SSH configuration private.
- [x] Check committed-source selection, dirty/untracked exclusion, target handling and Bash syntax.
- [x] Verify the source hash and evaluate the pinned package/application module in isolation, without activation.
- [x] Refresh the PDF and Markdown handoffs; inspect all 14 PDF pages and check public source hashes/privacy.
- [x] Complete focused Validator review and prepare the scoped commit with AI attribution, without merging.

Use ordinary `systemctl`, `journalctl` and NixOS generation rollback. There is no
custom release manager or private-configuration rewriting. The helpers have not
been activated on the live VPS or exercised on a fresh VPS; previous installed-host
and multiplayer checks remain the runtime evidence. Experimental QA was not run.

## Follow-up: model texture cleanup

- [x] Correct the chicken model's missing image URI without changing mesh data.
- [x] Keep Godot's stable 3D import settings for the generated take-animation texture.
- [x] Verify fresh/repeated imports, a loaded chicken material texture and no additional asset changes.
- [x] Complete focused review and prepare the scoped follow-up commit for CI and integration into `develop`.
