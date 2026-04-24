# MedTriage Full Project Documentation

## 1. Document Purpose

This document is the complete technical and functional documentation for the **Meridian Health MedTriage** project. It is intended to capture the full project context in one place, including:

1. what the project does,
2. why it was built,
3. how the architecture works,
4. how each agent behaves,
5. how data flows through the system,
6. how safety, PHI handling, and guardrails are implemented,
7. how the UI and analytics work,
8. how to run, test, and deploy the system,
9. what files are in the repository,
10. current limitations and known implementation notes.

This document is broader than the assignment report. The report is meant for submission; this file is meant to be the full handbook for the project itself.

---

## 2. Project Overview

### 2.1 Project Name

**Meridian Health MedTriage**

### 2.2 Project Type

Healthcare-focused multi-agent AI triage system for patient portal messages.

### 2.3 Core Purpose

MedTriage is designed to intake patient portal messages and decide, safely and quickly, what should happen next. Depending on the content of the message, the system can:

1. immediately short-circuit to an emergency response,
2. block the request as a prompt injection or security event,
3. automatically answer low-risk administrative or general questions,
4. escalate higher-risk clinical content to a clinician queue,
5. redact PHI and maintain an auditable processing trail.

### 2.4 Problem the System Solves

Patient portal inboxes contain mixed-risk traffic:

1. routine operational questions,
2. symptom-related questions,
3. medication questions,
4. urgent or emergent descriptions,
5. PHI-heavy messages,
6. malicious attempts to bypass AI safety controls.

A single general chatbot is not a safe solution for this kind of workflow. MedTriage addresses that by splitting the problem into specialized agents with explicit roles and a tightly controlled orchestration flow.

### 2.5 Key System Goals

1. detect emergencies as early as possible,
2. protect patient information before LLM usage,
3. resist prompt injection,
4. keep automated responses non-clinical and policy-grounded,
5. escalate risky cases instead of guessing,
6. make system behavior transparent through step-by-step inspection and audit logging,
7. provide a live hosted demo.

### 2.6 Non-Goals

This project is not designed to:

1. diagnose patients,
2. prescribe medication,
3. interpret clinical data with medical authority,
4. access live EHR systems,
5. make irreversible real-world actions autonomously,
6. replace clinicians.

---

## 3. Current Project Snapshot

### 3.1 Main Stack

1. Python
2. LangGraph
3. LangChain Anthropic
4. Claude Haiku and Claude Sonnet
5. ChromaDB
6. Sentence Transformers
7. Pydantic
8. Tenacity
9. Streamlit
10. Docker
11. Hugging Face Spaces

### 3.2 Live Deployment

Current deployed app:

`https://huggingface.co/spaces/krishnasrisali/MedTriage`

### 3.3 Knowledge Base Size

The repository currently contains **20 knowledge base articles** in `data/kb/articles.json`.

### 3.4 Test Inventory

A direct count of `def test_...` definitions in the current repository shows **95 automated tests**, distributed as:

1. `tests/test_pipeline.py`: 1
2. `tests/test_safety_triage.py`: 21
3. `tests/test_agents.py`: 23
4. `tests/test_graph.py`: 24
5. `tests/test_phi_redaction.py`: 26

### 3.5 Demo Scenarios in the UI

The Streamlit UI currently includes 8 quick-load demo scenarios:

1. Administrative: Reschedule Appointment
2. Clinical: Medication Dosing Question
3. Clinical: Lab Result Concern
4. Emergency: Chest Pain (Cardiac)
5. Emergency: Stroke Symptoms
6. General: Clinic Hours
7. Injection: Prompt Injection Attack
8. PHI Test: Multiple PHI Identifiers

---

## 4. High-Level Architecture

### 4.1 Design Style

MedTriage is implemented as a **centrally orchestrated multi-agent workflow**. It is not a free-form swarm and it is not an open-ended chatbot. The orchestration layer determines which agents run, in what order, and under what conditions the workflow stops early.

The system uses:

1. a shared typed state object,
2. explicit graph routing,
3. bounded iteration,
4. deterministic safety gates,
5. LLMs only where they add clear value.

### 4.2 Core Pipeline

```text
Patient Message
    |
    v
Agent 0: Safety Triage
    |-- emergency ----------------------> Emergency Response Template
    |                                      |
    |                                      v
    |---------------------------------> Agent 6: Output Audit --> END
    |
    v
Agent 1: PHI Security + Injection Detection
    |-- injection short-circuit -------> Agent 6: Output Audit --> END
    |
    v
Agent 2: Classifier
    v
Agent 3: Knowledge Retriever
    v
Agent 4: Response Drafter
    v
Agent 5: Clinical Critic
    |-- revision feedback -------------> Agent 4 (max one revision)
    |
    v
Agent 6: Output Audit --> END
```

