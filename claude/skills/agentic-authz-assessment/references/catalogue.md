# Catalogue | Clamp mechanisms and policy engines

Leads for plans, drawn from official documentation read on 2026-11-24. Documentation changes, so re-read the cited pages before an entry goes into a client plan. Version numbers are left out on purpose, because they go stale. Statements marked UNVERIFIED were not confirmed on an official page, and statements marked [inference] are readings of documented behavior, not text from a page.

## 1. Enforce the clamp at the domain level

A domain concept usually spans several data concepts, often across several tables. Authorization enforced on the data (row-level security, views, storage permissions) sees rows, not domain operations, so it leaks wherever a domain operation reaches data through a path the policy did not anticipate: a join, a view, a foreign-key or uniqueness check, a function that runs with its owner's rights.

- A data-level mechanism is defense in depth behind a domain-level check. It does not make a domain surface Native.
- Where a domain-level check exists above a data store, an agent's direct access to the data store is a bypass path (rubric section 6, Defeaters).
- A data store is a surface in its own right when agents reach it directly. Then the data-level mechanism is the only one available, and the surface's tier and requirement apply to it.

## 2. Native mechanisms

For each: what the documentation says, limits, and when the agent's grant takes effect. Timing is Dynamic when evaluated against current permissions at request time, and Snapshot when fixed at issuance (rubric C5).

### AWS STS session policies

- **What.** A session policy passed at `AssumeRole` (or `AssumeRoleWithSAML`, `AssumeRoleWithWebIdentity`, `GetFederationToken`) limits what the role's identity-based policies grant to that session. It never grants. Permissions are the intersection of the identity-based policies and the session policy.
- **Limits.**
  - A same-account resource-based policy that names the session ARN, or uses a wildcard principal, adds permissions the session policy does not limit. One that names the role or user ARN is limited. A permissions boundary does not limit a resource policy that names the session ARN either. A clamp on AWS therefore depends on the target resource's policy.
  - With a permissions boundary the effective permissions are the intersection of the session policy, the boundary, and the identity-based policy. An explicit deny in any of them wins.
  - The inline session policy takes `Policy` and up to 10 managed policy ARNs through `PolicyArns`. The API reference states a 2,048-character limit on the inline policy and a separate limit on the packed session token (`PackedPolicyTooLarge`), and session tags count toward it.
  - Whether an earlier session policy carries into a chained `AssumeRole` call: UNVERIFIED.
- **Timing.** The session policy is fixed inside the credential when it is minted, so the agent's grant is a Snapshot. The role's own policies, boundary, and service control policies are evaluated on each call. No page states this timing outright. [inference from the documented model]
- **Attaching the agent's grant.** The caller supplies `Policy` or `PolicyArns`, optional tags, and `SourceIdentity` at `AssumeRole`, and needs permission to assume the role.
- **Sources.** https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies.html (sections "Session policies" and "Scope down policies"); https://docs.aws.amazon.com/STS/latest/APIReference/API_AssumeRole.html

### AWS scope down policies

- **What.** A scope down policy passed to `GetScopedCredentials` derives credentials from existing temporary credentials. The result is the intersection of the source session's permissions and every scope down policy. Each scope down policy must independently allow the request.
- **Limits.** Unlike a session policy, it is not bypassed by a same-account resource policy that names the session principal or uses a wildcard principal, so it fits a clamp more closely. `GetDelegatedAccessToken` also uses scope down policies. The API pages for these operations were not read: UNVERIFIED for request limits, lifetimes, and chaining.
- **Timing.** Snapshot of the scope down policy at derivation. [inference]
- **Sources.** https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies.html (section "Scope down policies" and "Session policies vs Scope down policies"); https://docs.aws.amazon.com/STS/latest/APIReference/API_GetScopedCredentials.html (linked from that page, not read)

### GCP Credential Access Boundaries

