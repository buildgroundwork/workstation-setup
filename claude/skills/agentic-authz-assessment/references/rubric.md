# Rubric | Agentic authorization assessment

Draft for review. This rubric assesses a client's systems for agentic identity and agentic clamping, then yields a plan that uses, extends, wraps, replaces, works around, or restricts each element.

## 1. Terms

- **Surface.** One system, API, or data store an agent can reach. Assess each surface separately. A client can have a native clamp on its cloud IAM and no clamp at all on its internal admin API. A system can also be the means of approval (X3), such as a chat channel; grade it as a surface and as an approval channel.
- **Agent definition.** The stable, versioned description of an agent (its code, prompt, and tool set).
- **Agent instance.** One run of an agent definition.
- **Task.** The unit of work the user delegated to an instance.
- **Caller context.** The tuple (user, agent definition, instance, task, delegation chain) attached to every agent request.
- **User operand.** What the user may do on the surface.
- **Agent operand.** What the agent may do for that user on the surface.
- **Clamp.** The effective authority of an agent request: the intersection of the user operand and the agent operand, evaluated at request time.
- **Defeater.** A condition on a surface that lets an agent exceed the clamp whatever the criterion levels say, such as a shared superuser credential (section 6).
- **Risk tier.** Low, Medium, or High, set per surface from what a failure there would cost, and raised one step for an agent that ingests untrusted content (section 7). The effective tier sets the clamp class the surface must reach and the order of the plan.
- **Identity path.** A way a caller identifies itself to a client system: a user token from the identity provider, a tenant API key, a service role used by background workers, a header that a gateway sets. Many clients have several.
- **Grading unit.** Grade each property at the unit it belongs to. Identity (I1 to I5) is graded once per identity path an agent could use, and each surface is mapped to the paths it accepts. The clamp criteria (C1 to C4, C6, C7), O1, X2, and X3 are graded per surface. T1 is graded per surface that serves more than one tenant. X1 is graded once per agent. The assessment gives the client no composite score or grade.

## 2. Evidence grades

Every finding carries one grade.

| Grade | Meaning |
|---|---|
| Evidenced | Read from code, configuration, documentation, or a live probe. Cite the source. |
| Asserted | Stated by a client contact, not verified. |
| Unknown | Not yet determined. |
| Open decision | The client has not decided yet (how an agent will connect, where it will run). It is a choice to make, not a fact to look up. |

Rules:

1. Classify an unknown as L0 and list the question that would resolve it.
2. Classify an asserted finding at the level claimed and mark it as unverified.
3. Guarantee statements (section 8) rest only on evidenced findings.
4. Capability comes from the registered, running surface. Adjacent scaffolding (a library in the dependency list, an unused config key, a planned feature) does not count.
5. Classify an open decision as L0 like an unknown, but list it under the open questions as a decision for a named owner, not as a request for evidence.

## 3. Capability levels

Each criterion defines four levels with the same meaning throughout.

| Level | Meaning |
|---|---|
| L0 | Absent. |
| L1 | Partial. Usable only behind a wrapper or compensating control. |
| L2 | Supported with extension. A small, known change closes the gap. |
| L3 | Native. Usable as is. |

## 4. Dispositions

| Disposition | Meaning |
|---|---|
| Use | The element works as it stands (typically L3). |
| Extend | A small addition closes the gap, such as a claim, header, or log field (typically L2). |
| Wrap | We build an adapter or proxy in front of the element (typically L1). |
| Replace | We substitute a component, such as running our own token exchange service. |
| Work around | A compensating control stands in for the missing capability, such as per-action human approval or a read-only restriction. |
| Restrict | We keep agents off the surface, or limit them to operations that do not need the capability, and record the residual risk. |

Default mapping: L3 Use, L2 Extend, L1 Wrap. At L0, choose Replace for identity-track criteria (I1 to I3), where nothing downstream works without them. Choose Work around or Restrict for clamp-track criteria, based on the cost of replacement and the blast radius of the surface. A surface with a defeater (section 6) takes Restrict until the defeater is removed, whatever the levels say.

## 5. Criteria

### Identity track (assess first)

Grade I1 to I5 once per identity path an agent could use on the client's systems (a user token from the identity provider, a tenant API key, a worker's service role, an admin API's trusted header). List the paths first, grade each, then map each surface to the paths it accepts. A surface that accepts several paths takes the grades of the weakest path an agent can use on it. Skip a path that no agent can reach.

#### I1. Agent principal

*Question:* Can the system represent an agent as a distinct principal, separate from users and from generic service accounts?

