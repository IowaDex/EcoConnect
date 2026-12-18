# EcoConnect — whole system flowchart

One chart. Top-down: **entry and identity**, then the **six desks** the role
decision opens, then the **shared feed** they all read.

- Raw Mermaid: `FLOWCHART.mmd`
- Rendered dark preview: `FLOWCHART.html`

Matches `authRedirect` / `_allowedFor` in `lib/app.dart` and
`homeForRole` in `lib/features/auth/utils/home_route.dart`.

---

## The chart

```mermaid
%%{init: {'theme':'base','themeVariables':{'primaryColor':'#1b2233','primaryTextColor':'#e8eefc','primaryBorderColor':'#3a4560','lineColor':'#8ea0c0','tertiaryColor':'#121826','fontFamily':'Segoe UI, Arial, sans-serif','fontSize':'14px'}}}%%
flowchart TD
    %% ================= 1 · ENTRY AND IDENTITY =================
    START([Open the app]):::start --> LAND[Landing page<br/>splash + hero panel]:::box
    LAND --> SESS{Session<br/>exists?}:::decision

    SESS -->|Yes — already have an account| LOGIN[Login screen]:::box
    SESS -->|No| SIGNUP[Sign up]:::box

    SIGNUP --> FORM[Fill in the form<br/>upload a valid ID]:::box
    FORM --> AUTH[Firebase Auth<br/>creates the login]:::box
    AUTH --> MAIL{Email<br/>verified?}:::decision
    MAIL -->|No| MAILC[Enter the emailed code]:::warn
    MAILC --> MAIL

    LOGIN --> SIGNIN[Firebase Auth<br/>signs the user in]:::box

    MAIL -->|Yes| IDC{ID verified by<br/>the barangay?}:::decision
    SIGNIN --> IDC

    IDC -->|No · resident| IDU[Upload a valid ID<br/>/verify-identity]:::warn
    IDU --> IDR[Barangay staff<br/>review the ID]:::warn
    IDR --> IDC
    IDC -->|Yes| ROLE{Role on<br/>the account}:::decision

    %% ================= 2 · RESIDENT =================
    subgraph RES["1 · RESIDENT · /user"]
        direction TB
        R0[Dashboard<br/>track the truck · open counts]:::box
        R1[Community feed]:::box
        R1 --> R1a[Announcements<br/>official notices]:::box
        R1 --> R1b[Events<br/>apply / join]:::box
        R1 --> R1c[Posts<br/>neighbour feed]:::box
        R1 --> R1d[Complaints<br/>file + follow up]:::box
        R2[Collection schedule<br/>/schedule]:::box
        R3[Verify I.D<br/>/verify-identity]:::box
        R4[Requests<br/>pickup · uncollected · uploads]:::box
        R5[Alerts · notifications<br/>Ask Eco AI]:::box
        R0 --> R1
        R0 --> R2
        R0 --> R3
        R0 --> R4
        R0 --> R5
    end

    %% ================= 3 · BARANGAY ADMIN =================
    subgraph BRG["2 · BARANGAY ADMIN · /admin-dashboard"]
        direction TB
        B0[Dashboard<br/>attention queue]:::box
        B1[Verify resident I.D<br/>/verification]:::box
        B2[Collection schedule<br/>/assignments]:::box
        B3[Announcements and Events<br/>two separate desks]:::box
        B4[Truck guides<br/>/accounts · crew logins]:::box
        B5[Incidents · requests<br/>waste validation]:::box
        B6[Trip tickets · signatures<br/>delays · SOS · calls · memos]:::box
        B0 --> B1
        B0 --> B2
        B0 --> B3
        B0 --> B4
        B0 --> B5
        B0 --> B6
    end

    %% ================= 4 · ISWIM =================
    subgraph ISW["3 · ISWIM · /iswim"]
        direction TB
        I0[Dispatch dashboard<br/>/iswim]:::box
        I1[Fleet register<br/>/fleet · /trucks]:::box
        I2[Trip tickets<br/>/tickets · /iswim/new-ticket]:::box
        I3[Route plans and delays<br/>/routes · /delays]:::box
        I4[Manuals and requests<br/>/manuals · /manual-requests]:::box
        I5[Crew logins<br/>/accounts]:::box
        I0 --> I1
        I0 --> I2
        I0 --> I3
        I0 --> I4
        I0 --> I5
    end

    %% ================= 5 · CITY HALL =================
    subgraph CH["4 · CITY HALL · DSQC · /cityhall"]
        direction TB
        C0[DSQC dashboard<br/>/cityhall]:::box
        C1[Complaints desk<br/>/complaints]:::box
        C2[SOS and incidents<br/>/sos · /incidents]:::box
        C3[Trip tickets<br/>/tickets]:::box
        C4[Delays · memos<br/>email log]:::box
        C5[City hall requests<br/>district officers]:::box
        C6[Manuals and assignments<br/>/manuals · /assignments]:::box
        C0 --> C1
        C0 --> C2
        C0 --> C3
        C0 --> C4
        C0 --> C5
        C0 --> C6
    end

    %% ================= 6 · DISTRICT OFFICER =================
    subgraph DO["5 · DISTRICT OFFICER · /district-officer"]
        direction TB
        D0[Alert queue<br/>/district-officer]:::box
        D1[Calls<br/>/district-officer/calls]:::box
        D2[Barangay staff directory<br/>/district-officer/staff]:::box
        D3[Delays and SOS<br/>/delays · /sos]:::box
        D0 --> D1
        D0 --> D2
        D0 --> D3
    end

    %% ================= 7 · CREW =================
    subgraph DRV["6 · DRIVER AND TRUCK GUIDE"]
        direction TB
        V0[Truck picker<br/>/driver-trucks · guide only]:::box
        V1[Driver dashboard<br/>/driver]:::box
        V2[My routes · completed<br/>/driver-routes · /driver-completed]:::box
        V3[Trip tickets<br/>/driver-tickets]:::box
        V4[Profile · collection schedule]:::box
        V0 --> V1
        V1 --> V2
        V1 --> V3
        V1 --> V4
    end

    %% ================= 8 · SHARED FEED =================
    SHARED[Shared by every desk<br/>Announcements · Events · Notifications]:::shared

    ROLE -->|resident| R0
    ROLE -->|admin| B0
    ROLE -->|iswim| I0
    ROLE -->|cityHall| C0
    ROLE -->|districtOfficer| D0
    ROLE -->|driver| V1
    ROLE -->|guide| V0

    R1 -.-> SHARED
    B3 -.-> SHARED
    C0 -.-> SHARED

    classDef start fill:#2e7d32,stroke:#66bb6a,stroke-width:1.5px,color:#eaf7ea
    classDef box fill:#1b2233,stroke:#4a5670,stroke-width:1.2px,color:#e8eefc
    classDef decision fill:#151b29,stroke:#5c6a8a,stroke-width:1.2px,color:#e8eefc
    classDef warn fill:#3a2a12,stroke:#c98a2e,stroke-width:1.2px,color:#f6e3c4
    classDef shared fill:#1a2438,stroke:#7aa2ff,stroke-width:1.2px,color:#dce6ff
```

