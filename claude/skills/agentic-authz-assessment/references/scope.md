# Scope mode | Interview guide

Use this when the team has no access to the client's systems yet and wants to scope a project by talking it through. The interview ends in the same four artifacts as an assessment (rubric section 8), with every finding graded Asserted, Unknown, or Open decision, so the result is provisional. Its last product is a list of evidence to request once access arrives. That list turns the interview into the first work of an assessment.

## How to run the interview

- **Go in this order:** orientation, risk, defeaters, identity, clamp, cross-cutting. Identity comes before clamp because the clamp depends on it, and risk comes early because it decides which surfaces deserve the most questions.
- **Ask one block at a time,** in plain language. Do not use the rubric's labels in the question. Record the criterion ID beside the answer.
- **Probe vague answers.** "We use OAuth" or "we have RBAC" is not a level. Ask for the observable detail in the *Probe* column: what is in the token, where the check runs, which account the connection uses.
- **Grade each answer as the rubric defines.** A claim is Asserted, graded at the level claimed. "We don't know" is Unknown, graded L0, with the question that would settle it. Do not upgrade an answer because the person sounds sure.
- **Name a contact.** When the team cannot answer, ask who at the client can, and record that role beside the question.
- **Separate unknown from undecided.** If the team has not yet decided how something will work (how the agent connects, where it runs), record an open decision, not an unknown, and name who decides.
- **Keep a running ledger** with one identity block per identity path (and a map of which surfaces accept which), one row per surface and criterion, and one X1 row per agent: level, grade, the answer in a few words, and the evidence to request. Show it at the end of each block so the team can correct it.
- **Do not ask a question the team has already answered,** including in earlier blocks.

## Block 0. Orientation

Ask first, then use the answers to scope every later block.

| Ask | Why |
|---|---|
| What will the agents do, and for whom? Which users will delegate to them? | Sets the task, the user population, and which surfaces matter. |
| Which systems, APIs, and data stores will the agents reach? List each one. | The surface inventory. Every later question is asked per surface. |
| For each agent: what tools does it have, what does it read, and where can it send output (email, web, tickets, webhooks)? | Sets the untrusted-content modifier (rubric section 7) and feeds X1. |
| For each agent: does it read content that outsiders can influence: inbound email, support tickets, web pages, uploads, third-party data, or stored records and notes that were built from them? | The modifier raises the effective tier one step for that agent. Ask it once per agent, because outsider content often arrives through stored data. |
| For each agent, which of those systems does it reach, and through which tool? | Builds the agent-to-surface map. The effective tier is set per agent per surface. A chat channel can be both a surface and the means of approval (X3). |
| Does any surface serve more than one customer or tenant? Which ones? | Marks the surfaces that need T1 (Block 4) and sets the Reach factor. |
| Do any contracts, data-processing agreements, or policies limit which customer data agents may process or send to an outside model provider? Who would know? | A precondition outside the rubric. Record it as an open question for a named contact. Do not grade it. |

## Block 1. Risk, per surface

Grade the three factors in rubric section 7. Ask each in the client's terms.

| Factor | Ask | Probe |
|---|---|---|
| Data sensitivity | What is the most sensitive data on this surface? | Regulated, financial, health, credentials, secrets, or customer data? Anything a breach would have to be reported for? |
| Action impact | What is the worst thing an agent could do here with write access? Can it be undone? | Money moved, records deleted, permissions changed, messages sent to other people? |
| Reach | If an agent exceeded a user's permissions here, whose data could it touch? | One user, one team, one tenant, or many tenants? Any administrative scope? |

Set the base tier and, with Block 0, the effective tier. An unanswered factor counts as High.

## Block 2. Defeaters, per surface

Ask these before the capability questions. A defeater changes the plan more than any level does.

| Check | Ask | Evidence to request |
|---|---|---|
| Shared or elevated credential | Which account would the agent connect as? Is it shared with people or other services? Is it an administrator? Can it reuse a user's long-lived token? | Service account inventory, role grants, token lifetimes. |
| Secret in reach | Where would the agent run, and what can it read there: environment variables, configuration files, a metadata service, a repository? | Deployment configuration, secrets handling, the runtime environment. |
| Bypass path | Is there any way to reach this data or action without going through the application's checks: a direct database connection, a pre-signed or shared link to storage, an internal admin API, a legacy endpoint? | Network diagram, database access list, API gateway routes, how storage links are generated. |
| Fail-open decision | What does the permission check do when it errors, times out, or lacks data? | Check code, timeout settings, an outage history. |
| Caller-asserted identity | Does the surface accept a user or role identifier that the caller supplies, such as a header or parameter, and trust it? | The inbound request handling and a sample request. |
| Confused deputy | Does any service act for the agent using its own broader authority, without passing along who asked? | Service-to-service call paths and credentials. |

Record each as present, absent, conditional, or unknown. A conditional defeater depends on a choice the team has not yet made (how the agent connects, where it runs); record the condition, and treat it as present until the choice removes it. For absent, record what the team examined. An unanswered check stays an open question.

## Block 3. Identity track

First ask how callers identify themselves to the client's systems today, and list every way: user tokens from the identity provider, API keys, service accounts or database roles that background jobs use, headers that a gateway or proxy sets, integration credentials. Ask which of them an agent could use, and which surfaces accept each. Then ask I1 to I5 once for each path an agent could use, not once per surface. Ask I3 and O1 together: both ask what the identity provider supports, and the answers overlap.