*Evidence:* identity provider configuration, client registrations, service account inventory, how downstream services distinguish callers.

| Level | Definition |
|---|---|
| L0 | Agents act with the user's session or a shared service account. Indistinguishable from other callers. |
| L1 | A dedicated service account per agent type. No instance or task distinction. Downstream services cannot tell it is an agent. |
| L2 | A registered agent client with a stable ID. Downstream services can discriminate agent from human (a claim or a client type). |
| L3 | Definition, instance, and task are distinct and recorded. Agents cannot obtain a credential that lacks the actor marker. |

#### I2. Delegation representation (on behalf of)

*Question:* Can a request carry both the acting agent and the user it acts for, in a form downstream services trust?

*Evidence:* token claims, request headers, how services read the user identity on inbound calls.

| Level | Definition |
|---|---|
| L0 | No representation. The user is implied by the session. |
| L1 | The user ID travels in an unsigned header or parameter. |
| L2 | Signed claims carry both user and actor. |
| L3 | Signed, nested actor chain (RFC 8693 `act`), verified end to end. |

#### I3. Token format and minting

*Question:* What do credentials look like, who issues them, and can we obtain agent-bound credentials?

*Evidence:* token samples, identity provider documentation and configuration, JWKS endpoint, supported grant types.

| Level | Definition |
|---|---|
| L0 | Opaque sessions, cookies, or static API keys. No exchange. |
| L1 | JWTs with fixed claims. No exchange, so no way to add an actor. |
| L2 | The identity provider supports custom claims or token exchange, or we can run a token exchange service that the relevant verifiers will trust. |
| L3 | RFC 8693 exchange, RFC 9068 profile, RFC 8707 audience, short lifetimes, sender-constrained tokens (DPoP or mTLS), key rotation. |

#### I4. Verification

*Question:* Does every surface that accepts this path verify identity the same way and expose it to authorization code?

*Evidence:* gateway and service code paths, middleware, how services read identity.

| Level | Definition |
|---|---|
| L0 | Ad hoc validation, or trust in network position. |
| L1 | A gateway verifies. Services trust forwarded headers. |
| L2 | Each service verifies, with inconsistent claim handling. |
| L3 | A uniform verifier yields a typed caller context and fails closed. |

#### I5. Audit and correlation

*Question:* Can we reconstruct what an agent did, for whom, and in which task, across systems?

*Evidence:* log schemas, retention, correlation ID propagation, a sample trace.

| Level | Definition |
|---|---|
| L0 | Logs carry no actor. |
| L1 | Logs carry the user only. |
| L2 | Some surfaces log the actor. Correlation is partial. |
| L3 | Every surface logs the full chain and task, with correlation IDs, queryable. |

### Clamp track

The clamp track depends on the identity track. If I1 or I2 is below L2 on the weakest identity path an agent can use on a surface, that surface's clamp class is None (section 6) until the gap closes.

#### C1. User permission model and centralization

*Question:* How does the system decide what a user may do, and where does that logic live?

*Evidence:* authorization code, policy files, role tables, PDP configuration.

| Level | Definition |
|---|---|
| L0 | Checks are scattered through handlers and queries. |
| L1 | Roles or groups, partly centralized. Exceptions in code. |
| L2 | A central policy engine or service (RBAC or ABAC). |
| L3 | A central relationship or graph model with a query API. |

#### C2. User identity propagation downstream

*Question:* Do downstream systems authorize as the user, or as a service account?

*Evidence:* connection strings, service-to-service credentials, data store roles, how the surface identifies its caller.

| Level | Definition |
|---|---|
| L0 | A shared service account or superuser connection throughout. |
| L1 | The user ID is passed along. The system authorizes as the service account and relies on application-level checks. |
| L2 | Per-user credentials reach most surfaces. |
| L3 | Per-user identity reaches every surface, including data stores. |

#### C3. Decision primitives

*Question:* What authorization questions can we ask programmatically?

*Evidence:* PDP or policy API documentation, internal check functions, query-building code.

| Level | Definition |
|---|---|
| L0 | None exposed. Checks are embedded in handlers. |
| L1 | A point check (user, action, resource) through an endpoint or callable function. |
| L2 | Point check plus filtering (lookup, partial evaluation, or query predicates). |
| L3 | Point, filter, and batch, with consistency or freshness controls. |

#### C4. Agent operand representation

*Question:* Where can the agent's per-user grant live, and can it be evaluated alongside the user operand?

*Evidence:* policy or schema extensibility, whether new principal types and relations can be added, what our own store would need to reference.

