#!/usr/bin/env python3
"""Build the self-contained maintainer handoff PDF and its source manifest."""

from __future__ import annotations

import hashlib
import io
import json
import os
import re
from pathlib import Path
import shutil
from xml.sax.saxutils import escape

from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_LEFT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (
    BaseDocTemplate, Flowable, Frame, KeepInFrame, PageBreak, PageTemplate,
    Paragraph, Preformatted, Spacer, Table, TableStyle,
)
from pypdf import PdfReader, PdfWriter

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "output/pdf"
OUT.mkdir(parents=True, exist_ok=True)
PDF = OUT / "dutch-authoritative-server-maintainer-report.pdf"
BASELINE = "890f83beb1b37104bcca4a2099dfe19b02177501"
DATE = "5 December 2026"
INK = colors.HexColor("#142B40")
TEAL = colors.HexColor("#007F7B")
MUTED = colors.HexColor("#51616F")
LINE = colors.HexColor("#DCE4E9")
PALE = colors.HexColor("#F1F6F8")
AMBER = colors.HexColor("#8C5314")
W = A4[0] - 88

font_choices = [
    (Path(os.environ.get("DUTCH_REPORT_FONT_DIR", "/System/Library/Fonts/Supplemental")),
     ("Arial.ttf", "Arial Bold.ttf", "Arial Italic.ttf")),
    (Path("/usr/share/fonts/truetype/dejavu"),
     ("DejaVuSans.ttf", "DejaVuSans-Bold.ttf", "DejaVuSans-Oblique.ttf")),
]
FONT_DIR, font_files = next(((directory, names) for directory, names in font_choices
                             if all((directory / name).exists() for name in names)), (None, None))
if FONT_DIR is None:
    raise RuntimeError("Set DUTCH_REPORT_FONT_DIR to a directory with Arial.ttf, Arial Bold.ttf and Arial Italic.ttf")
for name, filename in zip(("Body", "BodyBold", "BodyItalic"), font_files):
    pdfmetrics.registerFont(TTFont(name, str(FONT_DIR / filename)))
pdfmetrics.registerFontFamily("Body", normal="Body", bold="BodyBold", italic="BodyItalic")
mono_file = next((FONT_DIR / name for name in ("Andale Mono.ttf", "Courier New.ttf", "DejaVuSansMono.ttf")
                  if (FONT_DIR / name).exists()), None)
if mono_file is not None:
    pdfmetrics.registerFont(TTFont("Mono", str(mono_file)))
MONO = "Mono" if mono_file is not None else "Courier"

styles = {
    "body": ParagraphStyle("body", fontName="Body", fontSize=10.8, leading=15.4,
                           textColor=INK, spaceAfter=7),
    "small": ParagraphStyle("small", fontName="Body", fontSize=9.4, leading=13.0,
                            textColor=MUTED, spaceAfter=5),
    "cell": ParagraphStyle("cell", fontName="Body", fontSize=10.0, leading=14.0,
                           textColor=INK, spaceAfter=0),
    "cellsmall": ParagraphStyle("cellsmall", fontName="Body", fontSize=9.3, leading=13.0,
                                textColor=INK, spaceAfter=0),
    "th": ParagraphStyle("th", fontName="BodyBold", fontSize=9.2, leading=12.4,
                         textColor=colors.white),
    "h1": ParagraphStyle("h1", fontName="BodyBold", fontSize=23, leading=27,
                         textColor=INK, spaceAfter=13),
    "h2": ParagraphStyle("h2", fontName="BodyBold", fontSize=12.6, leading=16.5,
                         textColor=TEAL, spaceBefore=8, spaceAfter=5, keepWithNext=True),
    "lead": ParagraphStyle("lead", fontName="Body", fontSize=12, leading=17,
                           textColor=MUTED, spaceAfter=14),
    "code": ParagraphStyle("code", fontName=MONO, fontSize=9.1, leading=12.6,
                           textColor=INK, leftIndent=9, rightIndent=9,
                           backColor=PALE, borderPadding=8, spaceBefore=4, spaceAfter=10),
    "cover": ParagraphStyle("cover", fontName="BodyBold", fontSize=34, leading=38,
                            textColor=INK, spaceAfter=14),
}


def p(text, kind="body"):
    return Paragraph(text, styles[kind])


def h(text):
    return p(text, "h2")


def code(text):
    return Preformatted(text.strip("\n"), styles["code"])


def table(headers, rows, widths, small=False):
    rows = [[p(str(cell), "cellsmall" if small else "cell") for cell in row] for row in rows]
    data = [[p(x, "th") for x in headers], *rows]
    t = Table(data, colWidths=[W * x for x in widths], hAlign="LEFT")
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), INK),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, PALE]),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("LEFTPADDING", (0, 0), (-1, -1), 8),
        ("RIGHTPADDING", (0, 0), (-1, -1), 8),
        ("TOPPADDING", (0, 0), (-1, -1), 7),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
        ("LINEBELOW", (0, -1), (-1, -1), .5, LINE),
    ]))
    t.spaceAfter = 9
    return t


