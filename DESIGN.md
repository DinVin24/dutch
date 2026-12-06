# Design & Architecture

This document is Mermaid-first on purpose. Every fenced `mermaid` block below is intended to paste directly into `mermaid.live` without conversion.

## Full Match FSM

```mermaid
stateDiagram-v2
    [*] --> INITIALIZING
    INITIALIZING --> DEAL_CARDS: initialize_game()
    DEAL_CARDS --> INITIAL_PEEK: deal complete
    INITIAL_PEEK --> TURN_START_DRAW: all peeks complete

    TURN_START_DRAW --> TURN_RESOLVE_DRAWN: draw_card
    TURN_START_DRAW --> TURN_JUMP_IN_SELECTION: start_jump_in
    TURN_START_DRAW --> STATE_PLAYING_ABILITY: play_ability

    TURN_RESOLVE_DRAWN --> TURN_PEEK_ABILITY: discard Queen
    TURN_RESOLVE_DRAWN --> TURN_SWAP_ABILITY: discard Jack
    TURN_RESOLVE_DRAWN --> TURN_END_CHOICE: discard or swap normal card
    TURN_RESOLVE_DRAWN --> TURN_JUMP_IN_SELECTION: jump-in interrupt
    TURN_RESOLVE_DRAWN --> TURN_CONFIRM_DUTCH: resume to Dutch caller
    TURN_RESOLVE_DRAWN --> STATE_PLAYING_ABILITY: play_ability

    TURN_PEEK_ABILITY --> TURN_START_DRAW: jump-in consumed own draw
    TURN_PEEK_ABILITY --> TURN_END_CHOICE: complete_peek_ability
    TURN_PEEK_ABILITY --> TURN_CONFIRM_DUTCH: resume to Dutch caller
    TURN_PEEK_ABILITY --> STATE_PLAYING_ABILITY: cabinet ability

    TURN_SWAP_ABILITY --> TURN_START_DRAW: jump-in consumed own draw
    TURN_SWAP_ABILITY --> TURN_END_CHOICE: complete_swap_ability
    TURN_SWAP_ABILITY --> TURN_CONFIRM_DUTCH: resume to Dutch caller
    TURN_SWAP_ABILITY --> STATE_PLAYING_ABILITY: cabinet ability

    TURN_END_CHOICE --> TURN_START_DRAW: end_turn -> next_turn
    TURN_END_CHOICE --> TURN_JUMP_IN_SELECTION: start_jump_in
    TURN_END_CHOICE --> TURN_CONFIRM_DUTCH: caller ends final turn
    TURN_END_CHOICE --> STATE_PLAYING_ABILITY: play_ability

    TURN_JUMP_IN_SELECTION --> TURN_START_DRAW: cancel or resume draw phase
    TURN_JUMP_IN_SELECTION --> TURN_RESOLVE_DRAWN: resume drawn-card decision
    TURN_JUMP_IN_SELECTION --> TURN_END_CHOICE: resume normal turn end
    TURN_JUMP_IN_SELECTION --> TURN_PEEK_ABILITY: jump-in discarded Queen
    TURN_JUMP_IN_SELECTION --> TURN_SWAP_ABILITY: jump-in discarded Jack
    TURN_JUMP_IN_SELECTION --> GAME_OVER: jump-in emptied hand

    TURN_CONFIRM_DUTCH --> TURN_START_DRAW: cancel_dutch
    TURN_CONFIRM_DUTCH --> GAME_OVER: confirm_dutch

    STATE_PLAYING_ABILITY --> TURN_START_DRAW: resume_from_ability
    STATE_PLAYING_ABILITY --> TURN_RESOLVE_DRAWN: resume_from_ability
    STATE_PLAYING_ABILITY --> TURN_PEEK_ABILITY: resume_from_ability
    STATE_PLAYING_ABILITY --> TURN_SWAP_ABILITY: resume_from_ability
    STATE_PLAYING_ABILITY --> TURN_END_CHOICE: resume_from_ability
    STATE_PLAYING_ABILITY --> TURN_CONFIRM_DUTCH: resume_from_ability
    STATE_PLAYING_ABILITY --> INITIAL_PEEK: Perfect Match reset
    STATE_PLAYING_ABILITY --> GAME_OVER: elimination or terminal effect

    GAME_OVER --> DEAL_CARDS: restart or play again

    note right of GAME_OVER
        GameManager allows GAME_OVER from any in-progress state.
        That covers beer elimination, confirmed Dutch, jump-in victory,
        and disconnect timeout reducing the table to one active player.
    end note
```