| Level | Definition |
|---|---|
| L0 | The grant has no place to live and we cannot name the resources it would cover. |
| L1 | Coarse scope strings only (roles, OAuth scopes). |
| L2 | Resource-level grants in our own store, expressed in the client's resource identifiers. |
| L3 | A first-class (agent, user) relation in the client's PDP, evaluated with the user operand. |

#### C5. Clamp mechanism and timing

*Question:* How does the intersection get computed, and when?

This criterion is derived (section 6). Record two attributes:

- **Class:** Native, Delegation-aware PDP, Point-check conjunction, or None.
- **Timing:** Dynamic (evaluated against current user permissions at request time) or Snapshot (attenuated at delegation time). Prefer Dynamic. A snapshot can exceed the user's permissions after a revocation, so record the window.

#### C6. Resource model visibility

*Question:* Can we enumerate resource identifiers and their hierarchy?

*Evidence:* API schemas, ID formats, parent-child documentation, a sample inheritance case.

| Level | Definition |
|---|---|
| L0 | Opaque. No stable identifiers. |
| L1 | Stable identifiers, no hierarchy information. |
| L2 | Identifiers and hierarchy documented. |
| L3 | A queryable graph. |

#### C7. Revocation and consistency

*Question:* How quickly does a permission change reach an in-flight agent?

*Evidence:* token lifetimes, introspection endpoints, event streams, PDP consistency options.

| Level | Definition |
|---|---|
| L0 | Sessions or tokens live for hours or days, with no revocation path. |
| L1 | Short lifetimes, no introspection or denylist. |
| L2 | Short lifetimes plus introspection or a denylist. |
| L3 | Event-driven revocation (for example CAEP or a message bus) and fresh reads. |

#### T1. Tenant boundary

Grade T1 only on a surface that serves more than one tenant. On any other surface, record it as N/A.

*Question:* Where is the tenant boundary enforced, and can an agent's request cross it?

*Evidence:* how the tenant is identified on a request (token claim, header, parameter), where the tenant filter or partition is applied, how an agent instance is bound to a tenant, where agent memory, retrieval indexes, cached context, and logs are stored, and which support or admin tools work across tenants. Also every place the tenant filter is skipped: raw SQL, unscoped queries, signed-URL generators, report and export code.

| Level | Definition |
|---|---|
| L0 | The tenant is a parameter or column the caller supplies, or unknown. |
| L1 | An application-level tenant filter, applied by convention. |
| L2 | The tenant comes from the verified token, travels in the caller context, and is enforced centrally. Each agent instance is bound to one tenant. |
| L3 | Structural isolation: a database, schema, or deployment per tenant, or the tenant built into every PDP relation. Agent memory, retrieval indexes, and logs are partitioned by tenant. Cross-tenant operations go only through an audited admin path. |

Row-level security alone reaches at most L2, and only alongside a domain-level check (section 10).

### OAuth

#### O1. OAuth and OIDC compatibility

*Question:* Does the client's identity provider support the flows agents need?

*Evidence:* provider documentation and configuration: authorization code with PKCE, token exchange, scope granularity, resource indicators, rich authorization requests, consent screens that can express delegation, step-up authentication.

| Level | Definition |
|---|---|
| L0 | No OAuth or OIDC. |
| L1 | Authorization code only. Coarse scopes. No exchange. |
| L2 | Exchange or on-behalf-of flows, or resource indicators. Delegation consent is not expressible. |
| L3 | Exchange, resource indicators, rich authorization requests, delegation-aware consent, step-up. |

### Cross-cutting

#### X1. Data-flow exposure

Grade X1 once per agent, not per surface: its evidence is the agent's tool set, ingestion sources, and outbound channels.

*Question:* Can a correctly authorized agent be steered into leaking data? Private data, untrusted content, and an exfiltration channel in one session make this possible.

*Evidence:* the agent's tool set, ingestion sources, outbound channels (email, web, issue comments, webhooks).

| Level | Definition |
|---|---|
| L0 | No controls. Agents read untrusted content and reach egress channels in one session. |
| L1 | An egress allowlist. |
| L2 | The session's capabilities downgrade after untrusted input (egress tools drop). |
| L3 | Enforced data-flow tracking. |

#### X2. Failure behavior and operations

*Question:* What happens when the PDP or verifier is slow or unreachable?

*Evidence:* timeouts, circuit breakers, availability history, and whether one tenant's load can degrade the service for the others.