| ID | Ask | Probe if vague | Evidence to request |
|---|---|---|---|
| I1 | How would a system tell an agent's request from a person's, or from another service's? | Does the agent have its own account or client registration? One per agent, per run, or per task? Could it obtain a credential without any agent marker? | Identity provider configuration, client registrations, service account inventory. |
| I2 | When an agent acts for a user, how would the receiving system learn both who the agent is and who the user is? | Is the user ID in a signed token, an unsigned header, or implied by a session? | Token samples, inbound request handling. |
| I3 | What do credentials look like today, and who issues them? | JWTs, opaque sessions, static API keys? Can the identity provider add custom claims or exchange one token for another? Could we run our own exchange service that verifiers would trust? | Token samples, provider documentation, the JWKS endpoint, supported grant types. |
| I4 | Does every service verify identity the same way? | A gateway only, or each service? What happens to forwarded headers? Is trust based on network position anywhere? | Gateway and middleware code, service entry points. |
| I5 | If an agent did something wrong last Tuesday, could you reconstruct what it did, for whom, and in which task? | Do logs record the actor or only the user? Are correlation IDs passed between systems? For how long are logs kept? | Log schema, retention policy, a sample trace. |
| O1 | Which OAuth or OIDC flows does the identity provider support? | Authorization code with PKCE, token exchange, resource indicators, delegation-aware consent, step-up? Or no OAuth at all? | Provider documentation and configuration. |

## Block 4. Clamp track

Ask only after Block 3. If I1 or I2 grades below L2 on the weakest identity path an agent could use on a surface, that surface's clamp class is None for now, and the questions below still shape the plan.

| ID | Ask | Probe if vague | Evidence to request |
|---|---|---|---|
| C1 | How does the system decide what a user may do, and where does that logic live? | Scattered through handlers, roles with exceptions in code, a central policy engine, or a relationship model? Is any of it enforced in the database (row-level security, views) instead of in the application's domain operations? | Authorization code, policy files, role tables. |
| C2 | Do downstream systems authorize as the user, or as one service account? | Which credential does the database see? Does the user's identity reach the data store? | Connection strings, data store roles, service-to-service credentials. |
| C3 | Can another system ask the permission model a question: "may this user do this to that?" Can it ask "what can this user see?" | A callable check, an API, filtering by query predicates, batch checks? Any freshness controls? | Policy API documentation, check functions, query-building code. |
| C4 | Where could a record of what this agent may do for this user live, and could it be checked together with the user's own permissions? | Could the permission model take a new kind of principal? Or would we keep our own store of grants, and could we name the resources it covers in the client's identifiers? | Policy or schema extensibility, the resource identifier formats. |
| C6 | Can we list the resources on this surface and see how they nest? | Stable identifiers? Documented parent-child relationships? A way to query them? | API schemas, ID formats, hierarchy documentation, an inheritance example. |
| C7 | When a user loses a permission, how long until an agent acting for them loses it too? | Token lifetimes? Introspection or a denylist? Events that propagate a revocation? | Token lifetimes, introspection endpoints, event streams. |
| T1 (only on a surface that serves more than one tenant) | How does the system know which customer a request belongs to, and what stops a request from reaching another customer's data? | Does the caller supply the tenant, or does it come from the verified token? Is the filter applied in one place or in each query? Is each customer in its own database, schema, or deployment? Would an agent's memory, retrieval index, or logs hold more than one customer's data? Which support or admin tools work across customers? Does any report, export, or link generator skip the tenant filter? | How the tenant is identified on a request, where the filter or partition is applied, every place the filter is skipped (raw SQL, unscoped queries, signed-URL generators, report and export code), storage for agent memory and logs, cross-tenant admin tooling. |

C5 is derived. After the answers, derive the class and timing from rubric section 6, and say which levels would have to change to reach the class the effective tier requires.

## Block 5. Cross-cutting

Ask X1 once per agent, not per surface.

| ID | Ask | Probe if vague | Evidence to request |
|---|---|---|---|
| X1 | Can a single agent session hold private data, read untrusted content, and send something out? | Is there an egress allowlist? Do the agent's capabilities drop after it reads untrusted input? | Tool set, ingestion sources, outbound channels. |
| X2 | If the permission check or the token verifier is slow or unreachable, what happens to requests? | Fail closed or open? Any latency budget? Does an outage stop all traffic? | Timeouts, circuit breakers, availability history. |
| X3 | Could a person approve selected agent actions before they run? | Is there an approval flow today? Can an action pause and resume, or only send a message? Is the approver tied to the user? | Existing approval flows, notification channels. |

## Closing the interview

1. **Read the ledger back** to the team and correct it. Mark every row Asserted, Unknown, or Open decision.
2. **Derive** the clamp class for each surface from the asserted levels, and compare it with the class the effective tier requires. Label the derivation provisional.
3. **Write the four artifacts** (rubric section 8) and open with the headline, marked provisional. Three artifacts need care in this mode:
   - The **matrix** shows every grade as Asserted, Unknown, or Open decision.
   - The **guarantee statement** can promise nothing, because it rests on evidenced findings only. For each surface it states that no guarantee exists yet, gives the blast radius, and lists the defeaters asked about and their answers.
   - The **open questions** become the evidence list: each unanswered or asserted item, the artifact that would settle it, and the named client contact. Open decisions and preconditions (such as contract limits) are listed beside it, with the person who decides.
4. **Order the evidence list** by effective tier, then by how many criteria one artifact settles. The first requests should unlock the High-tier surfaces and the defeater checks.
5. **Say what the scope implies for the project.** Name the surfaces where agents should wait for evidence, the identity work the project will need whatever the evidence shows, and any surface where the answers already point to Restrict.