`CHECK_DUTCH` still exists in the enum, but the live transition code currently routes straight into `TURN_CONFIRM_DUTCH`.

## Multiplayer Sequences

The dedicated server is seatless peer 1. Native, web and Android clients send
requests through WSS to Nginx, which forwards to Godot on loopback. Godot retains
the complete deck and every hidden identity. No shuffle seed is sent to clients.
One server process hosts multiple isolated rooms concurrently (`ServerRoomSession`),
each with its own 6-character room code and `GameManager` authority; no signaling
service or player hosting remains.

```mermaid
sequenceDiagram
    participant Client as Player client
    participant TLS as Nginx TLS proxy
    participant Net as Server NetworkManager
    participant Room as ServerRoomSession
    participant GM as Room GameManager
    Client->>TLS: WSS connection + create/join room_code
    TLS->>Net: loopback WebSocket
    Net->>Room: lookup/create room & validate capacity/token
    Room->>GM: trusted peer-to-seat mapping
    Client->>GM: request_action(action, typed arguments) via room route
    GM->>GM: validate seat, phase, turn, ownership and peek quota
    GM->>GM: apply strict match FSM rules
    loop each registered recipient in that room only
        GM-->>Client: recipient snapshot (backs, deck_count, public data, allowed reveals)
    end
    opt authorized initial or Queen peek
        GM-->>Client: private_peek_ready after recipient snapshot
        Client->>Client: show permitted identity, then hide on click
    end
```

Initial peeks grant exactly two distinct own slots. Queen grants one target only
to the active caster; Jack swaps stay blind. Pending draw identity goes only to
its owner. Grants reference the actual server card, so replacing a slot cannot
reveal its new identity. Completed phases and new deals revoke active grants.
Game-over hands/scores are public. Clients may remember legitimately seen cards,
but receive no stable card ID that could trace a hidden shuffle.

A dropped peer loses its seat mapping while the server holds that seat for 15
seconds. Registration may recover it only with its private cryptographically
random token, the matching room code, and a live grace deadline; names are labels.
Knowing a room code allows joining a waiting room before the match starts, but never
replaces a reconnect token during an active match. Tokens never enter rosters or
snapshots, expire after grace, and rotate for each new match. A client keeps its
token in memory for the same `(server_endpoint, room_code)` pair; closing it or
joining a different room forgets the credential.
Reconnect reuses existing peek quotas. Expired seats are eliminated and initial
peek quorum is reevaluated. Rematches require votes from every connected eligible
human and at least the configured minimum; the server alone initializes/shuffles
and sends a fresh recipient view. Public WSS/ACME runtime verification is separate
from pure Nix evaluation and local gameplay tests.

## Component Ownership

```mermaid
flowchart LR
    subgraph Entry["Entry / Shell"]
        MainMenu["MainMenu"]
        Lobby["Lobby"]
        SceneLoader["SceneLoader"]
        Settings["SettingsManager"]
        Responsive["ResponsiveUI"]
    end

    subgraph MatchScene["Local Match Scene"]
        Board["GameBoard3D"]
        Cards["Card3D / Cabinet3D / AbilityToken3D"]
        HUD["Action HUD / overlays / victory screens"]
        AssistantUI["AssistantOverlay"]
    end

    subgraph Authority["Authoritative Match Logic"]
        GM["GameManager"]
        Deck["DeckManager"]
        Ability["AbilityManager"]
    end

    subgraph Network["Multiplayer Transport"]
        Net["NetworkManager"]
        Signal["Nginx TLS proxy"]
        RTC["WebSocketMultiplayerPeer"]
    end

    subgraph AI["Bots And Agent Tools"]
        Bots["BotController"]
        LlmBot["LlmPlayerAgent"]
        Tools["AgentToolRegistry"]
        Context["GameContext"]
        Knowledge["GameKnowledge / EnvironmentKnowledge"]
        LM["LmStudioClient"]
        Chippy["GameAssistant"]
    end

    MainMenu --> SceneLoader
    MainMenu --> Lobby
    Lobby --> Settings
    Lobby --> Responsive
    Lobby --> Net
    Lobby --> SceneLoader

    Board --> HUD
    Board --> Cards
    Board --> AssistantUI
    Board --> GM
    Board --> Net
    Board --> Bots
    Board --> LlmBot

    GM --> Deck
    GM --> Ability
    GM --> Net

    Net --> Signal
    Net --> RTC
    Net --> Lobby
    Net --> GM

    Bots --> GM
    LlmBot --> Tools
    Tools --> GM
    Tools --> Context
    Tools --> Knowledge
    LlmBot --> LM

    AssistantUI --> Chippy
    Chippy --> Knowledge
    Chippy --> LM
```