| Level | Definition |
|---|---|
| L0 | Fails open, or behavior unknown. |
| L1 | Fails closed with no latency budget. Outages stop all traffic. |
| L2 | Fails closed with a latency budget and caching rules. |
| L3 | Fails closed, with budgets, graceful degradation to read-only, and fault isolation between tenants. |

#### X3. Human approval and step-up

*Question:* Can we interpose a human decision on selected agent actions? The Work around disposition depends on it.

*Evidence:* existing approval flows, notification channels, how an action can pause and resume.

| Level | Definition |
|---|---|
| L0 | None. |
| L1 | Out-of-band approval (a message to a person), with no pause and resume. |
| L2 | The action pauses and resumes on approval. |
| L3 | Policy-driven step-up per action class, with the approver bound to the user. |

## 6. Deriving the clamp class

Derive the class per surface from the levels above. Take the strongest class whose requirements hold, and treat unmet requirements as gaps.

| Class | Requirements |
|---|---|
| Native | The surface's own mechanism computes the intersection at the domain level, not on stored rows (section 10). I1 to I3 at L2 or higher so identity reaches it. C2 at L2 or higher on the surface. |
| Delegation-aware PDP | C1 at L2 or higher. C3 at L2 or higher. C4 at L3. I1 and I2 at L2 or higher. |
| Point-check conjunction | C3 at L1 or higher. C4 at L2 or higher. C6 at L2 or higher. I1 and I2 at L2 or higher. Applies to point operations only. List, search, and aggregate operations require C3 at L2 or higher (filtering). Otherwise they take the Restrict disposition. |
| None | Anything else. |

For a surface in class None, the plan names the identity-only deliverable (I1 to I5), the Restrict or Work around disposition, and the blast radius.

### Defeaters

A **defeater** is a condition on a surface that lets an agent exceed the clamp whatever the criterion levels say. Levels measure how much capability exists. A defeater is a separate flag, because it defeats the capability that is there. Check each surface for these:

- **Shared or elevated credential.** The agent can use a superuser or shared service account, a shared API key, or a long-lived user token beyond the delegated task.
- **Secret in reach.** The agent can read credentials from its environment: environment variables, configuration files, a metadata service, or a repository.
- **Bypass path.** A route reaches the data or action without the checks: a direct database or storage connection, a pre-signed URL or shared link to storage, an unchecked internal or admin API, a legacy endpoint outside the gateway.
- **Fail-open decision.** The permission check allows on error, timeout, or missing data.
- **Caller-asserted identity.** The surface trusts a user or role identifier that the caller supplies (a header or parameter) without verifying it, so an agent can claim to be someone else, or to act in another tenant. A multi-tenant surface at T1 L0 has this defeater.
- **Confused deputy.** A service acts for an agent with its own broader authority and does not carry the caller context.

A defeater can depend on a choice not yet made, such as the credential an agent will use or where it will run. Record it as **conditional**, with the condition, and treat it as present until the choice removes it.

A surface with a defeater does not meet its requirement at any tier, and its disposition is Restrict until the defeater is removed. Removing it comes before every other item on that surface in the plan. Each defeater has an evidence grade. An unchecked surface lists the question that would settle each check, and an assessor who looked and found none records what was examined, because the guarantee statement rests on that record.

## 7. Surface risk and priority

Capability levels say how well a surface supports the controls. Risk says what a failure on that surface costs. The plan orders surfaces by both.

Grade each factor Low, Medium, or High per surface:

| Factor | Low | Medium | High |
|---|---|---|---|
| Data sensitivity | Public or low-value internal data. | Business-confidential or customer data. | Regulated, financial, health, or credential data, and secrets. |
| Action impact | Read-only, or writes that are easily undone. | Writes that take effort to undo or that notify other people. | Irreversible, financial, or destructive actions, and actions that change permissions. |
| Reach | One user's own scope. | One team or one tenant. | Many tenants, or cross-tenant or administrative scope. |

The **base tier** is the highest factor grade, not an average: one High factor makes the surface High. The clamp bounds the damage when something fails, so a failure that crosses tenants sets the tier even when the other factors are Low. Each factor carries an evidence grade (section 2). Classify an unknown factor as High and list the question that would resolve it.

**Untrusted-content modifier.** Exposure to untrusted content describes how likely an agent is to be steered, not what a surface costs when it fails, so it is not a fourth factor. It belongs to the agent's workflow. When an agent that reaches a surface also ingests input an outsider can influence (email, tickets, web pages, uploaded files, third-party data, and stored records or notes that were built from them), treat that surface as one tier higher for that agent: Low becomes Medium, and Medium becomes High. The result is the **effective tier**, and every later use of a tier (the requirement, the priority, the stop rule, the outputs) takes the effective tier. Record the modifier and its source beside it. When agents differ in what they ingest, record one effective tier per agent.