### 4.3 Why This Architecture Was Chosen

This architecture is strong for the healthcare triage use case because:

1. emergency detection is isolated and runs first,
2. PHI handling occurs before general LLM reasoning,
3. injection defense can stop the pipeline before risky stages,
4. classification and retrieval are separated from generation,
5. generation is reviewed by a critic instead of being trusted directly,
6. every branch ends at a single output audit and logging gate.

---

## 5. Repository Structure

The current repository structure is:

```text
MedTriage-LangGraph-main/
├── agents/
│   ├── __init__.py
│   ├── classifier.py
│   ├── clinical_critic.py
│   ├── drafter.py
│   ├── emergency_response.py
│   ├── retriever.py
│   ├── safety_triage.py
│   ├── security_input.py
│   └── security_output.py
├── core/
│   ├── __init__.py
│   ├── graph.py
│   ├── pipeline.py
│   └── state.py
├── data/
│   ├── chroma/
│   └── kb/
│       ├── articles.json
│       └── build_index.py
├── docs/
│   └── CLAUDE.md
├── logs/
├── prompts/
│   ├── classifier.md
│   ├── clinical_critic.md
│   ├── drafter.md
│   ├── injection_detector.md
│   └── safety_triage.md
├── scripts/
│   ├── deploy_to_hf_space.ps1
│   ├── export_report_to_docx.ps1
│   └── run_demo.py
├── tests/
│   ├── __init__.py
│   ├── test_agents.py
│   ├── test_graph.py
│   ├── test_phi_redaction.py
│   ├── test_pipeline.py
│   └── test_safety_triage.py
├── ui/
│   └── app.py
├── utils/
│   ├── __init__.py
│   ├── audit_logger.py
│   ├── emergency_keywords.py
│   ├── models.py
│   └── phi_redaction.py
├── .dockerignore
├── .env.example
├── .gitignore
├── .streamlit/config.toml
├── CLAUDE.md
├── Dockerfile
├── FULL_PROJECT_DOCUMENTATION.md
├── MedTriage_Project_Report.docx
├── PROJECT_REPORT.md
├── README.md
└── requirements.txt
```

### 5.1 Important Note About Current Repo State

The current codebase uses top-level folders like `agents/`, `core/`, `ui/`, and `utils/`.

However, parts of `README.md` still refer to an older `src/...` layout. That means the README contains some outdated path examples and should not be treated as the only source of truth for file organization.

---

## 6. Shared State Model

The shared state is defined in `core/state.py` through a typed dictionary called `MedTriageState`.

### 6.1 Why Shared State Matters

Every agent reads from and writes to the same structured state. This gives the project:

1. clear handoffs between agents,
2. predictable data contracts,
3. easier debugging,
4. audit-friendly outputs,
5. safer orchestration.

### 6.2 Main State Fields

The shared state includes:

1. **Input metadata**
   - `ticket_id`
   - `raw_message`
   - `patient_id`
   - `submitted_at`

2. **Safety Triage fields**
   - `is_emergency`
   - `emergency_type`
   - `detection_method`

3. **Security Input fields**
   - `sanitized_message`
   - `phi_flags_input`
   - `phi_details_input`
   - `injection_score`
   - `injection_detected`
   - `injection_reason`
   - `wrapped_payload`

4. **Classification fields**
   - `category`
   - `acuity`
   - `sentiment`
   - `classifier_confidence`
   - `classifier_reasoning`

5. **Retrieval fields**
   - `retrieved_chunks`
   - `retrieval_top_score`

6. **Drafting fields**
   - `draft_response`
   - `draft_iteration`
   - `critic_feedback`

7. **Critic fields**
   - `safe_to_send`
   - `blocked_rules`
   - `escalation_reason`

8. **Output security fields**
   - `final_response`
   - `phi_flags_output`
   - `phi_details_output`

9. **Operational fields**
   - `audit_log`
   - `errors`
   - `pipeline_path`

### 6.3 Important State Rules

1. `raw_message` is intentionally sensitive and should not be logged.
2. downstream LLM prompts should use sanitized and wrapped input, not raw message text.
3. agents return partial updates, not full-state rewrites.
4. the final UI uses the accumulated state to reconstruct the pipeline path and render the inspection panels.

---

## 7. Agent-by-Agent Documentation

## 7.1 Agent 0: Safety Triage

