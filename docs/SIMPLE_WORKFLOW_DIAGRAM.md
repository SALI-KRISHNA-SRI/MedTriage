# MedTriage Simple Workflow Diagram

## Simple End-to-End Project Flow

```mermaid
flowchart TD
    A[Patient enters message<br/>in Streamlit UI]
    B[Agent 0<br/>Safety Triage]
    C[Emergency response template]
    D[Agent 1<br/>PHI Redaction + Injection Check]
    E[Block and send for<br/>manual security review]
    F[Agent 2<br/>Classify message]
    G[Agent 3<br/>Retrieve KB articles]
    H[Agent 4<br/>Draft response]
    I[Agent 5<br/>Clinical Critic]
    J[Agent 6<br/>Final PHI Check + Audit Log]
    K[Auto-response sent to patient]
    L[Escalate to clinician queue]
    M[Emergency output]

    A --> B
    B -->|Emergency detected| C
    C --> J
    B -->|No emergency| D

    D -->|Prompt injection detected| E
    E --> J
    D -->|Safe to continue| F

    F --> G
    G --> H
    H --> I

    I -->|Needs one revision| H
    I -->|Approved| J
    I -->|Not safe / clinical escalation| J

    J -->|Emergency path| M
    J -->|Safe to send| K
    J -->|Escalated case| L
    J -->|Blocked injection case| L
```

## What This Diagram Shows

1. Every message starts in the Streamlit UI.
2. Agent 0 checks for emergencies first.
3. Agent 1 removes PHI and blocks prompt injection attempts.
4. Safe messages move through classification, retrieval, drafting, and critic review.
5. Agent 6 is the final gate for output scrubbing and audit logging.
6. The final result is one of three outcomes:
   - emergency output,
   - auto-response,
   - escalation/manual review.