**Required clamp class by tier** (defaults, adjustable per engagement):

| Tier | Requirement |
|---|---|
| High | Native or Delegation-aware PDP, evidenced. Otherwise Restrict, or Work around with X3 at L2 or higher. A Point-check conjunction does not meet it, because list, search, and aggregate operations on the surface would lack the filtering that guarantee needs. |
| Medium | Point-check conjunction or better. Otherwise Work around or Restrict. |
| Low | Any class, including None, with the identity-only deliverable (I1 to I5). |

A surface **meets** its requirement when its derived class (section 6) satisfies the row for its effective tier, it has no defeater, and (on a surface that serves more than one tenant) T1 is at L2 or higher. It has a **gap** otherwise.

**Priority.** The identity track still comes before the clamp track, because it gates the clamp. Within each track, work on higher effective tiers first. Among surfaces of one tier, work first on the one with more High factors, then on the larger gap.

**Stop rule.** Do not enable agents on a High-tier surface that has a gap until a Restrict or Work around is in place.

## 8. Output

The assessment produces four artifacts.

1. **Matrix.** An identity block first: I1 to I5 for each identity path, then a map of which surfaces accept which paths and which agents reach which surfaces. Then one row per surface and criterion (T1 on multi-tenant surfaces), and one X1 row per agent. Each row gives the level, evidence grade, source, and disposition. Each surface also carries its base tier, the factors behind it, any untrusted-content modifier, its effective tier, its defeaters, and whether it meets its requirement.
2. **Plan.** The dispositions ordered by dependency (identity track before clamp track) and then by effective tier, number of High factors, and gap size, with effort and owner where known. On each surface, defeater removal comes first.
3. **Guarantee statement.** Per surface, in plain language: where agents provably cannot exceed the user's permissions, where they cannot be clamped, and the blast radius in the latter case, stated with the surface's effective tier. It names each defeater and records which defeater checks were done. The statement relies only on evidenced findings. It also says that the clamp bounds what an agent can do beyond the user's permissions and does not bound a leak within them, and it gives each agent's X1 grade beside that line.
4. **Open questions.** Every unknown and every asserted finding, including unknown risk factors, phrased as a question for a named client contact. Every open decision appears as a decision for a named owner. Preconditions outside the rubric, such as contract limits on sending customer data to a model provider, appear here too and are not graded.

Open the written output with a **headline**, a short summary of the four artifacts: the number of surfaces at each effective tier and how many meet their requirement, the surfaces the stop rule blocks, the root causes shared across surfaces (a defeater or an identity gap that several surfaces inherit), and the first three plan items. The headline carries no score or grade for the client.

## 9. Order of assessment

1. Inventory the surfaces an agent will touch and the agents, and map which agent reaches which surface. Ask what contracts or policies limit the data an agent may process.
2. Grade each surface's risk factors and set its base tier, then note which agents ingest untrusted content and set the effective tier.
3. List the identity paths an agent could use, and assess I1 to I5 for each. For each surface, record which paths it accepts, then assess C1 to C4, C6 and C7, T1 (where the surface serves more than one tenant), O1, X2, and X3. For each agent, assess X1.
4. Check each surface for defeaters.
5. Derive C5 (class and timing), then compare it with the effective tier's requirement.
6. Assign dispositions, order the plan, and write the four artifacts.

## 10. Catalogue of mechanisms and engines

`references/catalogue.md` lists the native clamp mechanisms (AWS session and scope down policies, GCP Credential Access Boundaries, OAuth, attenuable tokens, Postgres row-level security) and the policy engines that can serve as a Delegation-aware PDP (SpiceDB, OpenFGA, Cedar with Verified Permissions, OPA, Cerbos, Oso, Topaz). Each entry cites official documentation, states its limits and when the agent's grant takes effect, and marks what is unverified. Re-read the cited pages before an entry goes into a client plan.

**Enforce the clamp at the domain level.** A domain concept usually spans several data concepts, often across tables, so authorization enforced on the data leaks wherever a domain operation reaches data through a path the policy did not anticipate. A data-level mechanism (row-level security, views, storage permissions) counts as defense in depth. It does not make a domain surface Native, and an agent's direct access to a data store behind a domain-level check is a bypass path (section 6, Defeaters).

## 11. Open questions for review

None at present.