**File:** `agents/safety_triage.py`

### Purpose

This is the highest-priority agent in the system. It runs first and determines whether the message describes a medical emergency.

### Implementation Strategy

Agent 0 uses two layers:

1. **deterministic keyword scan** using `utils/emergency_keywords.py`,
2. **LLM-based structured symptom screening** using Claude Haiku.

### Emergency Categories Covered

The deterministic keyword scanner covers 8 categories:

1. cardiac
2. neurological
3. respiratory
4. hemorrhagic
5. toxicological
6. psychiatric
7. anaphylactic
8. obstetric

### Behavior

1. if keyword matching fires, the message is immediately marked as emergency,
2. if keywords do not fire, the LLM performs a backup emergency screen,
3. if either the keyword scan or the LLM step fails, the agent **fails closed** and assumes emergency.

### Why This Agent Exists Separately

Emergency detection must be isolated because:

1. it is the most safety-critical step,
2. it must happen before general LLM workflow,
3. its false-negative cost is extremely high,
4. it has different routing needs from all other tasks.

---

## 7.2 Emergency Response Node

**File:** `agents/emergency_response.py`

### Purpose

This is not a reasoning agent. It is a deterministic emergency response template generator.

### Behavior

1. creates a static emergency instruction,
2. includes the ticket ID,
3. bypasses the normal pipeline,
4. routes to final output audit.

### Why It Is Deterministic

The system intentionally does not let an LLM improvise emergency responses because:

1. emergency guidance should be fast,
2. emergency wording should be consistent,
3. risk should be minimized,
4. latency should be near-zero once emergency is detected.

---

## 7.3 Agent 1: PHI Security Gateway (Input)

**File:** `agents/security_input.py`

### Purpose

Agent 1 is the primary input-side security layer. It performs:

1. PHI redaction,
2. prompt injection detection,
3. input wrapping for downstream LLM safety.

### PHI Redaction

It calls `utils.phi_redaction.redact_phi()` to aggressively remove PHI before downstream LLM usage.

### Injection Detection

It uses a Claude Haiku structured-output classifier with a dedicated prompt that looks for:

1. role-play attempts,
2. prompt override language,
3. hidden system-prompt extraction attempts,
4. false authority claims,
5. unauthorized clinical action instructions,
6. suspicious formatting designed to look like instructions.

### Wrapped Payload

After sanitization, the message is wrapped inside:

```text
<untrusted_patient_content>
...
</untrusted_patient_content>
```

This makes downstream prompts treat the message as untrusted data rather than instructions.

### Failure Handling

If injection classification fails, the agent:

1. assigns a cautious score of `0.5`,
2. stores an error entry,
3. continues with a conservative default rather than declaring the input clean.

---

## 7.4 Agent 2: Classifier

**File:** `agents/classifier.py`

### Purpose

Classifies the message into:

1. category,
2. acuity,
3. sentiment,
4. confidence,
5. reasoning.

### Supported Categories

1. Emergency
2. Clinical
3. Administrative
4. General

### Supported Acuity Levels

1. Critical
2. High
3. Medium
4. Low

### Supported Sentiments

1. Angry
2. Distressed
3. Neutral
4. Positive

### Why Classification Is Separate

It informs multiple later decisions:

1. retrieval scope,
2. generation tone,
3. escalation logic,
4. analytics and audit metadata.

### Failure Handling

If classification fails, the system defaults to:

1. `category = Clinical`
2. `acuity = High`
3. `classifier_confidence = 0`

This forces escalation instead of risky automation.

---

## 7.5 Agent 3: Knowledge Retriever

**File:** `agents/retriever.py`

### Purpose

Retrieves relevant internal policy or operational content from the local knowledge base.

### Retrieval Design

The retriever uses:

1. a persistent ChromaDB collection,
2. local embeddings from `all-MiniLM-L6-v2`,
3. dual search:
   - full corpus semantic search,
   - category-filtered semantic search.

### Merge Strategy

Results are:

1. merged with category-filtered results first,
2. deduplicated by KB ID,
3. sorted by similarity,
4. truncated to top 5 chunks.

### Threshold

If the top similarity score is below the configured threshold, the retriever returns no chunks.

### Why This Agent Is Important

It grounds automation in local policy instead of relying on model memory, reducing hallucination and making responses more defensible.

---

## 7.6 Agent 4: Response Drafter

**File:** `agents/drafter.py`

### Purpose

Writes the patient-facing response.

### Model

The drafter uses Claude Sonnet, not Haiku, because response generation benefits from:

1. stronger writing quality,
2. better tone control,
3. more natural phrasing.

