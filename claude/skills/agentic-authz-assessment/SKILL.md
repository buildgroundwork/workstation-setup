---
name: agentic-authz-assessment
description: Assess a client's systems for agentic identity and agentic permission clamping (the intersection of user permissions and the agent's permissions for that user), then produce a plan that uses, extends, wraps, replaces, works around, or restricts each element. Use when Adam says "assess this client for agentic auth", "can this system support agent identity or clamping", "agentic authorization assessment", "what would it take to let agents act on behalf of users here", "scope the agentic auth for this project" (a team with no repo access yet), or when scoping an engagement where agents will call a client's existing APIs, IdP, or permission system. For reviewing a security design or spec, use security-design-review instead; this skill assesses an existing client environment.
---

# Agentic authorization assessment

Assess (or, without access, scope) how well a client's systems support agentic identity and the agentic clamp, then plan how to close each gap. The rubric in `references/rubric.md` defines the criteria, capability levels, dispositions, and output format. Read it in full before starting. This file says which mode to run, and the process for Assess.

## Definitions

- **Agentic identity:** a request carries the acting agent and the user it acts for, in a form downstream systems verify.
- **Clamp:** an agent request's effective authority is the intersection of the user's permissions and the agent's permissions for that user, evaluated at request time.

Identity comes first. The clamp depends on it, so the output orders identity-track findings before clamp-track findings.

## Modes

Pick the mode from the evidence available. All modes use the same rubric, evidence grades, and four outputs.

| Mode | When | Evidence | Guide |
|---|---|---|---|
| Assess | You can read the client's code, configuration, or logs. | Evidenced findings. | The process below. |
| Scope | The team has no access yet and wants to talk a project through. | Asserted and unknown findings, so the outputs are provisional. | `references/scope.md` |
| Build | A team is designing new development and needs a secure system. | Not written yet. Use the rubric's levels as targets, derive the clamp class each surface needs from its effective tier, and run `security-design-review` on the design. | None yet |

A Scope session ends with a list of evidence to request. When access arrives, run Assess on those items first.

## Assess process

1. **Inventory surfaces and identity paths.** List each system, API, or data store the agents will reach, and each way callers identify themselves to them (the identity paths). Map which agent reaches which surface. Assess each surface separately, because the clamp class differs per surface.
2. **Gather evidence.** Read what the client gives you (code, IdP configuration, policy files, API docs, log samples). Grade every finding as evidenced, asserted, unknown, or open decision, as the rubric defines. Capability counts only if it exists on the registered, running surface. Adjacent scaffolding (a dependency in a manifest, an unused config key, a planned feature) does not count.
3. **Set each surface's risk tier** from the rubric's three factors (data sensitivity, action impact, reach). The highest factor sets the base tier, and an unknown factor counts as High. Then raise the tier one step for any agent that ingests untrusted content (email, tickets, web pages, uploaded files), which gives the effective tier.
4. **Level each criterion** using the rubric's definitions, at the unit each belongs to. Level I1 to I5 once per identity path an agent could use, and map each surface to the paths it accepts. Level C1 to C4, C6, C7, O1, X2, and X3 per surface, and T1 on each surface that serves more than one tenant. Level X1 once per agent. Cite the source for each level.
5. **Check each surface for defeaters** (shared or elevated credential, secret in reach, bypass path, fail-open decision, caller-asserted identity, confused deputy). A defeater overrides the levels: the surface does not meet its requirement at any tier. One that depends on a choice not yet made is conditional, and counts as present until the choice removes it.
6. **Derive the clamp class** (C5) per surface from the levels, using the rubric's derivation table, and compare it with the class the surface's effective tier requires. A Point-check conjunction does not meet High.
7. **Assign dispositions** (Use, Extend, Wrap, Replace, Work around, Restrict) and order them by dependency, then by effective tier, number of High factors, and gap size. Defeater removal comes first on its surface.
8. **Write the four outputs:** matrix, plan, guarantee statement (naming each defeater and the checks done), open questions. List open decisions and non-graded preconditions (such as contract limits on sending customer data to a model provider) with the open questions. Open the written assessment with the rubric's headline (section 8).

## Rules

- Do not ask the client to confirm what the evidence already shows. Ask only about unknowns and asserted findings, and phrase each as a question for a named contact.
- Rest every guarantee statement on evidenced findings only.
- Do not recommend enabling agents on a High effective-tier surface that fails its required class, or that has a defeater, until a Restrict or Work around is in place.
- When a surface lands in class None, state the identity-only deliverable, the chosen disposition, and the blast radius. Do not imply a guarantee the surface cannot support.
- Give the client no composite score or grade. Rate surfaces, agents, and identity paths separately, as the rubric does.
- In every guarantee statement, say that the clamp does not bound a leak within the user's own permissions, and give each agent's X1 grade beside that line.
- Treat `references/catalogue.md` as leads. Re-read each cited page before putting an entry in a plan, and say which entries rest on unverified statements.
- Enforce the clamp at the domain level. Treat a data-level mechanism (row-level security, views) as defense in depth, never as the clamp for a domain surface.
- Keep client-specific findings in the client's own project memory or documents, not in this skill.

## Related skills

- `security-design-review` reviews a security-critical design or spec. Run it on the design that this assessment's plan produces.
- `doc-review-loop` handles drafting and reviewing the assessment as a shareable document.