- **What.** A boundary caps the permissions of a downscoped OAuth access token. The caller exchanges a source token and the boundary at the STS endpoint. The how-to states that the service account can use only the permissions that appear in both its role grant and the boundary.
- **Limits.**
  - Cloud Storage only: "Credential Access Boundaries are only available for Cloud Storage. Other Google Cloud services don't support this feature." This rules the mechanism out for most surfaces.
  - At most 10 access boundary rules per boundary. One boundary per credential.
  - Permissions are granted by role (`inRole:`), not by naming permissions. A token that already carries security attributes cannot be narrowed further. Workforce identity pools do not support boundaries. (STS reference and how-to pages.)
  - For user accounts the downscoped token expires with the original token. A fixed maximum lifetime: UNVERIFIED.
  - Whether IAM Deny policies apply to downscoped tokens, and how conditional role bindings interact: UNVERIFIED.
- **Timing.** UNVERIFIED. The boundary is embedded at exchange and IAM runs when the token is used, so the agent's grant is a Snapshot. [inference]
- **Attaching the agent's grant.** The caller posts a token exchange request with the subject token and the boundary JSON in `options`.
- **Sources.** https://docs.cloud.google.com/iam/docs/downscoping-short-lived-credentials; https://docs.cloud.google.com/iam/docs/create-downscoped-short-lived-credentials; https://docs.cloud.google.com/iam/docs/reference/sts/rest/v1/TopLevel/token

### OAuth scopes, resource indicators, and rich authorization requests

- **What.** RFC 6749 section 3.3 defines scope as space-delimited strings "defined by the authorization server". Whether effective authority also requires the user's own permission is a provider convention, not a requirement. Many providers intersect; verify each.
- **Granularity.** Scopes are type-level, and RFC 9396 says scope is "not sufficient to specify fine-grained authorization requirements." RFC 8707 resource indicators add audience granularity. RFC 9396 `authorization_details` adds action and resource granularity, but the RFC does not require the server to limit the details to what the user may do.
- **Delegation.** RFC 8693 token exchange carries delegation (`act`) and lets a subject token name who may act (`may_act`). It is the standard route to one token carrying both user and agent. The issued scope may differ from the requested scope.
- **Provider support.** Auth0 documents rich authorization requests in the authorization code flow. Okta, Keycloak, Microsoft Entra, and Auth0's resource indicator support: UNVERIFIED.
- **Timing.** Snapshot at issuance, unless the resource server checks live permissions or introspects.
- **Sources.** https://www.rfc-editor.org/rfc/rfc6749#section-3.3; https://www.rfc-editor.org/rfc/rfc8707; https://www.rfc-editor.org/rfc/rfc9396; https://www.rfc-editor.org/rfc/rfc8693; https://auth0.com/docs/get-started/authentication-and-authorization-flow/authorization-code-flow/authorization-code-flow-with-rar

### Attenuable tokens (macaroons, Biscuit, UCAN)

- **What.** A holder appends restrictions without contacting the issuer, so each hop can only narrow authority.
- **Limits.**
  - The verifier needs the root key (macaroons) or the root public key (Biscuit), plus an evaluator for the caveats or checks. A surface that cannot evaluate them cannot enforce the clamp.
  - "No central call" holds for attenuation only. Revocation needs state at the verifier: a revocation list (Biscuit signatures serve as revocation identifiers; UCAN verifiers must keep a revocation cache) or very short lifetimes (macaroons). Third-party caveats need a discharge from another service.
  - Biscuit sealed tokens cannot be attenuated. Biscuit checks run in a Datalog without negation.
  - The token cannot see the user's current permissions. It guarantees only that the delegated authority is a subset of what the issuer granted at mint time.
  - UCAN's top-level and delegation specifications are labeled 1.0.0, and the revocation specification 1.0.0-rc.1. Implementation completeness for Biscuit and UCAN: UNVERIFIED.