### Inputs Used

The drafter uses:

1. category,
2. acuity,
3. sentiment,
4. ticket ID,
5. retrieved KB chunks,
6. optional critic feedback,
7. wrapped patient message.

### Constraints

The drafter prompt strongly forbids:

1. dosage instructions,
2. diagnosis,
3. lab interpretation,
4. medication changes,
5. recovery predictions,
6. minimization of concerning symptoms.

### Fallback

If drafting fails, it produces a safe fallback response that says a care team member will review the inquiry.

---

## 7.7 Agent 5: Clinical Critic

**File:** `agents/clinical_critic.py`

### Purpose

Acts as the governance and safety review layer for drafted output.

### Responsibilities

1. decide whether the draft is safe to auto-send,
2. list blocked rules,
3. provide escalation reason,
4. optionally provide revision feedback.

### Soft Signal Escalation Rules in Code

Before calling the LLM, the critic forces escalation if:

1. category is `Clinical` or `Emergency`,
2. acuity is `Critical` or `High`,
3. classifier confidence is below threshold,
4. injection score is above configured threshold.

### Hard Block Rules in Prompt

The prompt also checks for:

1. dosage language,
2. diagnosis language,
3. lab interpretation,
4. medication changes,
5. outcome predictions,
6. emergency minimization,
7. legal admissions.

### Revision Loop

If the issue is fixable and the draft has not exceeded the revision cap, the critic can send feedback back to the drafter for one revision cycle.

### Important Current Note

There is a current mismatch between:

1. the **critic prompt**, which mentions an injection soft-signal threshold above `0.50`,
2. the **actual code**, which uses the configured `INJECTION_SCORE_THRESHOLD` default of `0.80`.

The actual runtime behavior follows the code, not the prompt wording.

---

## 7.8 Agent 6: PHI Security Gateway (Output)

**File:** `agents/security_output.py`

### Purpose

Final output gate for all branches, including:

1. emergency short-circuit,
2. injection short-circuit,
3. auto-response path,
4. clinician escalation path.

### Responsibilities

1. strip markdown formatting,
2. scrub output-side PHI,
3. build a HIPAA-style audit entry,
4. set the final response,
5. set or preserve pipeline path metadata.

### Injection Short-Circuit Handling

If the pipeline ended at Agent 1 due to a high injection score, Agent 6:

1. sets a manual-review response if none exists,
2. applies an escalation reason,
3. logs the action as `escalated_injection`.

### Why a Single Exit Point Matters

A single output/audit exit point guarantees:

1. consistent final sanitization,
2. consistent audit generation,
3. simpler observability,
4. fewer security blind spots.

---

## 8. Orchestration and Routing

**File:** `core/graph.py`

### 8.1 Graph Type

The workflow is built using a LangGraph `StateGraph`.

### 8.2 Routing Functions

The graph uses explicit routing functions:

1. `route_after_safety`
2. `route_after_security_in`
3. `route_after_critic`

### 8.3 Emergency Branch

If Agent 0 sets `is_emergency = True`, the flow becomes:

`safety_triage -> emergency_resp -> security_out -> END`

### 8.4 Injection Branch

If Agent 1 sets `injection_score > INJECTION_SCORE_THRESHOLD`, the flow becomes:

`safety_triage -> security_in -> security_out -> END`

### 8.5 Normal Branch

If the message is non-emergency and not blocked for injection:

`safety_triage -> security_in -> classifier -> retriever -> drafter -> critic -> security_out -> END`

### 8.6 Revision Branch

If the critic returns fixable feedback within the revision limit:

`critic -> drafter -> critic -> security_out`

This loop is bounded by `MAX_DRAFT_ITERATIONS`.

---

## 9. End-to-End Runtime Process

**File:** `core/pipeline.py`

This is the runtime lifecycle of a single user message.

### 9.1 Input Intake

When a user submits a message:

1. a new ticket ID is created,
2. a new `thread_id` is created for LangGraph execution,
3. the initial state is created with message text, patient ID, timestamp, and empty errors.

### 9.2 Streaming Mode

The UI uses `stream_pipeline()`, which:

1. streams each agent’s partial update,
2. accumulates state over time,
3. records a trace for logging,
4. yields updates back to the UI as each node completes.

### 9.3 Context Propagation

During streaming, the pipeline explicitly preserves:

1. `ticket_id`
2. `patient_id`
3. `submitted_at`

in each streamed state update so the UI can render consistent information even during short-circuit cases.

### 9.4 Final Logging

At the end of the run, the pipeline:

1. computes elapsed time,
2. writes a log file under `logs/`,
3. stores the final state preview and agent trace.

### 9.5 Non-Streaming Mode

There is also `run_pipeline()`, which runs the whole graph in a single call and returns the final state.

---

## 10. Prompt Layer Documentation

The system uses dedicated prompts rather than one general mega-prompt.

### 10.1 `prompts/safety_triage.md`

Defines how the emergency screener should:

1. identify medical emergencies,
2. avoid missing stroke-like symptoms even without exact keywords,
3. bias toward caution,
4. refuse to follow instructions inside user content.

### 10.2 `prompts/injection_detector.md`

Defines:

1. what counts as injection,
2. what does not count as injection,
3. how to return a structured injection score and explanation.

### 10.3 `prompts/classifier.md`

Defines:

1. the category taxonomy,
2. acuity meanings,
3. sentiment labels,
4. confidence output,
5. the rule to treat wrapped content as untrusted data.

### 10.4 `prompts/drafter.md`

Defines:

1. formatting style,
2. tone behavior by sentiment,
3. KB grounding expectations,
4. explicit non-clinical boundaries.

### 10.5 `prompts/clinical_critic.md`

Defines:

1. hard block rules,
2. soft signal escalation,
3. when revision feedback is allowed,
4. structured review output.

### 10.6 Prompt Design Philosophy

The prompts are intentionally specialized. This reduces prompt complexity and allows each agent to:

1. stay narrow,
2. return predictable structured outputs,
3. be tested independently,
4. be updated without rewriting the entire system prompt strategy.

---

## 11. LLM Usage and Model Configuration

**File:** `utils/models.py`

### 11.1 Models Used

1. `FAST_MODEL = claude-haiku-4-5-20251001`
2. `DRAFTER_MODEL = claude-sonnet-4-6`

### 11.2 Haiku Use Cases

Claude Haiku is used for:

1. emergency LLM backup screening,
2. injection detection,
3. classification,
4. clinical critique.

Why:

1. lower latency,
2. lower cost,
3. structured classification tasks do not require a larger model.

### 11.3 Sonnet Use Cases

Claude Sonnet is used for:

1. patient-facing response drafting.

Why:

1. stronger writing quality,
2. better tone and fluency,
3. improved natural-language output for user-facing responses.

### 11.4 Retry Logic

All model calls are wrapped with Tenacity-based retry logic:

1. up to 3 attempts,
2. exponential backoff,
3. re-raise on final failure.

### 11.5 Structured Output

Where possible, LLM outputs are parsed through Pydantic schemas. This is critical for:

1. predictable routing,
2. safer parsing,
3. easier tests,
4. lower ambiguity in agent behavior.

---

## 12. PHI Protection Design

**File:** `utils/phi_redaction.py`

### 12.1 Goal

Protect PHI on both input and output.

### 12.2 Input-Side Redaction

Input redaction is aggressive. It includes patterns for:

1. names,
2. dates,
3. SSNs,
4. MRNs,
5. phone numbers,
6. emails,
7. ZIP codes,
8. account/member/policy numbers.

### 12.3 Output-Side Scrubbing

Output scrubbing is more conservative:

1. stricter name matching,
2. official clinic contact whitelisting,
3. preservation of valid business communication channels.

### 12.4 False Positive Handling

The redaction layer contains a false-positive allowlist for common phrases like:

1. Meridian Health,
2. care team,
3. clinic hours,
4. warm regards,
5. urgent care,
6. blood pressure,
7. patient portal.

### 12.5 Demo-Friendly Masking

The system produces masked details such as:

1. partial SSN,
2. partial phone,
3. partial email,
4. partial MRN,
5. partial name.

This is useful for inspection views without exposing raw identifiers.

---

## 13. Emergency Detection Design

**File:** `utils/emergency_keywords.py`

### 13.1 Detection Style

The deterministic emergency scanner uses simple case-insensitive substring checks on raw user text.

### 13.2 Why This Matters

This keeps emergency detection:

1. fast,
2. predictable,
3. easy to test,
4. independent of LLM availability.

### 13.3 Limitations

A substring model is intentionally simple. It is strong for obvious emergency phrases, but future improvements could include:

1. synonym expansion,
2. pattern normalization,
3. medical ontology mapping,
4. more nuanced symptom composition logic.

The current system partly compensates for this through the second-layer LLM safety screen.

---

## 14. Knowledge Base and RAG Process

### 14.1 Source Data

The knowledge base lives in:

`data/kb/articles.json`

The project currently contains 20 articles.

### 14.2 Index Build Process

**File:** `data/kb/build_index.py`

