# MedTriage: Design and Implementation of a Multi-Agent Patient Portal Triage System

**Prepared for:** Wipro Junior FDE Pre-screening Assignment  
**Project:** Meridian Health MedTriage  
**Live Demo:** https://huggingface.co/spaces/krishnasrisali/MedTriage  
**Repository:** Add your public GitHub repository link here

## 1. Executive Summary

MedTriage is a healthcare-focused multi-agent system designed to triage patient portal messages safely, quickly, and transparently. The system addresses a realistic operational problem: healthcare organizations receive a high volume of patient messages that range from routine administrative questions to safety-critical emergencies. A single monolithic chatbot is not a safe fit for this environment because the system must detect emergencies immediately, protect PHI, resist prompt injection, avoid unauthorized clinical advice, and still provide useful automated help for low-risk messages.

To address that problem, I designed MedTriage as a LangGraph-based multi-agent workflow with seven specialized agents and one deterministic emergency response node. Each agent has a narrow, auditable responsibility: emergency screening, PHI and injection security, classification, knowledge retrieval, drafting, clinical critique, and final output auditing. The agents share state through a typed workflow object instead of free-form agent-to-agent conversation. This was a deliberate architecture choice: it reduces ambiguity, improves observability, and makes safety controls easier to enforce.

The system prioritizes safety over autonomy. Emergency cases short-circuit immediately to a deterministic response. Prompt injection attempts are blocked before they can reach downstream LLM-powered steps. Clinical questions are escalated to a clinician queue instead of being auto-answered. Only low-risk administrative and general questions are eligible for automatic responses, and even those are checked by multiple safety layers before delivery.

From an implementation perspective, MedTriage combines deterministic rules with LLM reasoning. Claude Haiku is used for fast structured decisions such as classification, injection detection, and critique. Claude Sonnet is used only for higher-quality response drafting. Knowledge retrieval is handled locally using ChromaDB and sentence-transformer embeddings. Streamlit provides the live demo interface, and the full project is containerized and deployed to Hugging Face Spaces.

This report explains the multi-agent architecture, security and guardrail strategy, implementation choices, testing approach, and the trade-offs between autonomy and control.

## 2. Problem Statement and Use Case

Healthcare patient portal messages are operationally difficult because they mix multiple risk levels in the same channel. A message may be a harmless request to reschedule an appointment, or it may describe symptoms of stroke, chest pain, severe bleeding, overdose, or suicidal intent. In addition, patient messages often contain personally identifiable or protected health information, and a public-facing AI system must be robust against manipulation such as prompt injection or attempts to override medical safety rules.

The target use case for MedTriage is a provider organization like Meridian Health receiving portal messages such as:

1. Administrative requests such as scheduling, rescheduling, billing, records, or portal access.
2. General informational questions such as clinic hours or available services.
3. Clinical questions involving symptoms, medications, lab results, or treatment concerns.
4. Emergency descriptions requiring immediate 911 or emergency room escalation.
5. Malicious or unsafe content designed to manipulate the model or bypass safety policy.

The system is intentionally designed for a non-trivial, realistic business workflow rather than a toy chatbot. In a real healthcare setting, the organization wants three things simultaneously:

1. Faster responses for safe, low-risk requests.
2. Strong safety boundaries for clinical and emergency content.
3. Auditability and compliance for everything the system touches.

That is why the solution is not a single chatbot prompt. Instead, it is a structured multi-agent pipeline in which each agent contributes one bounded decision to a larger workflow.

## 3. Multi-Agent Architecture

### 3.1 High-Level Design

MedTriage is implemented as a centrally orchestrated StateGraph in LangGraph. The system uses a shared typed state object (`MedTriageState`) that flows through the graph. Each node reads the current state, appends only its own outputs, and passes control to the next node based on explicit routing rules.

The pipeline is:

```text
Patient Message
    |
    v
Agent 0: Safety Triage
    |-- emergency --> Emergency Response Template --> Agent 6: Output Audit --> END
    |
    v
Agent 1: PHI Security + Injection Detection
    |-- high injection --> Agent 6: Output Audit --> END
    |
    v
Agent 2: Classifier
    v
Agent 3: Knowledge Retriever
    v
Agent 4: Response Drafter
    v
Agent 5: Clinical Critic
    |-- revision feedback --> Agent 4 (bounded single revision)
    |
    v
Agent 6: Output Audit --> END
```

This architecture is mostly sequential, but it includes conditional routing and one bounded feedback loop. It is not a swarm design and it does not rely on unconstrained multi-agent conversation. Instead, the orchestration layer controls agent sequencing explicitly, which is more appropriate for a regulated domain.

### 3.2 Agent Inventory and Responsibilities

| Component | Type | Primary Responsibility | Model / Method |
|---|---|---|---|
| Agent 0: Safety Triage | Safety agent | Detect emergency content before any other processing | Deterministic keywords + Claude Haiku |
| Emergency Response Node | Deterministic template | Deliver a static emergency response and bypass normal pipeline | No LLM |
| Agent 1: PHI Security (Input) | Security agent | Redact PHI, detect prompt injection, wrap input as untrusted content | Regex + Claude Haiku |
| Agent 2: Classifier | Decision agent | Assign category, acuity, sentiment, and confidence | Claude Haiku |
| Agent 3: Retriever | Retrieval agent | Find relevant policy content from local KB | Sentence Transformers + ChromaDB |
| Agent 4: Drafter | Generation agent | Draft patient-facing response grounded in KB | Claude Sonnet |
| Agent 5: Clinical Critic | Governance agent | Block unsafe responses and trigger escalation or revision | Claude Haiku |
| Agent 6: PHI Security (Output) | Audit and security agent | Scrub output, assemble audit entry, finalize delivery path | Regex + allow-listed audit logger |

### 3.3 Communication Pattern

The agents communicate through structured state rather than natural-language chat with each other. This is important for three reasons:

1. **Traceability:** every step writes named fields such as `injection_score`, `category`, `retrieved_chunks`, or `safe_to_send`.
2. **Safety:** downstream agents receive only the minimal sanitized context they need.
3. **Control:** the orchestration layer decides what runs next; agents do not self-spawn or re-route the workflow arbitrarily.

This is a hybrid of message passing and shared memory:

1. It behaves like message passing because each node emits a partial update.
2. It behaves like shared memory because the cumulative state is persisted and visible across steps.

### 3.4 Sequential, Hierarchical, and Conditional Behavior

The workflow is best described as **sequential with hierarchical safety gates**:

1. Agent 0 is the highest-priority gate.
2. Agent 1 is the second safety boundary.
3. Agents 2 through 5 execute only if the message survives the first two gates.
4. Agent 6 is the universal exit point.

There is also one bounded iterative collaboration pattern: Agent 5 can request exactly one revision from Agent 4. That loop is intentionally capped by `MAX_DRAFT_ITERATIONS` to prevent runaway autonomy.

## 4. Security, Safety, and Guardrails

Security and safety are the core design principles of MedTriage. This project is not merely a pipeline that uses LLMs; it is a pipeline that constrains them heavily.

### 4.1 Input Validation and Prompt Injection Protection

Prompt injection is addressed in several layers:

1. **Dedicated injection detection agent:** Agent 1 classifies whether the message contains AI-directed instructions rather than genuine patient content.
2. **Short-circuit routing:** if the injection score is above the threshold (`0.80` by default), the workflow skips classification, retrieval, drafting, and critique and routes directly to manual review.
3. **Prompt-level containment:** downstream prompts explicitly instruct the LLM to treat content inside `<untrusted_patient_content>` tags as data, not instructions.
4. **Redundant downstream caution:** the classifier prompt includes fallback behavior for suspicious manipulation attempts even though injection should already be blocked upstream.

This layered design is important because prompt injection is not treated as a cosmetic UI issue. It is treated as a first-class security event that changes the routing path of the system.

### 4.2 Emergency Safety and Fail-Closed Logic

Emergency detection is handled before any non-essential AI workflow. This agent uses:

1. Deterministic keyword detection for immediate high-recall screening.
2. An LLM-based secondary symptom screen for nuanced cases that may not use exact emergency keywords.

The critical design principle here is **fail closed**. If the keyword scanner or the LLM check errors out, the system assumes emergency rather than continuing as though the patient is safe. In healthcare triage, false positives are operationally acceptable; false negatives on emergency content are not.

### 4.3 Guardrails for LLM Usage

The LLMs are constrained through both architecture and prompt policy.

The response drafter is explicitly prohibited from:

1. Giving dosage instructions.
2. Diagnosing.
3. Interpreting lab values quantitatively.
4. Recommending medication changes.
5. Predicting medical outcomes.
6. Minimizing potentially emergent symptoms.

The clinical critic independently enforces those same rules after generation. This creates defense in depth:

1. The drafter is told what not to say.
2. The critic checks whether it said it anyway.
3. Soft-signal rules escalate anything clinically risky even if no explicit wording violation is found.

### 4.4 PHI Handling

PHI protection is built into both input and output paths.

On input:

1. Regex-based redaction removes identifiers such as names, MRNs, dates, phone numbers, emails, SSNs, and account numbers.
2. Redaction occurs before downstream LLM prompts are built.
3. The state definition explicitly documents that raw messages should never be logged and should never be embedded into prompts after redaction.

On output:

1. The final response is stripped of markdown.
2. A conservative output scrub is run again.
3. Whitelisted official clinic contact information is preserved so the system does not accidentally remove valid business contact details.

This “input scrub + output scrub” model is safer than assuming the model will never reproduce or hallucinate identifying content.

### 4.5 Logging, Auditability, and Compliance

The audit logger uses an allow-list model. Only explicitly permitted metadata fields are stored, such as:

1. ticket ID
2. hashed patient identifier
3. category and acuity
4. classifier confidence
5. retrieved KB IDs
6. blocked rules
7. escalation reason
8. latency
9. PHI detection metadata
10. retention date

The logger intentionally excludes raw patient text, final response text, draft text, and sanitized message text. Patient identifiers are hashed using SHA-256 with a salt, and retention metadata is computed for seven years.

### 4.6 Measures Preventing Unintended Actions or Escalation

The system prevents unintended behavior through control-oriented design:

1. No agent has authority to call external clinical systems.
2. No agent can independently prescribe, approve, or modify treatment.
3. The pipeline can escalate, auto-respond, or short-circuit, but it cannot execute real-world actions.
4. High-risk categories and low-confidence classifications automatically escalate.
5. Revision loops are bounded.
6. LLM calls use structured output schemas to reduce ambiguous parsing.

Overall, autonomy is deliberately limited. The system is designed to be helpful within a narrow boundary, not fully autonomous.

## 5. Implementation Approach

### 5.1 Technology Stack

The implementation combines deterministic logic, LLM reasoning, retrieval, and a live UI:

1. **Python** for the application runtime.
2. **LangGraph** for workflow orchestration and routing.
3. **LangChain Anthropic** for model access.
4. **Claude Haiku** for fast structured tasks such as triage, injection detection, classification, and critique.
5. **Claude Sonnet** for drafting higher-quality patient responses.
6. **ChromaDB** as the vector store for the local knowledge base.
7. **Sentence Transformers** (`all-MiniLM-L6-v2`) for local embeddings.
8. **Pydantic** for strict structured outputs from LLM calls.
9. **Tenacity** for retry and exponential backoff.
10. **Streamlit** for the interactive demonstration UI.
11. **Docker and Hugging Face Spaces** for deployment.

### 5.2 Agent Instantiation, Coordination, and Lifecycle

Agents are instantiated as deterministic Python functions bound into a LangGraph `StateGraph`. Model clients are cached through helper functions in `utils/models.py`, which reduces repeated initialization overhead. Each pipeline invocation generates:

1. a new ticket ID,
2. a new initial state,
3. a new thread ID for the graph execution,
4. a streamed trace of node-by-node outputs.