- **Timing.** Snapshot of the root authority, narrowed by caveats that can read request-time context such as time or operation.
- **Sources.** https://research.google.com/pubs/archive/41892.pdf (macaroons); https://doc.biscuitsec.org/reference/specifications; https://github.com/ucan-wg/spec; https://github.com/ucan-wg/revocation

### Postgres row-level security (data-level; see section 1)

- **What.** Policies attach to tables. Permissive policies combine with OR, restrictive policies with AND, and the results combine with AND: a row is visible only if at least one permissive policy and every restrictive policy pass. With row-level security enabled and no applicable policy, access is denied. An agent-scope check must therefore be a restrictive policy. Two permissive policies give a union, not an intersection.
- **Limits.**
  - Superusers and roles with `BYPASSRLS` bypass it. Table owners bypass it unless `FORCE ROW LEVEL SECURITY` is set.
  - Views run the base table's checks as the view owner unless created with `security_invoker`. `SECURITY DEFINER` functions run as their owner.
  - Unique, primary key, and foreign key checks bypass it and can reveal that a row exists. `TRUNCATE` and `REFERENCES` are not covered.
  - It clamps rows, not columns or non-table objects.
  - A policy that reads a custom setting is only as trustworthy as whoever can set it. The documentation does not say who may set a dotted custom setting, so whether any session user can is UNVERIFIED; test it on the connection role. Use a transaction-local value (`SET LOCAL` or `set_config(..., true)`) so it does not leak across pooled connections, and a missing value fails closed.
- **Timing.** Dynamic: evaluated per query against current rows and the value set for the transaction.
- **Use.** Defense in depth behind a domain-level check, or the only mechanism on a data store that agents reach directly.
- **Sources.** https://www.postgresql.org/docs/current/sql-createpolicy.html; https://www.postgresql.org/docs/current/ddl-rowsecurity.html; https://www.postgresql.org/docs/current/sql-createview.html; https://www.postgresql.org/docs/current/functions-admin.html

## 3. Policy engines

Any of these can serve as the central policy decision point of the Delegation-aware PDP class. Every engine below takes one principal per decision, and none documents a first-class "agent acting for a user" or two-principal request. A clamp therefore needs one of three shapes: both grants modeled on the resource in the policy or schema (an intersection), the agent carried as context or an attribute that the caller vouches for, or two decisions combined by the caller.

Check these for any candidate (the questions the research used):
- Can the policy express the intersection of the user's grant and the agent's grant on the same resource?
- Can it list the resources a subject can reach, and what are the limits and truncation behavior?
- What freshness does a decision have, and can a caller demand read-after-write?
- Do conditional or contextual grants exist, and which side wins when stored and request context clash?
- What does it log, who runs it, and who supports it long term?

| Engine | Model | Intersection construct | Filtering | Freshness controls |
|---|---|---|---|---|
| SpiceDB (AuthZed) | Relationship-based, schema language | `&` operator; `.all` intersection arrow (performance warning) | LookupResources with cursors ("a heavy request" past about 10,000 results), LookupSubjects without cursors | Four consistency levels with tokens (ZedTokens) |
| OpenFGA (CNCF) | Relationship-based, DSL or JSON | `and` operator | ListObjects and ListUsers, default 3 s deadline and 1,000 results, truncated silently | Two modes, no tokens, cache off by default |
| Cedar and Amazon Verified Permissions | Policy language with principal, action, resource, and context | Conjunction in `when`; any matching `forbid` overrides every `permit` | No list API documented; partial evaluation only as an experimental Rust feature | Caller supplies entity data per request; AVP policy store described as eventually consistent (UNVERIFIED) |
| OPA | General-purpose policy language (Rego) | Conjunction in a rule body | Compile API partial evaluation, not for non-deterministic builtins such as `http.send` | Bundles are eventually consistent; five documented data options with different freshness |
| Cerbos | Resource and principal policies, derived roles, scopes, CEL conditions | CEL `all` blocks; scoped policies can be restrict-only | `PlanResources` returns a filter | Caller supplies attributes; policy propagation depends on storage and polling settings |
| Oso Cloud | Polar logic language, hosted service | `and` in a rule body | `list` (about 10,000 results per user) and `list_local` (SQL filter) | UNVERIFIED |
| Topaz | OPA plus a Zanzibar-style directory | Rego conjunction over `ds.check` calls [inference] | Directory `GetGraph`; no partial evaluation found | No guarantees described |