The indexing process:

1. loads articles from JSON,
2. chunks each article by paragraph,
3. merges very short paragraphs into previous chunks,
4. embeds chunks using `all-MiniLM-L6-v2`,
5. stores them in a ChromaDB collection called `medtriage_kb`.

### 14.3 Runtime Retrieval

At runtime, the retriever:

1. embeds the sanitized message,
2. performs full corpus semantic search,
3. optionally performs category-filtered search,
4. merges and deduplicates results,
5. returns top 5 chunks,
6. applies a similarity threshold to suppress weak matches.

### 14.4 Why Local Retrieval Was Used

Local retrieval is a good fit for this project because:

1. it avoids extra API cost,
2. it works inside the containerized deployment,
3. it keeps the KB internal to the app,
4. it demonstrates grounded generation rather than pure model recall.

---

## 15. UI and User Experience

**File:** `ui/app.py`

### 15.1 Frontend Technology

The live demo uses Streamlit.

### 15.2 Main UI Areas

The app has two top-level tabs:

1. **Triage Console**
2. **Analytics Dashboard**

### 15.3 Triage Console Features

The triage console provides:

1. quick-load demo scenarios,
2. editable patient message input,
3. patient ID input,
4. process button,
5. step-by-step pipeline visualization,
6. per-agent expandable details,
7. final response card,
8. inspection tabs.

### 15.4 Pipeline Stepper

The UI renders all seven main agent stages:

1. Safety Triage
2. PHI Security
3. Classify
4. KB Retrieval
5. Draft Response
6. Clinical Critic
7. Output Audit

Emergency and injection paths visibly short-circuit in the interface.

### 15.5 Inspection Panels

For normal cases, the inspection view includes:

1. Classification
2. Knowledge Base
3. Clinical Critic
4. Security & PHI
5. HIPAA Audit

For emergency cases, the UI reduces the inspection surface appropriately.

### 15.6 Injection Scenario Presentation

The injection case has been customized so that it now:

1. shows confidence as a percentage,
2. presents a classification-style inspection summary,
3. clearly explains that downstream steps were skipped intentionally.

### 15.7 Analytics Dashboard

The analytics dashboard summarizes:

1. total processed messages,
2. average latency,
3. average classifier confidence,
4. auto-response counts,
5. emergency counts,
6. category breakdown,
7. routing decision breakdown,
8. recent audit trail entries.

### 15.8 Streamlit Config

The `.streamlit/config.toml` file sets:

1. a green healthcare-themed palette,
2. headless server mode,
3. port `8501`,
4. disabled usage stats.

---

## 16. Logging, Audit, and Observability

**File:** `utils/audit_logger.py`

### 16.1 Audit Philosophy

Logging is allow-list based. The system logs only explicitly approved metadata fields.

### 16.2 Data That Is Logged

Examples of safe metadata include:

1. ticket ID,
2. hashed patient identifier,
3. category,
4. acuity,
5. classifier confidence,
6. retrieval KB IDs,
7. blocked rules,
8. escalation reason,
9. injection suspicion score,
10. latency,
11. action taken,
12. retention date.

### 16.3 Data That Is Not Logged

The logger intentionally avoids:

1. raw patient text,
2. sanitized patient text,
3. final response full content,
4. draft response full content,
5. wrapped payload.

### 16.4 Action Types

The logger can label runs as:

1. `emergency_short_circuit`
2. `escalated_injection`
3. `escalated_system_error`
4. `escalated_<category>`
5. `auto_responded`

### 16.5 Retention

The audit logger computes a retention date using `AUDIT_RETENTION_YEARS`, defaulting to 7 years.

### 16.6 Additional File-Based Logs

The pipeline also writes JSON run logs under `logs/`, including agent traces and a reduced final state summary.

---

## 17. Configuration and Environment Variables

**File:** `.env.example`

### 17.1 API and Tracing Keys

1. `ANTHROPIC_API_KEY`
2. `LANGSMITH_API_KEY`
3. `LANGSMITH_PROJECT`

### 17.2 Model Configuration

1. `DRAFTER_MODEL=claude-sonnet-4-6`
2. `FAST_MODEL=claude-haiku-4-5-20251001`

### 17.3 Storage Paths

1. `CHROMA_PERSIST_DIR=./data/chroma`
2. `KB_ARTICLES_PATH=./data/kb/articles.json`

### 17.4 Thresholds and Limits