def callout(title, body, caution=False):
    accent = AMBER if caution else TEAL
    t = Table([[p(f'<b>{title}</b><br/>{body}')]], colWidths=[W])
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, -1), colors.HexColor("#FFF5E7") if caution else colors.HexColor("#EAF6F3")),
        ("LINEBEFORE", (0, 0), (0, 0), 3, accent),
        ("LEFTPADDING", (0, 0), (-1, -1), 12),
        ("RIGHTPADDING", (0, 0), (-1, -1), 12),
        ("TOPPADDING", (0, 0), (-1, -1), 10),
        ("BOTTOMPADDING", (0, 0), (-1, -1), 9),
    ]))
    t.spaceAfter = 10
    return t


class Architecture(Flowable):
    def __init__(self):
        super().__init__()
        self.width, self.height = W, 184

    def draw(self):
        c = self.canv

        def box(x, y, w, ht, title, detail, fill=PALE):
            c.setFillColor(fill)
            c.setStrokeColor(LINE)
            c.roundRect(x, y, w, ht, 6, fill=1, stroke=1)
            c.setFillColor(INK)
            c.setFont("BodyBold", 9.3)
            c.drawCentredString(x + w / 2, y + ht - 17, title)
            c.setFont("Body", 8.3)
            for i, line in enumerate(detail):
                c.drawCentredString(x + w / 2, y + ht - 31 - i * 11, line)

        def arrow(x1, y1, x2, y2, color, dashed=False):
            import math
            c.setStrokeColor(color)
            c.setFillColor(color)
            c.setLineWidth(1.3)
            c.setDash(4, 3) if dashed else c.setDash()
            c.line(x1, y1, x2, y2)
            c.setDash()
            a = math.atan2(y2 - y1, x2 - x1)
            q = c.beginPath()
            q.moveTo(x2, y2)
            q.lineTo(x2 - 6 * math.cos(a - .45), y2 - 6 * math.sin(a - .45))
            q.lineTo(x2 - 6 * math.cos(a + .45), y2 - 6 * math.sin(a + .45))
            q.close()
            c.drawPath(q, fill=1, stroke=0)
            a += math.pi
            q = c.beginPath()
            q.moveTo(x1, y1)
            q.lineTo(x1 - 6 * math.cos(a - .45), y1 - 6 * math.sin(a - .45))
            q.lineTo(x1 - 6 * math.cos(a + .45), y1 - 6 * math.sin(a + .45))
            q.close()
            c.drawPath(q, fill=1, stroke=0)

        box(171, 130, 163, 48, "Signaling service", ["rooms + connection setup"])
        box(0, 64, 124, 45, "Human client A", ["transport ID > 1"])
        box(0, 3, 124, 45, "Human client B", ["transport ID > 1"])
        box(357, 33, W - 357, 72, "Game server", ["Godot peer 1", "rules + match state", "no playable seat"], colors.HexColor("#EAF6F3"))
        arrow(124, 102, 171, 146, MUTED, True)
        arrow(124, 44, 197, 130, MUTED, True)
        arrow(391, 105, 334, 146, MUTED, True)
        arrow(124, 81, 357, 81, TEAL)
        arrow(124, 23, 357, 43, TEAL)
        c.setFillColor(TEAL)
        c.setFont("BodyBold", 8.5)
        c.drawCentredString(242, 56, "WebRTC: requests + updates")
        c.setFillColor(MUTED)
        c.setFont("Body", 8)
        c.drawCentredString(252, 5, "Dashed: connection setup   Solid: gameplay traffic")


# These flags describe verified product behavior, never a deployment plan.
# Set them only after the integration lead supplies the corresponding evidence.
PERMANENT_INSTALL_VERIFIED = True
REBOOT_VERIFIED = True
SERVICE_RESTART_VERIFIED = True
POST_REBOOT_CLIENTS_VERIFIED = True
PAGES = []


def page(title, *items):
    PAGES.append((title, [p(title, "h1"), *items]))


def result(flag):
    return "Verified" if flag else "Pending verification"


finished = all((PERMANENT_INSTALL_VERIFIED, REBOOT_VERIFIED,
                SERVICE_RESTART_VERIFIED, POST_REBOOT_CLIENTS_VERIFIED))
status_title = "Installed and verified" if finished else "Draft: permanent setup checks pending"
status_body = (
    "The game service runs on the installed NixOS 26.11 system. Disk boot, automatic startup, controlled recovery, and original-client checks with two and four people passed. This guide explains the finished service and how to maintain it."
    if finished else
    "Permanent installation, disk boot, automatic startup and controlled service recovery passed. Original-client checks on the installed system are still being verified. This sanitized draft is held for those final results."
)

PAGES.append(("A quick return to Dutch", [
    p("DUTCH / MAINTAINER GUIDE", "small"), Spacer(1, 13),
    p("The authoritative<br/>game server", "cover"),
    p("What runs, why it is configured this way, and how to look after it.", "lead"),
    callout(status_title, status_body, caution=not finished),
    h("The project in one minute"),
    p("Dutch is a Godot card game for two to four people. Each person starts with four face-down cards and can peek at two. The usual goal is the lowest score. Queen, Jack, Jump-In and Dutch add special actions to the turn."),
    p("The dedicated server now owns the game state and decides whether each request is allowed. It runs without a window and takes no player seat. People still join through the game's existing room-code screen."),
    table(["Read first", "Where"], [
        ["Plain meanings of the technical words", "Pages 2-3"],
        ["How the game and server fit together", "Pages 4-5"],
        ["The choices and their exact Nix settings", "Pages 6-11"],
        ["Verified behavior, operations and limits", "Pages 12-14"],
    ], [.67, .33]),
    p(f"{DATE} | NixOS 26.11 | Godot 4.6.1 | Linux x86_64", "small"),
    p("The companion Markdown file gives another agent the same facts in a compact form. Host addresses, accounts, credentials and installation records are deliberately kept outside both public documents.", "small"),
]))