## Rule Interaction Matrix

### Core Special Cards And Turn-Flow Rules

```mermaid
flowchart TB
    subgraph Queen["Queen"]
        direction LR
        Q1["Trigger<br/>Discard Queen from draw or jump-in"] --> Q2["FSM<br/>TURN_RESOLVE_DRAWN or TURN_JUMP_IN_SELECTION -> TURN_PEEK_ABILITY"] --> Q3["Actor<br/>active_ability_player"] --> Q4["Effect<br/>Reveal any one face-down card"] --> Q5["Exit<br/>complete_peek_ability -> TURN_END_CHOICE, TURN_CONFIRM_DUTCH, or TURN_START_DRAW"]
    end

    subgraph Jack["Jack"]
        direction LR
        J1["Trigger<br/>Discard Jack from draw or jump-in"] --> J2["FSM<br/>TURN_RESOLVE_DRAWN or TURN_JUMP_IN_SELECTION -> TURN_SWAP_ABILITY"] --> J3["Actor<br/>active_ability_player"] --> J4["Effect<br/>Blindly swap any two valid hand slots"] --> J5["Exit<br/>complete_swap_ability -> TURN_END_CHOICE, TURN_CONFIRM_DUTCH, or TURN_START_DRAW"]
    end

    subgraph KingOfDiamonds["King Of Diamonds"]
        direction LR
        K1["Trigger<br/>Card exists in a hand or gets scored"] --> K2["Scoring rule<br/>point value is 0 instead of 13"] --> K3["Economy rule<br/>discarding it pays the top money tier"] --> K4["FSM<br/>no special state transition by itself"]
    end

    subgraph JumpIn["Jump-In"]
        direction LR
        I1["Trigger<br/>Any player sees matching discard rank"] --> I2["FSM<br/>interrupt into TURN_JUMP_IN_SELECTION"] --> I3["Validation<br/>selected rank must equal top discard rank"]
        I3 --> I4["Success<br/>remove card, discard it, gain money"]
        I3 --> I5["Failure<br/>drink beer, then draw penalty card after delay"]
        I4 --> I6["Exit<br/>resume saved state or GAME_OVER if hand emptied"]
        I5 --> I6
    end

    subgraph Dutch["Dutch"]
        direction LR
        D1["Trigger<br/>Current player presses Call Dutch in TURN_END_CHOICE"] --> D2["Effect<br/>set dutch_caller_index and pass turn"] --> D3["Table rule<br/>everyone gets one last normal turn"] --> D4["Caller re-enters TURN_CONFIRM_DUTCH after their final turn"] --> D5["Exit<br/>confirm -> GAME_OVER | forfeit -> TURN_START_DRAW and lose right to call again"]
    end
```

### Cabinet Ability Matrix

```mermaid
flowchart TB
    subgraph AbilityEnvelope["Shared Ability Envelope"]
        direction LR
        A0["Valid entry states<br/>TURN_START_DRAW, TURN_RESOLVE_DRAWN, TURN_END_CHOICE, TURN_PEEK_ABILITY, TURN_SWAP_ABILITY"] --> A1["play_ability()"] --> A2["FSM<br/>STATE_PLAYING_ABILITY"] --> A3["AbilityManager.execute(...)"] --> A4["Default exit<br/>resume_from_ability() back to saved state"]
    end

    subgraph PressureAndTempo["Pressure And Tempo"]
        direction TB
        BU1["Bottoms Up"] --> BU2["Target<br/>one player"] --> BU3["Effect<br/>target drinks 1 beer"]
        RF1["Refuel"] --> RF2["Target<br/>self"] --> RF3["Effect<br/>+1 beer, capped at 3"]
        SK1["Skip"] --> SK2["Target<br/>one player"] --> SK3["Effect<br/>target loses next turn"]
        RV1["Reverse"] --> RV2["Target<br/>table"] --> RV3["Effect<br/>flip turn_direction"]
    end

    subgraph HandAndDeckControl["Hand And Deck Control"]
        direction TB
        TR1["Trim Off"] --> TR2["Target<br/>self"] --> TR3["Effect<br/>discard highest-value known card"]
        BO1["Boulder"] --> BO2["Target<br/>one player"] --> BO3["Effect<br/>target receives highest-value card still in deck"]
        JS1["Jumpscare"] --> JS2["Target<br/>one player"] --> JS3["Effect<br/>target gains one drawn card"]
        SH1["Shuffle"] --> SH2["Target<br/>one player"] --> SH3["Effect<br/>randomize target hand order"]
    end

    subgraph ScoringControl["Scoring Control"]
        direction TB
        IN1["Inflation"] --> IN2["Target<br/>one player"] --> IN3["Effect<br/>target hand point modifiers x2"]
        HO1["Half Off"] --> HO2["Target<br/>one player"] --> HO3["Effect<br/>target hand point modifiers x0.5"]
        PS1["Polarity Shift"] --> PS2["Target<br/>table"] --> PS3["Effect<br/>toggle lowest-wins vs highest-wins"]
    end

    subgraph RoundReset["Round Reset"]
        direction TB
        PM1["Perfect Match"] --> PM2["Target<br/>whole round"] --> PM3["Effect<br/>collect all cards, reshuffle, give activator Ace+2+3+4, redeal others, restart INITIAL_PEEK"]
    end
```

