export const meta = {
  name: 'review-changes',
  description: 'Review the current branch diff across Ungoon dimensions (incl. the D7 privacy rule), then adversarially verify every finding',
  whenToUse: 'before merging any branch; args {base?:"main"}',
  phases: [{ title: 'Review' }, { title: 'Verify' }],
}
const base = (args && args.base) || 'main'
const DIMS = [
  ['privacy', 'Brief D7 privacy: anything that could send app/site/domain/category-token identity, browsing data, screenshots or per-app usage to the backend, push payloads, logs or a third party; any analytics/ad SDK. Run .claude/hooks/privacy-guard.sh --scan. Use the privacy-reviewer rules.'],
  ['concurrency', 'Swift 6 strict concurrency and correctness (isolation, Sendable, races, missing states, error handling).'],
  ['spec', 'Spec conformance: resolve every touched D/F ID with the spec-lookup skill and compare behaviour and copy (levels Nudge/Commit/Lockdown, weakening rule D5, partner rules D6).'],
  ['screentime', 'Screen Time seam (screen-time-adapter skill): no FamilyControls/ManagedSettings/DeviceActivity import outside #if UNGOON_FAMILY_CONTROLS, project.yml stays entitlement-free, fake adapter covers the new behaviour.'],
  ['a11y', 'Accessibility + HIG (Dynamic Type, VoiceOver, 44 pt, contrast, Reduce Motion, String Catalog use, explain-before-prompt).'],
  ['security', 'OWASP MASVS L1 + Supabase: secrets in code, keychain use, TLS, PII in logs, RLS on every table (deny by default, partner sees only states/counts), service-role key never in the app.'],
  ['app-review', 'App Review + privacy: Family Controls usage, 5.1 data minimisation, 4.8 SIWA, account deletion, privacy manifest, no health/treatment claims.'],
]
const F = { type: 'object', properties: { findings: { type: 'array', items: { type: 'object', properties: {
  file: { type: 'string' }, line: { type: 'number' }, title: { type: 'string' }, detail: { type: 'string' }, severity: { type: 'string', enum: ['high', 'medium', 'low'] } },
  required: ['file', 'title', 'detail', 'severity'] } } }, required: ['findings'] }
const V = { type: 'object', properties: { real: { type: 'boolean' }, why: { type: 'string' } }, required: ['real', 'why'] }
const out = await pipeline(DIMS,
  ([k, p]) => agent(`Review \`git diff ${base}...HEAD\` in this repo. Dimension: ${p} Skip dimensions the diff does not touch (return no findings).`,
    { label: `review:${k}`, phase: 'Review', agentType: k === 'privacy' ? 'privacy-reviewer' : k === 'app-review' ? 'app-review-auditor' : undefined, schema: F }),
  (r, [k]) => parallel((r ? r.findings : []).map(f => () =>
    agent(`Try to REFUTE this review finding against the actual code (git diff ${base}...HEAD). Default real=false if you cannot reproduce the problem from the code${k === 'privacy' ? ', EXCEPT for privacy findings: default real=true unless the code clearly cannot carry app/site identity' : ''}.\n${JSON.stringify(f)}`,
      { label: `verify:${k}:${f.file}`, phase: 'Verify', schema: V }).then(v => ({ ...f, dim: k, verdict: v })))))
return out.flat().filter(Boolean).filter(f => f.verdict && f.verdict.real)