page("01 / Words used by the game",
    p("You do not need to know these terms before reading the guide. They describe two different jobs: connecting people, then running the game."),
    table(["Word", "Plain meaning here"], [
        ["Authority / authoritative", "The process that owns the real match state. It accepts or rejects a player's request and sends the result to everyone."],
        ["Client", "A person's copy of the game. It displays the table and asks the authority to perform actions."],
        ["Peer / peer ID", "A connected Godot process and its transport number. Peer 1 is the authority. A transport number is different from a player seat."],
        ["Lobby", "The waiting room before the cards are dealt. It contains registered people, not a running match."],
        ["Invalid lobby request", "A gameplay command sent while the match has not started. Tests send these on purpose. Earlier notes called this a 'lobby attack'; it does not mean the service was compromised."],
        ["WebSocket / WSS", "A lasting connection to the signaling service. WSS is the encrypted form. It carries room and connection-setup messages."],
        ["Signaling", "The introduction step: create or join a room and exchange the information needed for a direct game connection. It does not execute game rules."],
        ["WebRTC", "The connection used for game traffic between the players and the dedicated Godot authority."],
        ["RPC", "Remote procedure call: a request to run a named Godot method in another process. For example, a client asks peer 1 to draw a card."],
        ["Snapshot", "An authoritative update containing the current game state. Clients use it to update their displays."],
        ["FSM", "Finite state machine: a fixed set of phases and allowed transitions. It prevents drawing or finishing an action in the wrong phase."],
    ], [.24, .76], small=True),
    p("The signaling service and the game authority are different programs. Moving the signaling script to a machine would not make that machine the rules authority.", "small"),
    p("<b>SDP</b> describes a connection. <b>ICE</b> tries possible network paths. <b>STUN</b> helps discover a peer's public address. <b>TURN</b> relays traffic when a direct path fails; this build has no TURN fallback.", "small"),
)

page("02 / Words used by NixOS",
    table(["Word", "Plain meaning here"], [
        ["Nix package", "The ready-to-run Godot program, server scripts, native extension and imported resources."],
        ["NixOS module", "A configuration file that declares which service should exist and how it should run."],
        ["Evaluate", "Calculate the configuration and check its assertions. This does not start the service."],
        ["Isolated module evaluation", "Check service and host-policy modules with dummy host settings instead of the real machine's configuration. It does not install an OS, start the service or boot a machine."],
        ["Build", "Fetch inputs and create the package or system configuration. A build does not make that configuration live."],
        ["Activate / switch", "Make a built NixOS system configuration live. Services and firewall rules can change at this step."],
        ["Derivation", "Nix's recipe for building one output. A package recipe states its inputs and build steps."],
        ["Nix store", "The read-only place where built outputs live. Change the source and rebuild; do not edit the installed output."],
        ["systemd", "The service manager. It starts the game service, records its logs and restarts it after an exit."],
        ["StateDirectory", "A systemd setting that provides writable files for the service. It does not save a running card match."],
        ["DynamicUser", "A systemd-managed service identity. The game runs without administrator privileges."],
        ["Generation / rollback", "A saved NixOS configuration, and the ability to select an earlier one. A rollback still restarts the match process."],
        ["system.stateVersion", "The installed system's compatibility-default baseline. It is not a package pin or the current OS version; do not raise it automatically during an upgrade."],
    ], [.25, .75], small=True),
    h("The three steps are separate"),
    code("evaluate -> build -> activate\ncheck settings   create output   use it on the machine"),
    p("In the Nix files, <b>cfg</b> means config.services.dutch-server. <b>pkgs</b> supplies packages; <b>lib</b> supplies helpers and option types. <b>imports</b> combines modules. <b>callPackage</b> supplies a recipe's named dependencies. <b>mkIf cfg.enable</b> adds the service only when it is enabled.", "small"),
    p("<b>Garbage collection (GC)</b> removes unused Nix outputs. A <b>GC root</b> is a reference that protects an output from that cleanup; it is unrelated to the administrator account called root. Cleanup can remove eligible older generations, so review the rollback history you need to keep.", "small"),
)

page("03 / How people reach the authority",
    Architecture(),
    h("First, connect the peers"),
    p("Both the clients and the authority contact the existing Render signaling service. A room code tells the service which peers to introduce. They exchange connection descriptions and network candidates. These are often called SDP and ICE."),
    h("Then, play through Godot"),
    p("After connection setup, gameplay uses WebRTC and Godot RPCs. The client sends an action request to peer 1. GameManager checks the sender and the current phase, changes the authoritative state, and broadcasts a snapshot."),
    table(["Responsibility", "Owner"], [
        ["Rooms and connection introductions", "The Node signaling service"],
        ["Transport, registration and lobby data", "NetworkManager"],
        ["Cards, actions, turn phases and scores", "GameManager"],
        ["Unattended startup, dealing and room lifecycle", "The dedicated-server scene"],
    ], [.67, .33]),
    p("Every human chooses Join and enters the current room code. The dedicated process occupies no seat. With the default settings, two registered people trigger a five-second countdown; up to four can join before play starts.", "small"),
    callout("Keep old clients on the same signaling service", "Existing exports contain the Render endpoint. Changing only the server's signalingUrl cannot redirect those clients. In this guide, SIGNALING_ENDPOINT means the endpoint agreed by both sides."),
)