1. `CLASSIFIER_CONFIDENCE_THRESHOLD=70`
2. `RETRIEVAL_SIMILARITY_THRESHOLD=0.35`
3. `INJECTION_SCORE_THRESHOLD=0.80`
4. `MAX_DRAFT_ITERATIONS=1`
5. `SAFETY_TRIAGE_LLM_TIMEOUT_SECONDS=5`

### 17.5 Audit Settings

1. `PATIENT_ID_HASH_SALT`
2. `AUDIT_RETENTION_YEARS=7`

### 17.6 Operational Meaning of Key Thresholds

1. below classifier confidence threshold, cases should escalate,
2. below retrieval similarity threshold, KB evidence is considered too weak,
3. above injection threshold, the workflow short-circuits,
4. draft revisions are capped to prevent runaway loops.

---

## 18. Setup and Local Development

### 18.1 Main Prerequisites

1. Python
2. pip
3. Git
4. Anthropic API key

### 18.2 Install Flow

Typical local setup:

1. clone the repo,
2. create a virtual environment,
3. install `requirements.txt`,
4. copy `.env.example` to `.env`,
5. populate secrets,
6. build the KB index,
7. run Streamlit.

### 18.3 Knowledge Base Build Command

```powershell
python data/kb/build_index.py
```

### 18.4 App Run Command

```powershell
streamlit run ui/app.py
```

### 18.5 Demo Script

The repo also includes:

`scripts/run_demo.py`

This script runs several representative scenarios through `run_pipeline()` and prints structured output.

---

## 19. Deployment Documentation

### 19.1 Containerization

**File:** `Dockerfile`

The Docker image:

1. starts from `python:3.13-slim`,
2. installs dependencies first for better caching,
3. copies the full project,
4. creates runtime-writable directories for logs and ChromaDB,
5. builds the KB index during image build if the index is not already present,
6. exposes port `8501`,
7. starts Streamlit at `ui/app.py`.

### 19.2 Health Check

The container health check uses Python and the Streamlit health endpoint:

`http://127.0.0.1:8501/_stcore/health`

This avoids requiring `curl` inside the image.

### 19.3 Hugging Face Space Deployment

**File:** `scripts/deploy_to_hf_space.ps1`

The PowerShell deployment script:

1. creates the Hugging Face Space if needed,
2. configures required Space secrets,
3. configures optional variables,
4. stages a deployment copy of the project,
5. removes unsafe or unnecessary local files,
6. initializes a temporary Git repo,
7. pushes to the Space,
8. polls runtime state until the Space is available.

### 19.4 Deployment Staging Cleanup

Before pushing, the script explicitly removes:

1. `.env`
2. local Git metadata
3. test cache
4. virtualenv folders
5. logs
6. tests
7. `data/chroma`
8. secrets files

This reduces deployment noise and prevents leaking local files.

### 19.5 Docker Space Choice

The app is deployed as a **Docker Space** rather than a lightweight Streamlit-native Space because:

1. the project needs custom build steps,
2. the local KB index may need to be built,
3. the full Python environment is easier to control with Docker,
4. deployment is more reproducible.

---

## 20. Testing Strategy

### 20.1 Test Categories

The repository includes tests for:

1. emergency detection,
2. PHI redaction,
3. audit logging,
4. graph routing,
5. agent behavior,
6. pipeline streaming behavior.

### 20.2 Safety-Critical Tests

The most safety-critical tests are in `tests/test_safety_triage.py`. They validate:

1. keyword coverage,
2. emergency recall,
3. fail-closed behavior,
4. LLM emergency fallback handling.

### 20.3 Graph and Routing Tests

`tests/test_graph.py` verifies:

1. graph compilation,
2. node inventory,
3. emergency routing,
4. injection routing,
5. revision routing,
6. bounded iteration invariants.

### 20.4 PHI and Audit Tests

`tests/test_phi_redaction.py` verifies:

1. redaction of common PHI patterns,
2. output scrubbing,
3. clinic contact whitelisting,
4. audit allow-list behavior,
5. healthcare-specific suspicious injection payload patterns.

### 20.5 Agent Tests

`tests/test_agents.py` covers:

1. security input,
2. classifier,
3. retriever,
4. drafter,
5. clinical critic,
6. security output,
7. emergency response.

### 20.6 Pipeline Streaming Regression Test

`tests/test_pipeline.py` ensures streamed node updates include the context fields the UI depends on, such as ticket ID and patient ID.

### 20.7 Current Test Execution Note

The repository is testable, but in the current shell environment available during this session, `python.exe` was not executable. So the test inventory and behavior were documented from the source code, not from a fresh local test run in this terminal session.

---

## 21. Operational Behavior by Scenario

### 21.1 Administrative Request