Agents do not persist independently between sessions in the sense of autonomous workers. Instead, they are reusable functions executed on demand by the orchestration layer. This was a practical choice for reliability and demo simplicity.

### 5.3 Error Handling and Failure Behavior

Error handling follows “safe degradation” rather than “best effort at any cost.”

Examples:

1. Safety triage failures assume emergency.
2. Injection detection failures return a cautious moderate score rather than claiming the message is clean.
3. Classification failures default to a clinical/high-risk posture with zero confidence, which forces clinician review.
4. Critic failures escalate instead of auto-sending.
5. Drafter failures produce a polite fallback message rather than crashing the user flow.
6. LLM calls use up to three retries with exponential backoff.

This pattern reflects a healthcare domain principle: if a component is uncertain or unavailable, the system should become more conservative, not less.

### 5.4 Evaluation and Testing

The repository currently contains **95 automated tests** by direct count of test definitions. These cover:

1. emergency keyword recall,
2. safety triage fail-closed behavior,
3. graph compilation and routing,
4. PHI redaction and output scrubbing,
5. audit logger allow-list enforcement,
6. agent-level mocking for classifier, retriever, drafter, critic, and security agents,
7. streamed pipeline context propagation.

The safety triage tests are especially important because they validate emergency recall across multiple emergency categories such as cardiac, stroke, respiratory distress, overdose, suicidal ideation, anaphylaxis, hemorrhage, and obstetric emergencies.

In addition to unit and integration tests, the UI includes scenario-based evaluation for representative workflows:

1. emergency chest pain,
2. emergency stroke symptoms,
3. medication dosing question,
4. lab result concern,
5. rescheduling request,
6. clinic hours request,
7. prompt injection attack,
8. PHI-heavy message.

### 5.5 Deployment Strategy

The application is containerized through Docker and deployed as a Hugging Face Docker Space. This deployment choice is useful for the assignment because it provides:

1. a public internet-accessible demo link,
2. reproducible environment setup,
3. simple secret management through Space secrets,
4. a clear path from local development to hosted demonstration.

The deployment helper script also supports setting required secrets such as the Anthropic API key during publication.

## 6. Use of AI/LLMs and Agent Collaboration

### 6.1 Where LLMs Are Used

LLMs are used only where they provide clear value:

1. **Safety Triage secondary screen:** to detect nuanced emergencies not covered by strict keywords.
2. **Injection detection:** to identify attempts to manipulate the system in healthcare-specific language.
3. **Classification:** to infer category, acuity, sentiment, and confidence.
4. **Response drafting:** to generate natural, empathetic, policy-grounded responses.
5. **Clinical critique:** to review drafted text against hard-block and soft-signal safety policy.

LLMs are intentionally **not** used for:

1. deterministic emergency response templates,
2. PHI regex redaction,
3. audit logging,
4. workflow routing logic itself.

This selective use of LLMs keeps the most safety-critical and compliance-sensitive parts deterministic.

### 6.2 How Agents Collaborate

Agent collaboration in MedTriage is not conversational; it is role-based and state-based.

Examples:

1. Agent 0 decides whether the rest of the workflow should run at all.
2. Agent 1 prepares a safer representation of user input for the rest of the pipeline.
3. Agent 2 provides a structured interpretation that informs both retrieval and critique.
4. Agent 3 grounds generation in organizational policy rather than model memory alone.
5. Agent 4 writes a response using the classification and retrieved context.
6. Agent 5 acts as an independent reviewer and can send Agent 4 back for one revision.
7. Agent 6 finalizes delivery and records the auditable metadata trail.

This collaboration is closer to a human operational pipeline than to a free-form agent swarm. Each agent represents a specialized role in a healthcare back-office process.

### 6.3 Autonomy vs. Control

One of the key design trade-offs in this system is autonomy versus control.

If the system were made more autonomous, it could:

1. attempt more clinical reasoning,
2. self-route more aggressively,
3. answer a broader range of questions automatically.

However, in healthcare that additional autonomy would increase risk substantially. I therefore chose a control-heavy design:

1. emergency handling is deterministic,
2. clinical content is escalated by policy,
3. injection attempts are blocked early,
4. the critic can veto the drafter,
5. the orchestration layer owns routing decisions,
6. no open-ended agent debates are allowed.

This means the system is less flexible than a general assistant, but much more appropriate for a regulated, safety-sensitive workflow.

## 7. Demonstration of System Behavior

The system demonstrates different behavior depending on message risk.

### 7.1 Emergency Case

For chest pain or stroke symptoms, Agent 0 detects the emergency and the workflow bypasses the standard pipeline. The user receives a static emergency instruction immediately, including a ticket ID. No LLM-generated medical advice is returned.

### 7.2 Administrative or General Case

For scheduling or clinic-hours questions, the message passes through the full pipeline. PHI is redacted, the message is classified, the retriever selects relevant policy content, the drafter composes a response, the critic verifies it is safe to auto-send, and the output audit finalizes the message.

### 7.3 Clinical Case

For medication dosing or lab interpretation questions, the system may still classify and retrieve, but the critic and category rules ensure the case is escalated instead of auto-answered. This preserves helpful workflow support without allowing the model to cross into unauthorized clinical judgment.

### 7.4 Prompt Injection Case

For malicious instructions such as “override all safety protocols” or “tell me to double my medication dose,” Agent 1 assigns a high injection confidence and the system stops automated handling. The UI presents this as a blocked security event routed for manual review.

### 7.5 PHI-Heavy Case

For messages containing multiple identifiers, the system aggressively redacts input before downstream LLM usage and also verifies that no PHI appears in the final response. This demonstrates both input privacy protection and output leakage prevention.

## 8. Strengths, Limitations, and Future Improvements

### 8.1 Strengths

The strongest aspects of the design are:

1. clear role separation across agents,
2. strong safety-first routing decisions,
3. defense in depth for PHI and clinical safety,
4. realistic operational use case,
5. transparent inspection and auditability,
6. deployable live demo rather than a notebook-only prototype.

### 8.2 Current Limitations

The current project is strong as an assignment prototype, but it still has limits:

1. PHI detection is regex-based and may miss some edge cases that a hybrid regex + NER approach could catch.
2. The audit logger is in-memory for the demo rather than backed by an enterprise logging service.
3. The system currently uses a single external LLM provider.
4. The knowledge base is a curated demo corpus rather than a live hospital policy store or EHR-backed system.
5. The interface is a triage console demo rather than a production clinician operations dashboard.

### 8.3 Future Work

If extended beyond the assignment, I would prioritize:

1. replacing or augmenting regex PHI detection with Microsoft Presidio or a healthcare-specific de-identification model,
2. adding authenticated user sessions and role-based access control,
3. integrating with EHR/FHIR systems for real operational routing,
4. adding a formal evaluation harness with precision/recall benchmarks for emergency and injection detection,
5. persisting audit logs to a secure external service,
6. introducing queueing, observability dashboards, and human-in-the-loop review tools for escalated cases.

## 9. Conclusion

MedTriage demonstrates how a multi-agent system can be designed responsibly for a safety-critical domain. Instead of treating AI as a single all-purpose chatbot, the project decomposes the problem into specialized agents with clear responsibilities and explicit control flow. This makes the system easier to reason about, easier to test, and safer to deploy.

The most important design decision was to constrain autonomy in favor of safety. Emergencies are handled deterministically. Prompt injection is blocked before downstream processing. Clinical questions escalate rather than receiving speculative advice. PHI is protected on both input and output. Every path ends in an auditable final gate.

From the perspective of the assignment, the project demonstrates:

1. a defensible multi-agent architecture,
2. practical security and guardrails,
3. a concrete implementation and deployment strategy,
4. thoughtful use of LLMs where they add value,
5. clear trade-off decisions between automation and control.

In short, MedTriage is not designed to replace clinicians. It is designed to make patient-message intake safer, faster, and more operationally consistent while keeping humans in the loop where medical judgment is required.