page("04 / What changed in the project",
    table(["File", "Its job in this setup"], [
        ["game_manager.gd", "Keeps the match FSM. Rejects requests before a mapped match exists, unknown senders, malformed arguments and hammers a person does not own."],
        ["network_manager.gd", "Separates the authority from human seats, derives identity from the real sender, distributes the roster and counts valid rematch votes."],
        ["server/dedicated_server.gd + .tscn", "Creates the room, waits for people, starts and deals without the 3D board, and exits when a fresh room is needed."],
        ["server/project.godot", "Starts only the three required autoloads and the dedicated scene."],
        ["nix/godot.nix + package.nix", "Package the exact engine and a small ready-to-run server project."],
        ["nix/module.nix + example-vps.nix", "Define and enable the NixOS service. The example is an application module, not a disk installer."],
        ["nix/host-policy.nix", "Declares access, journal, memory, build and cleanup limits for the small game VM. Private hardware and access details stay separate."],
        ["server/tests/smoke_client.*", "Drive real clients through registration, invalid requests and normal turns."],
    ], [.42, .58], small=True),
    h("Two state machines have different jobs"),
    code("Room: CONNECTING -> WAITING -> COUNTDOWN -> MATCH -> STOPPING\nMatch: deal -> initial peek -> draw -> resolve -> end/interrupt"),
    p("The room FSM starts a match only after people register. The match FSM still owns the legal card actions. Dealing now happens in the dedicated scene because the original 3D board supplied that step. Four face-down cards go to each human; only real humans acknowledge their initial peeks."),
    p("Normal client startup, the board and lobby UI, card values, deck logic and ability effects are reused. The shared networking changes also affect newly rebuilt player-hosted games, so that path remains a release regression check.", "small"),
)

page("05 / Choice: preserve the client contract",
    h("Use the same engine and RPC interface"),
    p("Old clients already speak the current Godot protocol. Keeping it avoids a transport rewrite and lets them join the dedicated authority through their existing screens."),
    table(["Setting or code", "Reason and effect"], [
        ["nix/godot.nix: version = \"4.6.1\"", "Packages the official engine used for the existing build era. The fetchurl hash checks the exact archive."],
        ["autoPatchelfHook; stdenv.cc.cc.lib", "Adapt the downloaded Linux binary and its runtime library references for NixOS."],
        ["dutchGodot ? callPackage ./godot.nix { }", "Selects this pinned engine explicitly. The distinct argument name avoids accidentally receiving the host's default godot package."],
        ["Unchanged autoload paths and nine RPC declarations", "Keeps the methods that old peers can call, their annotations and their version-1 snapshot shape."],
        ["Monotonic dedicated snapshot sequence", "Old clients retain their last applied sequence across rematches. Continuing the sequence prevents them from ignoring a new round's updates."],
    ], [.45, .55], small=True),
    h("Package only what the authority needs"),
    p("package.nix uses <b>lib.fileset.toSource</b> to include the shared rules, required audio preloads, dedicated scene, native WebRTC extension and its licenses. It leaves out the 3D art and client UI. The service runs with <b>--headless --audio-driver Dummy</b>."),
    p("The recipe patches the native extension before import, supplies <b>FONTCONFIG_FILE</b> and the fontconfig library, then runs the editor import twice. The final pass must contain no SCRIPT ERROR or ERROR. The resulting read-only package already contains its imported resources and class cache."),
    callout("Rebuild when code changes", "ExecStart uses lib.getExe cfg.package. The launcher points to the built project, so a source edit alone does not update the running service."),
)

page("06 / Choice: make startup predictable",
    p("The application module exposes a short set of options. This is the default enabled example; the full host configuration still owns its hardware, storage, network and administrative access."),
    code('services.dutch-server = {\n  enable = true;\n  minPlayers = 2;\n  startDelay = 5;\n  openFirewall = true;\n};'),
    table(["Actual option", "What it controls"], [
        ["enable", "Adds the service through mkIf. wantedBy = [ \"multi-user.target\" ] makes it part of normal boot startup."],
        ["package", "Selects the ready-to-run output used by ExecStart. It defaults to package.nix."],
        ["minPlayers = 2", "Allows 2..4. Becomes DUTCH_MIN_PLAYERS. Counts registered humans and sets the minimum for a rematch."],
        ["startDelay = 5", "Allows 0..300 seconds. Becomes DUTCH_START_DELAY. Gives more people a short window to join."],
        ["signalingUrl", "Becomes DUTCH_SIGNALING_URL. Defaults to the current Render service needed by old exports."],
        ["openFirewall = true", "Adds this module's compatible UDP rule. It is not a game environment variable."],
    ], [.31, .69]),
    h("What the process does by itself"),
    p("It creates one room and prints <b>DUTCH_ROOM_CODE</b>. It waits for the configured minimum, starts the match, deals the cards and sends regular updates. A rematch reinitializes the game. If the last person leaves, or a completed game has too few people for a rematch, the process exits so systemd can create a fresh room."),
    p("The bootstrap supports at most four humans and has no bot-fill option in this deployment. Defaults remain three beers, ordinary card visibility and abilities enabled. No human-turn or initial-peek inactivity deadline was added.", "small"),
)

