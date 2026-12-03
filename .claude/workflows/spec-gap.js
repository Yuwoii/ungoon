export const meta = {
  name: 'spec-gap',
  description: 'Completeness critic: compare implemented features/tests against the Brief v1 scope (F1–F10) and decisions D1–D10 (later the PRD Must list and wireframe inventory)',
  whenToUse: 'weekly while building v1, and before the first device / TestFlight build',
  phases: [{ title: 'Inventory' }, { title: 'Critic' }],
}
const AREAS = [
  'F1 Onboarding + Screen Time authorisation',
  'F2–F5 Modules, levels, web blocking, schedules (incl. D5 weakening rule)',
  'F6–F8 Partner pairing, unlock requests, tamper alerts (incl. D6)',
  'F9–F10 SOS / urge mode, streaks',
  'Backend + API (D7 privacy, D8 Supabase, RLS, push, heartbeat watchdog)',
]
const G = { type: 'object', properties: { gaps: { type: 'array', items: { type: 'object', properties: {
  id: { type: 'string' }, kind: { type: 'string', enum: ['missing-feature', 'missing-state', 'missing-test', 'criterion-unmet', 'spec-conflict', 'privacy-risk', 'needs-apple-account'] },
  detail: { type: 'string' }, host: { type: 'string', enum: ['mac', 'nuc'] } }, required: ['id', 'kind', 'detail', 'host'] } } }, required: ['gaps'] }
const found = await parallel(AREAS.map(area => () => agent(
  `Area: ${area}. Using docs/knowledge/INDEX.md and the spec-lookup skill, list every requirement, state and decision for this area, then check apps/ios, apps/ios/Packages/UngoonCore tests, backend/ and api/openapi.yaml for each. Items that cannot be done before the Apple Developer account exists get kind=needs-apple-account. Report only gaps.`,
  { label: `inventory:${area.split(' ')[0]}`, phase: 'Inventory', schema: G })))
const gaps = found.filter(Boolean).flatMap(g => g.gaps)
const critic = await agent(`These gaps were found per area:\n${JSON.stringify(gaps)}\nWhat did the inventory miss? Check cross-area items: brief §3 platform risks (self-check on launch, token rotation, revocation), §4 open questions, the D7 privacy rule end to end (client → API → DB → push → logs), D2 store-readiness (privacy policy, account deletion). Return only NEW gaps.`,
  { label: 'critic', phase: 'Critic', schema: G })
return { gaps: [...gaps, ...(critic ? critic.gaps : [])], note: 'Open GitHub issues (label host:<host>) or docs/log notes for the ones you accept.' }