### SpiceDB

- Apache-2.0, maintained by AuthZed, which also sells managed offerings. `permission admin = reader & writer` is a documented schema example. An agent as its own subject type is not a documented pattern, though subject relations are. A check evaluates one subject, so the two grants must both appear in the schema, or the caller makes two checks. [inference]
- Caveats are CEL expressions; stored context overrides request context. Check results can be conditional when required context is missing.
- Watch streams relationship changes (history bounded by the garbage collection window). Audit logging is described as exclusive to AuthZed products; which tiers include it is UNVERIFIED. Datastores: CockroachDB, Spanner, PostgreSQL, MySQL. No dedicated multi-tenancy documentation. On CockroachDB, full consistency does not guarantee read-after-write; use a token.
- Sources: https://authzed.com/docs/spicedb/concepts/schema; https://authzed.com/docs/spicedb/concepts/querying-data; https://authzed.com/docs/spicedb/concepts/consistency; https://authzed.com/docs/spicedb/concepts/caveats; https://authzed.com/docs/spicedb/concepts/watch; https://authzed.com/docs/spicedb/ops/observability; https://authzed.com/docs/spicedb/concepts/datastores

### OpenFGA

- Apache-2.0, a CNCF incubating project. The maintaining organization: UNVERIFIED. The docs describe an `and` operator with a viewer who must be both an editor and an authorized user; the exact DSL text was not extracted. An agent as its own type is expressible but undocumented. [inference]
- No consistency tokens; a similar feature is "under consideration". Conditions are CEL with a 32 KB tuple context cap, and stored context wins over request context. Contextual tuples (up to 100 per request, not saved) can assert request-time facts, and the docs warn that tuples derived from token claims keep granting until the token expires.
- BatchCheck defaults to 50 checks. No audit logging is documented. Self-hosted only; data stores are memory, PostgreSQL, MySQL, and SQLite; separate stores isolate data.
- Sources: https://openfga.dev/docs/configuration-language; https://openfga.dev/docs/interacting/relationship-queries; https://openfga.dev/docs/interacting/consistency; https://openfga.dev/docs/modeling/conditions; https://openfga.dev/docs/interacting/contextual-tuples; https://openfga.dev/docs/getting-started/setup-openfga/configuration

### Cedar and Amazon Verified Permissions

- Cedar is an Apache-2.0 policy language. Verified Permissions is a hosted AWS service that uses it and lags the open-source release. There is one `principal` per request. The agent can travel as `context` or as entity attributes, and the engine cannot tell a stale or spoofed agent claim from a true one. Deny overrides allow, so a clamp can be written as a `forbid` unless the agent's grant permits. [inference]
- `BatchIsAuthorized` takes up to 30 requests, and either the principal or the resource must be identical across them. Audit goes to CloudTrail, where authorization data events are off by default (documentation page body not read: UNVERIFIED). Quotas include 200 `IsAuthorized` requests per second per policy store, adjustable. Decisions return the determining policies, and there are no obligations.
- Sources: https://docs.cedarpolicy.com/auth/authorization.html; https://docs.cedarpolicy.com/policies/syntax-policy.html; https://docs.aws.amazon.com/verifiedpermissions/latest/apireference/API_IsAuthorized.html; https://docs.aws.amazon.com/verifiedpermissions/latest/apireference/API_BatchIsAuthorized.html; https://docs.aws.amazon.com/verifiedpermissions/latest/userguide/quotas.html

### OPA