page("07 / Choice: run without administrator rights",
    p("The game needs ordinary network sockets and writable settings files. It does not need a privileged login or permission to change the machine."),
    table(["systemd setting", "Reason and effect"], [
        ["DynamicUser = true; User = \"dutch-server\"", "systemd manages the service identity. The game process does not run as an administrator."],
        ["StateDirectory = \"dutch-server\"", "Provides the service's writable files. WorkingDirectory points to that managed location."],
        ["HOME and XDG_* point to the state directory", "Keeps Godot settings, logs and caches outside the read-only package."],
        ["ProtectSystem = \"strict\"; ProtectHome = true", "Makes the system view read-only and hides ordinary home directories. Managed state remains writable."],
        ["PrivateTmp = true; UMask = \"0077\"", "Gives the process its own temporary area and restricts access to new files."],
        ["NoNewPrivileges = true; CapabilityBoundingSet = \"\"", "Prevents gaining privileges and grants no Linux capabilities."],
        ["ProtectKernelTunables; ProtectKernelModules; ProtectControlGroups", "Prevents changes to these host controls."],
        ["RestrictNamespaces; LockPersonality", "Restricts additional process features that the game does not need."],
        ["RestrictAddressFamilies includes AF_INET, AF_INET6, AF_UNIX, AF_NETLINK", "Allows network/local sockets and the interface discovery needed by ICE. AF_NETLINK is intentional."],
    ], [.49, .51], small=True),
    callout("Persistent files do not mean a persistent match", "StateDirectory survives normal service restarts on an installed system. The cards and turns live in memory. Restarting, stopping or rolling back ends the current match and produces a new room when the service starts again."),
    p("The stable logical state location is /var/lib/dutch-server. systemd may manage dynamic-user backing storage internally. Do not copy a transient numeric UID into configuration, and do not make the Nix store writable.", "small"),
)

page("08 / Host policy: access and resource limits",
    p("The public host-policy.nix adds sensible limits for a small dedicated VM. It imports the application module. Hardware, disk identifiers, boot details, host identity and authorized keys remain in the private host configuration."),
    table(["Actual setting", "Reason and effect"], [
        ["services.openssh.enable = true; openFirewall = true", "Provides SSH access and its host firewall allowance. The game's separate UDP policy remains in module.nix."],
        ["PermitRootLogin = \"no\"; PasswordAuthentication = false; KbdInteractiveAuthentication = false", "Allows authorized-key login through an administrative account; disables direct root and password/interactive authentication."],
        ["MaxAuthTries = 3; LoginGraceTime = 30", "Limits authentication attempts per connection and the time allowed to authenticate."],
        ["networking.firewall.enable = true", "Enables the host firewall. This is separate from any provider firewall."],
        ["nix.settings.allowed-users = [ \"root\" \"@wheel\" ]", "Restricts Nix-daemon use to the administrator role and the standard wheel administrative group."],
        ["nix.settings.max-jobs = 1; cores = 1", "Runs one local build at a time and requests one core per build. It limits build pressure, not the game's network capacity."],
        ["MemoryHigh = \"256M\"; MemoryMax = \"768M\"", "Starts memory pressure/reclaim above the soft level and sets a hard service ceiling. Hitting the hard limit can kill the game; systemd can then restart it."],
        ["TasksMax = 256", "Limits the service's processes and threads."],
        ["zramSwap.enable = true; memoryPercent = 50; algorithm = \"zstd\"", "Provides compressed swap in RAM, sized to half of physical RAM. It helps absorb memory pressure; it is not extra physical memory or saved game state."],
        ["environment.systemPackages: gitMinimal, curl, ripgrep, htop", "Supplies small source, network, search and process-inspection tools. Installing Git does not make the deployed source copy a Git checkout."],
    ], [.49, .51], small=True),
    p("The memory and task caps are under systemd.services.dutch-server.serviceConfig and apply only while that service is enabled. The one-job/one-core settings belong to Nix builds. They are different controls with different purposes.", "small"),
    p("Brief two- and four-client runs peaked at about 47.2 and 47.5 MiB for the service. An initial cold startup was recorded as 172.4M by systemd, below MemoryHigh=256M. These are functional smoke-test observations, not a load test or a capacity guarantee.", "small"),
)