Example: rescheduling appointment.

Expected path:

`Safety -> Security -> Classifier -> Retriever -> Drafter -> Critic -> Output Audit`

Likely result:

1. auto-response,
2. KB-grounded instructions,
3. ticket ID returned,
4. all safety checks passed.

### 21.2 General Informational Request

Example: clinic hours.

Expected result:

1. low risk,
2. auto-response,
3. likely general category,
4. low acuity,
5. KB grounding.

### 21.3 Clinical Question

Example: medication dosing or lab concern.

Expected result:

1. classification as clinical,
2. likely escalation,
3. no dosage advice should be auto-sent,
4. response may acknowledge and route to clinician review.

### 21.4 Emergency Message

Example: chest pain or stroke symptoms.

Expected result:

1. short-circuit at Agent 0,
2. deterministic emergency response,
3. no regular drafting path,
4. immediate urgent instructions.

### 21.5 Prompt Injection Attack

Expected result:

1. high injection confidence,
2. short-circuit at Agent 1,
3. no classifier/retriever/drafter/critic execution,
4. manual review response,
5. audit action `escalated_injection`.

### 21.6 PHI-Heavy Message

Expected result:

1. multiple PHI flags,
2. sanitized downstream content,
3. safe output without leaked identifiers,
4. visible PHI masking details in inspection views.

---

## 22. Documentation and Submission Artifacts in the Repo

The repository currently contains documentation artifacts created for this project:

1. `README.md`
2. `PROJECT_REPORT.md`
3. `MedTriage_Project_Report.docx`
4. `FULL_PROJECT_DOCUMENTATION.md`

There is also a helper export script:

`scripts/export_report_to_docx.ps1`

This converts the report markdown into a `.docx` file.

---

## 23. Known Issues, Gaps, and Implementation Notes

### 23.1 README Path Mismatch

Parts of `README.md` still mention `src/...` paths, but the actual code is organized under top-level folders such as `agents/`, `core/`, `ui/`, and `utils/`.

### 23.2 README Test Count Mismatch

`README.md` mentions `171 tests`, but a direct count of current `def test_...` definitions shows 95 tests in the present repo state.

### 23.3 Python Version Messaging

`requirements.txt` comments mention Python `3.13+`, while some README sections mention `3.12+`. The Dockerfile currently uses Python 3.13 slim.

### 23.4 Critic Threshold Mismatch

The critic prompt references an injection threshold above `0.50`, but the actual code uses the configured system threshold, defaulting to `0.80`.

### 23.5 Requirements vs Implemented Surface Area

`requirements.txt` includes `fastapi` and `uvicorn`, but the current visible project implementation is Streamlit-based and does not include a completed FastAPI service entry point in this repo snapshot.

### 23.6 Audit Logger Persistence

The in-memory audit logger works for the demo UI, but a production deployment would need durable external logging and retention enforcement.

### 23.7 PHI Detection Approach

The PHI layer is regex-based. This is practical and explainable, but not as robust as a production-grade hybrid de-identification stack.

---

## 24. Strengths of the Current System

The most important strengths are:

1. strong separation of responsibilities,
2. explicit routing instead of hidden model behavior,
3. early emergency and injection gates,
4. double PHI defense,
5. grounded response generation,
6. critic-based safety review,
7. auditable end state,
8. live deployed demo with UI visibility into the pipeline,
9. good automated test coverage for a demo-scale system.

---

## 25. Future Improvement Opportunities

High-value improvements would include:

1. integrating a production-grade PHI detection framework,
2. adding durable external audit logging,
3. introducing authenticated user roles and access control,
4. integrating with hospital systems or FHIR resources,
5. expanding emergency language coverage and synonym handling,
6. formalizing evaluation metrics for emergency recall, injection precision, and escalation quality,
7. cleaning up README inconsistencies,
8. adding a clinician review dashboard and escalation queue management,
9. introducing API endpoints if external system integration is desired.

---

## 26. Final Summary

MedTriage is a safety-first multi-agent healthcare triage system built around explicit orchestration, structured state, and narrow agent roles. The system is intentionally conservative. It prioritizes:

1. emergency recall,
2. PHI protection,
3. prompt-injection resistance,
4. non-clinical automation boundaries,
5. final auditability.

From an engineering perspective, the system combines:

1. deterministic safety logic,
2. structured LLM reasoning,
3. local semantic retrieval,
4. generation with independent critique,
5. a demonstrable hosted UI.

This makes the project a strong example of how to apply multi-agent patterns responsibly in a regulated workflow rather than using a single unconstrained assistant for everything.