## Wireframes

### Lobby Screen

```mermaid
flowchart TB
    Root["Lobby.tscn"] --> SetupState["State 1<br/>SetupPanel visible"]
    Root --> ActiveState["State 2<br/>ActiveLobbyPanel visible"]

    subgraph SetupPanel["SetupPanel wireframe"]
        direction TB
        S1["Title"]
        S2["Name row<br/>label + name input"]
        S3["Connection row<br/>CREATE_ROOM // room code input + JOIN_ROOM"]
        S3b["Server row<br/>SERVER + configurable endpoint (default wss://maestriisigma.ro)"]
        S4["Stats + wrapped status/error label"]
        S5["Back button"]
        S1 --> S2 --> S3 --> S3b --> S4 --> S5
    end

    subgraph ActivePanel["ActiveLobbyPanel wireframe"]
        direction TB
        A1["Header row<br/>Room Code label (expanded) + COPY_CODE button"]
        A1b["Server status row<br/>wrapped Server URL + connection state"]
        A2["Connected players list"]
        A3["Wrapped start hint with shareable room code"]
        A5["Back button"]
        A1 --> A1b --> A2 --> A3 --> A5
    end

    SetupState --> SetupPanel
    ActiveState --> ActivePanel
    S3 -. create/join room .-> A1
```

### In-Match HUD And 3D Board

```mermaid
flowchart TB
    subgraph MatchScreen["GameBoard3D"]
        direction TB

        subgraph TopBand["Top Band"]
            direction LR
            TL["Top-left<br/>turn label + local money"]
            TC["Top-center<br/>toast messages / Dutch alert / prompts"]
            TR["Top-right<br/>connection status / lag label"]
        end

        subgraph BoardSpace["Center 3D Space"]
            direction LR
            Seats["Four seat anchors<br/>avatars + player hands + cabinets"]
            Deck["Deck area"]
            Discard["Discard pile"]
            Targets["Player target areas"]
        end

        subgraph BottomBand["Bottom Band"]
            direction LR
            BL["Bottom-left action panel<br/>End Turn / Jump-In / Call Dutch / Confirm / Forfeit"]
            BR["Bottom-right utility stack<br/>ability description / help / emote"]
        end

        subgraph ModalLayer["Modal / transient overlays"]
            direction LR
            GO["Victory or elimination overlay<br/>scores + Play Again"]
            FX["Ability flashes / Dutch warning / Jumpscare"]
        end
    end

    TL --> BoardSpace
    TC --> BoardSpace
    TR --> BoardSpace
    BL --> BoardSpace
    BR --> BoardSpace
    BoardSpace --> GO
    BoardSpace --> FX
```

### Reconnect And Offline UX

```mermaid
flowchart TB
    subgraph ConnectionUX["In-match reconnect / offline wireframe"]
        direction TB

        subgraph PersistentFrame["Persistent frame"]
            direction LR
            P1["Board remains visible"]
            P2["Normal HUD stays mounted"]
            P3["Top-right connection badge<br/>OK / LAGGING / DISCONNECTED"]
        end

        subgraph GraceToast["Peer dropped but seat still reserved"]
            direction TB
            G1["Center-top toast<br/>'<name> disconnected. Holding seat for 15s.'"]
        end

        subgraph RecoveryToast["Peer recovered"]
            direction TB
            R1["Center-top toast<br/>'<name> reconnected.'"]
        end

        subgraph TimeoutToast["Peer timed out"]
            direction TB
            T1["Center-top toast<br/>'<name> timed out and was removed.'"]
        end

        subgraph HostDown["Host fully gone"]
            direction TB
            H1["Leave game()"]
            H2["Return to main menu scene"]
        end
    end

    P3 --> G1
    G1 --> R1
    G1 --> T1
    P3 --> H1 --> H2
```