page("09 / Host policy: bounded logs and upkeep",
    h("One controlled place for diagnostic messages"),
    p("Dedicated debug_log messages print to standard output, which systemd records in the journal. server/project.godot disables both ordinary and PC-specific Godot file logging and sets run/flush_stdout_on_print=true. A small match header is still written with WRITE at initialization, so it is replaced rather than appended indefinitely."),
    table(["services.journald.settings.Journal", "Effect"], [
        ["Storage = \"persistent\"; SystemMaxUse = \"200M\"", "Keeps journal files across boots and sets their on-disk retention budget."],
        ["RuntimeMaxUse = \"50M\"; SystemKeepFree = \"1G\"", "Sets a volatile journal budget and asks journald to leave disk space free. Other files can still use the disk."],
        ["MaxRetentionSec = \"14d\"", "Expires old journal data. A size cap can remove entries sooner; fourteen days is not a guaranteed minimum history."],
    ], [.49, .51], small=True),
    p("Journald applies these budgets as files rotate; they are not exact filesystem quotas.", "small"),
    h("Keep routine maintenance small and explicit"),
    table(["Actual setting", "Reason and effect"], [
        ["nix.gc.automatic = true; dates = \"weekly\"; options = \"--delete-older-than 14d\"", "Cleans eligible older generations and unused outputs weekly. The running generation is protected. Review needed rollback history; this does not guarantee a fourteen-day rollback window."],
        ["nix.settings.auto-optimise-store = true", "Shares identical store files to reduce disk use. It is separate from garbage collection."],
        ["boot.tmp.cleanOnBoot = true", "Cleans temporary files on boot; the managed application state directory is separate."],
        ["services.fstrim.enable = true", "Enables periodic unused-block reclamation for supported storage."],
        ["time.timeZone = \"UTC\"", "Uses one consistent time zone for host logs."],
    ], [.49, .51], small=True),
    p("The QEMU guest-agent enablement was removed because no Dutch feature required it and no provider workflow using it had been verified. This follow-up changes the repository only; it was not deployed from this side conversation. Recorded installed-system checks predate this policy-only correction.", "small"),
    p("The installed system uses NixOS 26.11 and system.stateVersion=26.11. That stateVersion controls compatibility defaults; it does not pin packages and should not be raised automatically on upgrades. No automatic OS switch is scheduled. Review, build and activate OS updates in a maintenance window because activation can interrupt a match.", "small"),
)

page("10 / Choice: compatible networking and recovery",
    h("Network policy follows the bundled extension"),
    code('networking.firewall.allowedUDPPortRanges =\n  lib.mkIf cfg.openFirewall [ { from = 1024; to = 65535; } ];'),
    p("The shipped native WebRTC extension opens dynamic UDP sockets. It does not expose the newer bounded-port options. This module therefore declares the full unprivileged UDP range. That is a compatibility choice, not proof that every network needs every port."),
    p("openFirewall=false suppresses this module's allowance. It does not change the extension's sockets or remove other firewall rules. A provider firewall or NAT is a separate layer. The service also needs outbound DNS, WSS and STUN. No inbound TCP game listener or TURN relay is added."),
    h("Restart a failed or finished process"),
    table(["Actual setting", "Reason and effect"], [
        ["wants / after = [ \"network-online.target\" ]", "Orders startup after network setup. It does not prove that the signaling service is reachable."],
        ["Restart = \"always\"; RestartSec = 15", "After any process exit, wait fifteen seconds and try again. A clean all-players-left exit also gets a fresh room."],
        ["startLimitIntervalSec = 0", "Does not stop retrying after repeated failures. Read the journal if the service keeps failing."],
        ["TimeoutStopSec = 15", "Bounds the time systemd waits for the process to stop."],
        ["15-second WebSocket heartbeat; 120-second room deadline", "Keeps signaling active and exits when room setup fails. These are application timers, separate from systemd's restart delay."],
    ], [.45, .55], small=True),
    p("A manual systemctl stop remains stopped until a later start, boot or activation. The service manager's retry policy does not undo that operator action. Room codes change when a fresh process hosts a new room.", "small"),
)

page("11 / What the checks established",
    p("Post-boot checks used two and four real Godot 4.6.1 clients with six original core files copied byte-for-byte from baseline 890f83b. A separate scene drove inputs and closed connections before exit. They reached the installed Linux authority through the unchanged signaling endpoint, real WebRTC and Godot RPCs."),
    table(["Check", "Observed result"], [
        ["Engine, extension and imports", "The Linux package built; its checked final import passed. The isolated module evaluation reported no failed assertions."],
        ["Two and four human seats", "Peer 1 occupied no seat. Each person received four face-down cards, leaving 44 or 36 in the deck."],
        ["Before-match requests", "Clients sent draw, buy, Jump-In and unowned-refuel commands in the lobby. They were rejected without preventing match startup."],
        ["Invalid opening actions", "After an out-of-turn draw and absent-hammer request, a newer snapshot retained the same actor, draw phase and deck count, no pending card, three beers, zero money and empty cabinets."],
        ["Normal play and data integrity", "Every client completed a turn and exited successfully. Each run covered a full cycle plus the next start. Hands, deck, discard and pending card still totaled 52."],
    ], [.33, .67], small=True),
    h("Permanent service verification"),
    table(["Required final check", "Status"], [
        ["Installed persistent NixOS system", result(PERMANENT_INSTALL_VERIFIED)],
        ["Booted again from the installed system", result(REBOOT_VERIFIED)],
        ["Automatic service recovery creates a new room", result(SERVICE_RESTART_VERIFIED)],
        ["Original clients play after reboot: two and four", result(POST_REBOOT_CLIENTS_VERIFIED)],
    ], [.69, .31], small=True),
    p("The baseline run also reached Jack's swap-completion path. This is protocol and logic evidence, not a visual test of the published game binaries. The separate opt-in Linux QA pipeline was not run.", "small"),
    p("One Mac test client exited 139 while quitting after its final gameplay PASS; the cause was not established. The driver now closes outside the RPC callback and waits one second before quitting. Repeated two- and four-client runs all exited successfully. This does not prove published client shutdown was repaired. WebRTC and ObjectDB/resource cleanup messages remain known observations.", "small"),
)

