# MedTriage Architecture Diagram

This file contains the architecture diagrams for the full MedTriage project.

## 1. Full System Architecture

```mermaid
flowchart TB
    user[Patient / Demo User]
    browser[Browser]
    hf[Hugging Face Docker Space]
    ui[Streamlit UI<br/>ui/app.py<br/>Triage Console + Analytics]
    pipeline[Pipeline Runner<br/>core/pipeline.py]
    graph[LangGraph Orchestrator<br/>core/graph.py]
    state[Shared State<br/>core/state.py<br/>MedTriageState]

    user --> browser --> hf --> ui
    ui --> pipeline
    pipeline --> graph
    graph <--> state

    subgraph mainflow[Agent Workflow]
        a0[Agent 0<br/>Safety Triage]
        er[Emergency Response<br/>Deterministic Template]
        a1[Agent 1<br/>PHI Security Input]
        a2[Agent 2<br/>Classifier]
        a3[Agent 3<br/>Retriever]
        a4[Agent 4<br/>Drafter]
        a5[Agent 5<br/>Clinical Critic]
        a6[Agent 6<br/>Security Output + Audit]
    end

    graph --> a0
    a0 -->|Emergency| er
    er --> a6
    a0 -->|Normal flow| a1
    a1 -->|High injection| a6
    a1 -->|Safe| a2
    a2 --> a3
    a3 --> a4
    a4 --> a5
    a5 -->|Revision feedback<br/>max 1 loop| a4
    a5 -->|Approved or Escalated| a6

    final1[Emergency Response]
    final2[Auto-Response]
    final3[Clinician Queue]
    final4[Blocked Injection Review]
    audit[HIPAA Audit Log + Logs]

    a6 --> final1
    a6 --> final2
    a6 --> final3
    a6 --> final4
    a6 --> audit

    subgraph support[Supporting Components]
        prompts[Prompts<br/>prompts/*.md]
        models[Model Wrappers<br/>utils/models.py]
        redact[PHI Redaction<br/>utils/phi_redaction.py]
        emergencykw[Emergency Keywords<br/>utils/emergency_keywords.py]
        logger[Audit Logger<br/>utils/audit_logger.py]
        kbjson[KB Articles<br/>data/kb/articles.json]
        buildkb[KB Index Builder<br/>data/kb/build_index.py]
        chroma[ChromaDB Index<br/>data/chroma]
        tests[Automated Tests<br/>tests/*.py]
    end

    prompts --> a0
    prompts --> a1
    prompts --> a2
    prompts --> a4
    prompts --> a5

    models --> a0
    models --> a1
    models --> a2
    models --> a4
    models --> a5

    redact --> a1
    redact --> a6
    emergencykw --> a0
    logger --> a6

    kbjson --> buildkb --> chroma --> a3
    tests -. validate .-> pipeline
    tests -. validate .-> graph
    tests -. validate .-> a0
    tests -. validate .-> a1
    tests -. validate .-> a6

    classDef agent fill:#e8f4ef,stroke:#0B6E4F,stroke-width:2px,color:#143d30;
    classDef safety fill:#fff4e5,stroke:#c47c00,stroke-width:2px,color:#5b3a00;
    classDef danger fill:#fde8e8,stroke:#dc3545,stroke-width:2px,color:#7a1020;
    classDef infra fill:#eef3ff,stroke:#5578d1,stroke-width:1.5px,color:#1e3470;
    classDef output fill:#f3f0ff,stroke:#6f42c1,stroke-width:1.5px,color:#43226f;

    class a0,a1,a2,a3,a4,a5,a6 agent;
    class er safety;
    class final1,final2,final3,final4,audit output;
    class user,browser,hf,ui,pipeline,graph,state,prompts,models,redact,emergencykw,logger,kbjson,buildkb,chroma,tests infra;
```

## 2. Detailed Processing Pipeline

```mermaid
flowchart LR
    in[Incoming Patient Message<br/>raw_message + patient_id] --> s0[Agent 0: Safety Triage]

    s0 -->|Keyword hit or LLM emergency detection| em[Emergency Template]
    s0 -->|No emergency| s1[Agent 1: PHI Redaction + Injection Detection]

    s1 -->|Injection score > threshold| out[Agent 6: Output Scrub + Audit]
    s1 -->|Allowed| c[Agent 2: Classification<br/>category + acuity + sentiment + confidence]

    c --> r[Agent 3: Retrieval<br/>top KB chunks from ChromaDB]
    r --> d[Agent 4: Draft Response<br/>Claude Sonnet]
    d --> cr[Agent 5: Clinical Critic<br/>policy + soft-signal review]

    cr -->|Fixable issue and revision budget left| d
    cr -->|Approved or escalate| out
    em --> out

    out --> done1[Emergency short-circuit]
    out --> done2[Auto-response delivered]
    out --> done3[Escalated to clinician queue]
    out --> done4[Blocked for injection / security review]
```

## 3. Supporting Data and Control Paths

```mermaid
flowchart LR
    subgraph llm[LLM Layer]
        fast[Claude Haiku<br/>triage / injection / classify / critic]
        draft[Claude Sonnet<br/>response drafting]
    end

    subgraph knowledge[Knowledge Layer]
        articles[articles.json]
        builder[build_index.py]
        vectordb[ChromaDB]
    end

    subgraph guardrails[Guardrails]
        keywords[Emergency keyword scanner]
        phi[PHI redaction + output scrub]
        prompts[Role-specific prompts]
        thresholds[Config thresholds<br/>confidence / retrieval / injection / revision]
    end

    subgraph observability[Observability]
        memlog[In-memory audit logger]
        jsonlog[Run logs in logs/*.json]
        analytics[Analytics dashboard]
    end

    articles --> builder --> vectordb
    keywords --> thresholds
    phi --> thresholds
    prompts --> fast
    prompts --> draft
    fast --> memlog
    draft --> memlog
    memlog --> analytics
    memlog --> jsonlog
```

## 4. Reading Guide

Use the first diagram when you want the full project picture.

Use the second diagram when you want to explain the exact runtime path of a message.

Use the third diagram when you want to explain where the models, KB, guardrails, and logging fit around the main pipeline.
