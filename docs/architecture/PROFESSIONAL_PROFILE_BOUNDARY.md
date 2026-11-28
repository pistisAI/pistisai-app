# Professional Profile Boundary

Status: product boundary (owner decision, issue #1129). Gated profiles are **planned**; no gated-profile code exists today.

This is a product boundary, not legal advice.

## The rule

Pistisai core is generic. It helps a person get ready before meeting a legal professional (a notary, a lawyer, or another role in the legal system). It never performs, imitates or replaces an act that the law reserves to a licensed professional. Those acts belong only in separate, gated professional profiles.

## Core (generic preparation)

Core may do the following for any user, in any sector, with the user approving the result:

- Document intake: collect and read files the user provides.
- Organization: sort, label and index documents and facts.
- Questions: list what is missing or unclear, and what to ask the professional.
- Summaries: condense a document or a situation in plain language.
- Checklists: list what to bring or prepare for a meeting.
- Drafts: propose wording for the user's own letters, forms or notes.

Core output is preparation material for a professional. It is not advice, not an opinion on the user's rights, and not a finished legal instrument.

## Gated professional profiles (planned, not built)

These acts are reserved to licensed professionals and must never appear in core:

- Authenticating or certifying a document or a signature.
- Administering or recording an oath.
- Giving legal advice or a legal opinion.
- Filing or registering anything with a court, registry or authority on someone's behalf.
- Issuing a certified copy or any other certification.

A gated profile would be a separate, opt-in profile for a verified licensed professional, with its own review. Nothing is implemented. Until a profile exists, no part of the app offers these acts, and no screen, string or doc may suggest it does (see "Docs and privacy text describe what the code does today" in `AGENTS.md`).

## Approval of sends

Following the product guardrails in `AGENTS.md`, a person approves every send made on their behalf. Core may prepare an email, a package of documents or a draft form; it does not send or file it until the user reviews and approves it.

## Examples

| Request | Side |
| --- | --- |
| Sort scanned papers and list what is missing before an appointment | Core |
| Summarize a contract in plain language and list questions to ask | Core |
| Draft a cover letter the user will review and send themselves | Core |
| Say whether a clause is valid or what the user should do legally | Gated (legal advice) |
| Certify a copy or authenticate a signature | Gated |
| Submit a document to a court or registry | Gated (filing) |

## Verifying "no sector-specific code in core"

Run from the repository root:

```bash
git grep -n -i -E 'notar|notaire|lawyer|avocat|attorney|legal[ _-]?advice|paralegal|solicitor|barrister' -- lib services backend
```

At the time of writing this returns no matches, and `git grep -i 'professional profile'` over `lib/ services/ backend/` finds no gated-profile code. Wording that only mentions legal professionals as examples in docs is allowed; code and strings that implement sector behaviour in core are not.