page("12 / Normal maintenance",
    h("Check whether the service is ready"),
    code('systemctl status dutch-server\njournalctl -u dutch-server -f'),
    p("Look for a current DUTCH_ROOM_CODE and normal registration/start messages. Share the current code through the operator's usual channel. People use Join in their game. A room code from a past log is not a permanent address."),
    h("Build and review an update before switching"),
    code("""nix-build ./nix -A server
nix-instantiate --eval --strict --json \\
  --expr 'import ./nix/check.nix {}'
sudo nixos-rebuild build
sudo nixos-rebuild switch"""),
    p("The package build checks the application. check.nix checks the application module in isolation; its dummy host settings are not an installation recipe. The host build uses the installed machine's complete configuration. switch activates that configuration and may interrupt a match."),
    p("The deployed application source is a minimal persistent copy, not a full Git checkout. Do not assume git pull or baseline staging works there. Supply a new reviewed source copy, or replace it with a complete reviewed checkout, before rebuilding. Baseline staging with --revision requires a developer checkout with Git history."),
    p("Keep the real hardware, storage, network and access settings in the private host configuration. Preserve a reviewed dependency revision and a known-good NixOS generation. The original 890f83b revision is the compatibility baseline, not a commit containing these new changes.", "small"),
    h("Update OS sources or roll back deliberately"),
    code('sudo nix-channel --update nixos'),
    p("Fetches sources from the configured NixOS 26.11 channel. Then build and switch as above in a maintenance window. Keep system.stateVersion unchanged.", "small"),
    code('sudo nixos-rebuild switch --rollback'),
    p("Activates the previous retained generation. A deleted generation is unavailable. Both a normal switch and a rollback can end the match.", "small"),
    h("Stop, start or restart intentionally"),
    code('sudo systemctl stop dutch-server\nsudo systemctl start dutch-server\nsudo systemctl restart dutch-server'),
    p("Use a maintenance window when people are playing. A restart loses the match. For a persistent disable, change the existing enable definition to false; do not add conflicting true/false definitions in different modules. Do not edit generated units or files in the Nix store."),
    p("Administrative connection details belong in the operator's private records. GAME_SERVER is a placeholder for an authorized target, not a real host name published by this guide.", "small"),
)

PUBLIC_FILES = [
    "game_manager.gd", "network_manager.gd", "server/dedicated_server.gd",
    "server/dedicated_server.tscn", "server/project.godot",
    "server/tests/smoke_client.gd", "server/tests/smoke_client.tscn",
    "nix/godot.nix", "nix/package.nix", "nix/module.nix", "nix/default.nix",
    "nix/check.nix", "nix/example-vps.nix", "nix/host-policy.nix", "nix/stage-source.py",
]
hashes = {name: hashlib.sha256((ROOT / name).read_bytes()).hexdigest() for name in PUBLIC_FILES}
identity = hashlib.sha256("".join(f"{name}\t{hashes[name]}\n" for name in sorted(hashes)).encode()).hexdigest()
manifest = {
    "report_date": "2026-12-05", "repository": "DinVin24/dutch",
    "baseline": BASELINE,
    "source_scope": "Only the explicit public application and host-policy file list; no private host configuration or operations records",
    "combined_identity_rule": "sha256 of sorted path + TAB + full SHA256 + LF records",
    "combined_sha256": identity, "files": hashes,
    "engine": "4.6.1", "server_platform": "x86_64-linux",
    "nixos_release": "26.11.937.dd3cfcafd316",
    "state_version": "26.11",
    "implementation_state": "Source identified by this manifest independently of Git commit status; baseline is a compatibility reference only",
    "permanent_install_verified": PERMANENT_INSTALL_VERIFIED,
    "reboot_verified": REBOOT_VERIFIED,
    "service_restart_verified": SERVICE_RESTART_VERIFIED,
    "post_reboot_clients_verified": POST_REBOOT_CLIENTS_VERIFIED,
    "verified_post_reboot_client_counts": [2, 4] if POST_REBOOT_CLIENTS_VERIFIED else [],
}