---

## Reading the chart

| Part | What it says |
| --- | --- |
| **Entry** | Open app → landing → **Session exists?** — Yes is the *already have an account* path, No is sign up with a valid ID |
| **Identity gate** | Email code, then the barangay's ID check. A resident who fails the ID check is held to `/user`, `/tracking`, `/verify-identity`, `/notifications`, `/schedule` |
| **Role decision** | Six doors: resident, barangay admin, Iswim, City Hall, district officer, driver/guide |
| **Resident** | Community feed has four tabs — Announcements, Events (apply/join), Posts, Complaints — plus collection schedule, ID verify, requests |
| **Barangay** | Verifies IDs, owns the collection schedule, publishes announcements and events separately, and mints its own **truck guide** logins |
| **Iswim** | Fleet, dispatch, trip tickets, route plans, manuals, crew logins |
| **City Hall** | Complaints desk, SOS, tickets, delays, memos, email log, district officers |
| **District officer** | Alert queue, calls, staff directory, delays |
| **Crew** | A guide starts on the truck picker; a driver lands on his own truck dashboard |
| **Shared** | Announcements, events and notifications are read by every desk |

## What is deliberately absent

- **No audit log.** The `/audit-log` screen, the `auditor` role, the
  `admin_audit` collection and the 29 Cloud Functions triggers are gone. No
  branch on this chart leads there.
- **No self-signup for staff or crew.** Only residents sign themselves up;
  every other account is minted by the desk that hires it.