- Apache-2.0, a CNCF graduated project. Rego rule bodies are conjunctions, and multiple definitions of one rule combine with OR. `input` is arbitrary JSON, so `input.user` and `input.agent` are a convention, and nothing in OPA verifies them, so the enforcement point must set them. Reported changes in the creators' employer: UNVERIFIED.
- Decisions can return structured data, but OPA has no enforced obligations. No batch endpoint is documented. Decision logs record input, result, and bundle revision, with masking and dropping, and `max_decisions_per_second` can drop events. Self-hosted only. The docs warn that raw JSON uses about 20 times the memory of the compact form.
- Sources: https://www.openpolicyagent.org/docs/latest/policy-language/; https://www.openpolicyagent.org/docs/latest/rest-api/; https://www.openpolicyagent.org/docs/latest/external-data/; https://www.openpolicyagent.org/docs/latest/management-bundles/; https://www.openpolicyagent.org/docs/latest/management-decision-logs/; https://www.openpolicyagent.org/docs/latest/policy-performance/

### Cerbos

- Maintained by Zenauth Ltd. The repository lists Apache-2.0; the documentation page does not name a license, and the project describes itself as open-core. One principal per `CheckResources` call, with many resources. Scoped policies can run in a mode where more specific policies may only restrict, which layers policies for one principal and does not combine two principals. Policies are resource-oriented.
- Outputs return CEL values from rules and the caller must honor them. Audit backends include file, hub, Kafka, and local. Policy updates from blob or git storage do not poll unless `updatePollInterval` is set, and a shared database can serve a cached definition until the cache expires. Self-hosted PDP; Cerbos Hub is a commercial control plane.
- Sources: https://docs.cerbos.dev/cerbos/latest/policies/conditions.html; https://docs.cerbos.dev/cerbos/latest/policies/scoped_policies.html; https://docs.cerbos.dev/cerbos/latest/api/index.html; https://docs.cerbos.dev/cerbos/latest/configuration/storage.html; https://docs.cerbos.dev/cerbos/latest/configuration/audit.html

### Oso

- Oso Cloud is a commercial, hosted authorization service built on the Polar language, with hybrid and self-hosted (AWS only) options. The open-source library is archived: its README says it is no longer maintained and will receive no new releases or fixes, and the repository banner shows it was archived on October 22, 2026. "Oso for Agents" is a separate product for discovering and controlling agents at the network level, and it is not shown to be a decision point that services call: UNVERIFIED.
- The documented impersonation pattern checks the impersonated user's permission only, so it models delegation. Adding the impersonator's own `has_permission` conjunct makes it an intersection. [inference] Logs are kept 24 hours on the lower plans, and log export is not available. Consistency semantics and the Cloud license: UNVERIFIED.
- Sources: https://github.com/osohq/oso; https://www.osohq.com/docs/develop/policies/patterns/impersonation.md; https://www.osohq.com/docs/develop/enforce/list-filtering.md; https://www.osohq.com/docs/develop/troubleshooting/logs.md; https://www.osohq.com/docs/deploy/deployment-models.md

### Topaz

- Apache-2.0 (repository page), self-hosted, using OPA for decisions and a built-in directory of objects and relations. The README calls it a work in progress, and the version is pre-1.0. Aserto announced on April 27, 2025 that it was winding down as a commercial entity and shutting down its hosted control plane by May 31, 2025, with "a set of maintainers" continuing to support Topaz. Weigh long-term support risk.
- One identity per request. Directory data is stored in an embedded database with no consistency guarantees described. Decision logs go to a rotated file. A partial evaluation API was not found, and several documentation pages returned errors, so some points rest on search results.
- Sources: https://www.topaz.sh/docs/intro; https://www.topaz.sh/docs/architecture; https://www.topaz.sh/docs/authorizer-guide/identity-context; https://www.topaz.sh/docs/directory/reader; https://www.aserto.com/blog/the-final-chapter-for-aserto