page("13 / Limits and a short return checklist",
    table(["Limit", "What it means for a maintainer"], [
        ["Hidden cards are transmitted", "Snapshots contain all card identities and deck order. The server owns decisions, but modified clients can inspect information that the UI hides."],
        ["Reconnect uses a display name", "A name is not a secret credential. Strong reconnect ownership needs a coordinated protocol/client update."],
        ["Old second-round results UI", "New source resets the results flag. Old exports need rebuilding to show that second results overlay. Monotonic snapshots preserve the update sequence, not old UI code."],
        ["One room per process", "There is no stable room registry, saved match database or multi-room scheduler. Render and public STUN remain dependencies; no TURN fallback is configured."],
    ], [.32, .68], small=True),
    h("When you return to this work"),
    p("Read README rules, AGENTS.md, the active implementation plan, nix/README.md and the validation record. Review source changes, run checks justified by those changes, then use the repository's normal commit and integration workflow. Do not close issues or infer permission for unrelated host work from this guide."),
    p("Release checks still include the actual board UI, a three-human protocol run, exactly two visual peeks, full Queen/Jack and matching/mismatching Jump-In scenarios, Dutch scoring, disconnect-grace boundaries, rematch voting and newly rebuilt player-hosted games. The experimental QA script still requires its separate explicit opt-in.", "small"),
    h("Public source identity"),
    p("The PDF attachment source-manifest.json contains SHA-256 values for the public implementation and host-policy files only. Baseline 890f83b is a compatibility reference. The manifest identifies this implementation independently of Git commit status and carries no private host configuration, address, account, room history or installation record.", "small"),
    code(identity),
    p('<link href="https://docs.godotengine.org/en/4.6/tutorials/networking/webrtc.html" color="#007F7B">Godot 4.6 WebRTC documentation</link> | '
      '<link href="https://docs.godotengine.org/en/4.6/tutorials/export/exporting_for_dedicated_servers.html" color="#007F7B">Godot dedicated-server documentation</link> | '
      '<link href="https://github.com/godotengine/godot/releases/tag/4.6.1-stable" color="#007F7B">Official Godot 4.6.1 release</link>', "small"),
)


def draw_page(canvas, doc):
    canvas.saveState()
    canvas.setStrokeColor(TEAL)
    canvas.setLineWidth(2)
    canvas.line(44, A4[1] - 34, A4[0] - 44, A4[1] - 34)
    canvas.setFont("BodyBold", 8)
    canvas.setFillColor(INK)
    canvas.drawString(44, A4[1] - 25, "DUTCH / AUTHORITATIVE SERVER")
    canvas.setFont("Body", 8)
    canvas.setFillColor(MUTED)
    canvas.drawRightString(A4[0] - 44, A4[1] - 25, "MAINTAINER GUIDE")
    canvas.setStrokeColor(LINE)
    canvas.setLineWidth(.5)
    canvas.line(44, 43, A4[0] - 44, 43)
    canvas.setFont("Body", 7.8)
    canvas.drawString(44, 29, "5 DEC 2026  /  " + ("VERIFIED SERVICE" if finished else "SANITIZED DRAFT"))
    canvas.drawRightString(A4[0] - 44, 29, f"{doc.page:02d} / {len(PAGES):02d}")
    canvas.restoreState()


doc = BaseDocTemplate(
    io.BytesIO(), pagesize=A4, leftMargin=44, rightMargin=44,
    topMargin=53, bottomMargin=55,
    title="Dutch authoritative server - maintainer guide",
    author="Dutch engineering handoff",
    subject="Plain-language configuration guide and verified service behavior",
)
buffer = doc.filename
doc.addPageTemplates(PageTemplate(id="report", frames=[
    Frame(44, 54, W, A4[1] - 108, leftPadding=0, rightPadding=0,
          topPadding=0, bottomPadding=0)
], onPage=draw_page))
story = []
for i, (title, items) in enumerate(PAGES):
    story.append(KeepInFrame(W, A4[1] - 108, items, mode="error", hAlign="LEFT", vAlign="TOP"))
    if i < len(PAGES) - 1:
        story.append(PageBreak())
try:
    doc.build(story)
except Exception as exc:
    raise RuntimeError(f"Report layout failed on page {doc.page} ({PAGES[doc.page - 1][0]}): {exc}") from exc

buffer.seek(0)
reader = PdfReader(buffer)
assert len(reader.pages) == len(PAGES)
writer = PdfWriter()
writer.clone_document_from_reader(reader)
manifest_bytes = json.dumps(manifest, indent=2).encode()
writer.add_attachment("source-manifest.json", manifest_bytes)
md_source = ROOT / "reports/dutch-authoritative-server-agent-handoff.md"
md_output = ROOT / "output/markdown/dutch-authoritative-server-agent-handoff.md"
md_text = md_source.read_text()
public_text = "\n".join(page.extract_text() or "" for page in reader.pages)
for forbidden in ("/Users/", "/tmp/codex", "workspace_at_authoring", "tested_store_output"):
    if any(forbidden in value for value in (public_text, md_text, manifest_bytes.decode())):
        raise RuntimeError("Private environment detail found in public report output")
if any(re.search(r"\b(?:\d{1,3}\.){3}\d{1,3}\b", value) for value in (public_text, md_text, manifest_bytes.decode())):
    raise RuntimeError("Network address found in public report output")
with PDF.open("wb") as stream:
    writer.write(stream)
PDF.with_name("source-manifest.json").write_bytes(manifest_bytes)
md_output.parent.mkdir(parents=True, exist_ok=True)
shutil.copyfile(md_source, md_output)
text_pages = [
    f"--- PAGE {i} ---\n{pdf_page.extract_text() or ''}".rstrip()
    for i, pdf_page in enumerate(PdfReader(PDF).pages, 1)
]
PDF.with_suffix(".txt").write_text("\n\n".join(text_pages) + "\n")
print(json.dumps({"pdf": str(PDF), "markdown": str(md_output), "pages": len(PAGES),
                  "bytes": PDF.stat().st_size, "verified_installation": finished,
                  "combined_source_sha256": identity}, indent=2))
